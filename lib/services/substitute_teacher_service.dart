import 'package:cloud_firestore/cloud_firestore.dart';
import 'academic_calendar_service.dart';

/// Model penugasan Guru Pengganti / Guru Piket sementara pada tanggal tertentu
/// tanpa mengubah jadwal induk 131 sesi resmi.
class SubstituteAssignment {
  final String id;
  final String scheduleId;
  final String tanggalKey; // YYYY-MM-DD (WITA)
  final String dayName;
  final String className;
  final String subject;
  final String timeRange;
  final String room;
  final String originalTeacherUid;
  final String originalTeacherName;
  final String substituteTeacherUid;
  final String substituteTeacherName;
  final String reason;
  final String status; // 'aktif' | 'dibatalkan' | 'selesai'
  final String assignedBy;

  const SubstituteAssignment({
    required this.id,
    required this.scheduleId,
    required this.tanggalKey,
    required this.dayName,
    required this.className,
    required this.subject,
    required this.timeRange,
    required this.room,
    required this.originalTeacherUid,
    required this.originalTeacherName,
    required this.substituteTeacherUid,
    required this.substituteTeacherName,
    required this.reason,
    required this.status,
    required this.assignedBy,
  });

  bool get isActive => status.trim().toLowerCase() == 'aktif';

  factory SubstituteAssignment.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    return SubstituteAssignment(
      id: doc.id,
      scheduleId: (d['schedule_id'] ?? '').toString().trim(),
      tanggalKey: (d['tanggal_key'] ?? '').toString().trim(),
      dayName: (d['hari'] ?? '').toString().trim(),
      className: (d['kelas'] ?? '-').toString().trim(),
      subject: (d['mata_pelajaran'] ?? '-').toString().trim(),
      timeRange: (d['jam'] ?? '-').toString().trim(),
      room: (d['ruangan'] ?? '-').toString().trim(),
      originalTeacherUid: (d['original_teacher_uid'] ?? '').toString().trim(),
      originalTeacherName:
          (d['original_teacher_name'] ?? 'Guru Utama').toString().trim(),
      substituteTeacherUid:
          (d['substitute_teacher_uid'] ?? '').toString().trim(),
      substituteTeacherName:
          (d['substitute_teacher_name'] ?? 'Guru Pengganti').toString().trim(),
      reason: (d['reason'] ?? '').toString().trim(),
      status: (d['status'] ?? 'aktif').toString().trim(),
      assignedBy: (d['assigned_by'] ?? 'Administrator').toString().trim(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return <String, dynamic>{
      'schedule_id': scheduleId.trim(),
      'tanggal_key': tanggalKey.trim(),
      'hari': dayName.trim(),
      'kelas': className.trim(),
      'mata_pelajaran': subject.trim(),
      'jam': timeRange.trim(),
      'ruangan': room.trim(),
      'original_teacher_uid': originalTeacherUid.trim(),
      'original_teacher_name': originalTeacherName.trim(),
      'substitute_teacher_uid': substituteTeacherUid.trim(),
      'substitute_teacher_name': substituteTeacherName.trim(),
      'reason': reason.trim(),
      'status': status.trim().isEmpty ? 'aktif' : status.trim(),
      'assigned_by': assignedBy.trim(),
      'updated_at': FieldValue.serverTimestamp(),
    };
  }
}

/// Layanan pengelolaan Guru Pengganti / Piket Sementara (`schedule_substitutions`).
class SubstituteTeacherService {
  SubstituteTeacherService._();

  static const String collectionName = 'schedule_substitutions';

  static Future<String> createSubstitution(SubstituteAssignment item) async {
    final DocumentReference<Map<String, dynamic>> ref = await FirebaseFirestore
        .instance
        .collection(collectionName)
        .add(<String, dynamic>{
      ...item.toFirestore(),
      'created_at': FieldValue.serverTimestamp(),
    });

    // Kirim notifikasi langsung ke guru pengganti
    if (item.substituteTeacherUid.trim().isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('notifications').add({
          'type': 'guru_pengganti',
          'title': 'Penugasan Guru Pengganti',
          'body':
              'Anda ditugaskan menggantikan ${item.originalTeacherName} untuk ${item.subject} (${item.className}, ${item.timeRange}) pada ${item.tanggalKey}.',
          'targetUserId': item.substituteTeacherUid.trim(),
          'targetRole': 'guru',
          'readBy': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    }

    return ref.id;
  }

  static Future<void> cancelSubstitution(String id) async {
    if (id.trim().isEmpty) return;
    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(id.trim())
        .set(<String, dynamic>{
      'status': 'dibatalkan',
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Stream<List<SubstituteAssignment>> streamAllSubstitutions() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
      final List<SubstituteAssignment> items = snap.docs
          .map(SubstituteAssignment.fromDoc)
          .toList()
        ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return items;
    });
  }

  static Stream<List<SubstituteAssignment>> streamTodaySubstitutionsForTeacher(
    String teacherUid,
  ) {
    final String cleanUid = teacherUid.trim();
    final String todayKey = AcademicCalendarService.todayWitaDateKey();
    if (cleanUid.isEmpty) {
      return Stream<List<SubstituteAssignment>>.value(
        const <SubstituteAssignment>[],
      );
    }
    return FirebaseFirestore.instance
        .collection(collectionName)
        .where('substitute_teacher_uid', isEqualTo: cleanUid)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
      return snap.docs
          .map(SubstituteAssignment.fromDoc)
          .where((item) => item.isActive && item.tanggalKey == todayKey)
          .toList()
        ..sort((a, b) => a.timeRange.compareTo(b.timeRange));
    });
  }
}
