import 'package:cloud_firestore/cloud_firestore.dart';
import '../data/repositories/class_service.dart';
import 'device_binding_service.dart';

/// Aksi kenaikan kelas per peserta didik saat tutup tahun ajaran.
enum PromotionAction {
  promote,
  retain,
  graduate,
}

extension PromotionActionX on PromotionAction {
  String get label {
    switch (this) {
      case PromotionAction.promote:
        return 'Naik Kelas';
      case PromotionAction.retain:
        return 'Tinggal Kelas';
      case PromotionAction.graduate:
        return 'Lulus (Alumni)';
    }
  }
}

/// Rencana transisi per siswa yang disiapkan Admin pada Wizard Kenaikan Kelas.
class StudentPromotionPlan {
  final String uid;
  final String nama;
  final String nisn;
  final String currentClass;
  final PromotionAction action;
  final String targetClass;

  const StudentPromotionPlan({
    required this.uid,
    required this.nama,
    required this.nisn,
    required this.currentClass,
    required this.action,
    required this.targetClass,
  });

  StudentPromotionPlan copyWith({
    PromotionAction? action,
    String? targetClass,
  }) {
    return StudentPromotionPlan(
      uid: uid,
      nama: nama,
      nisn: nisn,
      currentClass: currentClass,
      action: action ?? this.action,
      targetClass: targetClass ?? this.targetClass,
    );
  }
}

/// Ringkasan hasil eksekusi kenaikan kelas massal.
class PromotionExecutionSummary {
  final int promotedCount;
  final int retainedCount;
  final int graduatedCount;
  final String sourceClass;
  final String targetAcademicYear;
  final String targetSemester;

  const PromotionExecutionSummary({
    required this.promotedCount,
    required this.retainedCount,
    required this.graduatedCount,
    required this.sourceClass,
    required this.targetAcademicYear,
    required this.targetSemester,
  });

  int get totalProcessed => promotedCount + retainedCount + graduatedCount;
}

/// Layanan Kenaikan Kelas & Tutup Tahun Ajaran Massal SMA Negeri 2 Tondano.
class ClassPromotionService {
  ClassPromotionService._();

  /// Menyarankan kelas tujuan otomatis berdasarkan 7 rombel resmi SMA Negeri 2 Tondano.
  /// Mengembalikan `null` apabila siswa berada di Tingkat XII (siap diluluskan).
  static String? suggestNextClass(String currentClass) {
    final String? std = ClassService.normalizeToStandardClassName(currentClass);
    final String effective = std ?? currentClass.trim();
    switch (effective) {
      case 'Kelas X':
        return 'Kelas XI-A';
      case 'Kelas XI-A':
        return 'Kelas XII-A';
      case 'Kelas XI-B':
        return 'Kelas XII-B';
      case 'Kelas XI-C':
        return 'Kelas XII-C';
      case 'Kelas XII-A':
      case 'Kelas XII-B':
      case 'Kelas XII-C':
        return null; // Lulus
      default:
        final String norm = ClassService.normalizeClassName(effective);
        if (norm.startsWith('xii')) return null;
        if (norm.startsWith('xi')) return 'Kelas XII-A';
        if (norm.startsWith('x')) return 'Kelas XI-A';
        return null;
    }
  }

  /// Menyarankan Tahun Ajaran berikutnya dari format `YYYY/YYYY` (contoh `2026/2027` -> `2027/2028`).
  static String suggestNextAcademicYear(String currentYear) {
    final RegExpMatch? m = RegExp(r'(\d{4})\s*/\s*(\d{4})').firstMatch(currentYear);
    if (m != null) {
      final int start = int.parse(m.group(1)!);
      final int end = int.parse(m.group(2)!);
      return '${start + 1}/${end + 1}';
    }
    final int y = DateTime.now().year;
    return '$y/${y + 1}';
  }

  /// Membangun rencana default untuk seluruh siswa dalam suatu rombel.
  static List<StudentPromotionPlan> buildDefaultPlans({
    required List<({String uid, String nama, String nisn, String currentClass})>
        students,
  }) {
    return students.map((s) {
      final String? nextClass = suggestNextClass(s.currentClass);
      if (nextClass == null) {
        return StudentPromotionPlan(
          uid: s.uid,
          nama: s.nama,
          nisn: s.nisn,
          currentClass: s.currentClass,
          action: PromotionAction.graduate,
          targetClass: 'Alumni',
        );
      }
      return StudentPromotionPlan(
        uid: s.uid,
        nama: s.nama,
        nisn: s.nisn,
        currentClass: s.currentClass,
        action: PromotionAction.promote,
        targetClass: nextClass,
      );
    }).toList();
  }

  /// Mengeksekusi pembaruan kelas/kelulusan secara atomik menggunakan Firestore `WriteBatch`
  /// (termasuk pelepasan otomatis ikatan perangkat bagi siswa yang dinyatakan Lulus).
  static Future<PromotionExecutionSummary> executeBatchPromotion({
    required String sourceClass,
    required List<StudentPromotionPlan> plans,
    required String targetAcademicYear,
    required String targetSemester,
    required String actorName,
  }) async {
    final FirebaseFirestore db = FirebaseFirestore.instance;
    int promoted = 0;
    int retained = 0;
    int graduated = 0;

    // Firestore WriteBatch mendukung hingga 500 operasi; pecah aman per 350 siswa.
    const int chunkSize = 350;
    for (int offset = 0; offset < plans.length; offset += chunkSize) {
      final int end =
          (offset + chunkSize < plans.length) ? offset + chunkSize : plans.length;
      final List<StudentPromotionPlan> chunk = plans.sublist(offset, end);
      final WriteBatch batch = db.batch();

      for (final StudentPromotionPlan plan in chunk) {
        final DocumentReference<Map<String, dynamic>> userRef =
            db.collection('users').doc(plan.uid);

        switch (plan.action) {
          case PromotionAction.promote:
            promoted++;
            batch.set(
              userRef,
              <String, dynamic>{
                'kelas': plan.targetClass.trim(),
                'tahun_ajaran': targetAcademicYear.trim(),
                'semester': targetSemester.trim(),
                'status_akademik': 'Aktif',
                'previous_kelas': plan.currentClass.trim(),
                'updated_at': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true),
            );
            break;
          case PromotionAction.retain:
            retained++;
            batch.set(
              userRef,
              <String, dynamic>{
                'kelas': plan.currentClass.trim(),
                'tahun_ajaran': targetAcademicYear.trim(),
                'semester': targetSemester.trim(),
                'status_akademik': 'Aktif',
                'updated_at': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true),
            );
            break;
          case PromotionAction.graduate:
            graduated++;
            batch.set(
              userRef,
              <String, dynamic>{
                'kelas': 'Alumni ($targetAcademicYear)',
                'tahun_ajaran': targetAcademicYear.trim(),
                'semester': targetSemester.trim(),
                'status_akademik': 'Lulus',
                'status_akun': 'Nonaktif',
                'status': 'Lulus',
                'graduated_from_kelas': plan.currentClass.trim(),
                'graduated_at': FieldValue.serverTimestamp(),
                ...DeviceBindingService.buildFirestorePayload(const []),
              },
              SetOptions(merge: true),
            );
            break;
        }
      }
      await batch.commit();
    }

    // Catat riwayat kenaikan kelas & log audit resmi
    await db.collection('promotion_history').add(<String, dynamic>{
      'source_class': sourceClass.trim(),
      'target_academic_year': targetAcademicYear.trim(),
      'target_semester': targetSemester.trim(),
      'promoted_count': promoted,
      'retained_count': retained,
      'graduated_count': graduated,
      'total_processed': plans.length,
      'executed_by': actorName.trim(),
      'created_at': FieldValue.serverTimestamp(),
    });

    await db.collection('audit_logs').add(<String, dynamic>{
      'action': 'Kenaikan Kelas Massal ($sourceClass)',
      'category': 'Akademik',
      'badge': 'Akademik',
      'actor_name': actorName.trim(),
      'detail':
          'Diproses ${plans.length} siswa: $promoted naik kelas, $retained tinggal kelas, $graduated lulus ($targetAcademicYear $targetSemester).',
      'timestamp': FieldValue.serverTimestamp(),
    });

    return PromotionExecutionSummary(
      promotedCount: promoted,
      retainedCount: retained,
      graduatedCount: graduated,
      sourceClass: sourceClass,
      targetAcademicYear: targetAcademicYear,
      targetSemester: targetSemester,
    );
  }
}
