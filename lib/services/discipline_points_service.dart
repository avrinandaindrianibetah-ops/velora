import 'package:cloud_firestore/cloud_firestore.dart';
import 'academic_calendar_service.dart';
import 'notification_service.dart';

enum DisciplineRecordType { violation, achievement }

/// Satu catatan Poin Pelanggaran Tata Tertib atau Prestasi Siswa (`discipline_records`).
class DisciplinePointRecord {
  final String id;
  final String studentUid;
  final String studentName;
  final String studentClass;
  final DisciplineRecordType type;
  final String title;
  final int points; // Nilai positif (mis. 10); makna ditentukan oleh `type`
  final String tanggalKey;
  final String notes;
  final String recordedBy;

  const DisciplinePointRecord({
    required this.id,
    required this.studentUid,
    required this.studentName,
    required this.studentClass,
    required this.type,
    required this.title,
    required this.points,
    required this.tanggalKey,
    this.notes = '',
    this.recordedBy = '',
  });

  factory DisciplinePointRecord.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    final String rawType = (d['type'] ?? 'violation').toString().toLowerCase();
    return DisciplinePointRecord(
      id: doc.id,
      studentUid: (d['student_uid'] ?? '').toString().trim(),
      studentName: (d['student_name'] ?? 'Siswa').toString().trim(),
      studentClass: (d['kelas'] ?? '-').toString().trim(),
      type: rawType == 'achievement'
          ? DisciplineRecordType.achievement
          : DisciplineRecordType.violation,
      title: (d['title'] ?? '-').toString().trim(),
      points: d['points'] is num ? (d['points'] as num).toInt().abs() : 0,
      tanggalKey: (d['tanggal_key'] ?? '').toString().trim(),
      notes: (d['notes'] ?? '').toString().trim(),
      recordedBy: (d['recorded_by'] ?? '').toString().trim(),
    );
  }
}

/// Ringkasan akumulasi poin tata tertib & prestasi seorang siswa.
class DisciplineSummary {
  final int totalViolationPoints;
  final int totalAchievementPoints;
  final int netScore; // Base 100 - pelanggaran + prestasi (clamp 0..200)
  final String standingLabel;
  final bool needsBkIntervention;

  const DisciplineSummary({
    required this.totalViolationPoints,
    required this.totalAchievementPoints,
    required this.netScore,
    required this.standingLabel,
    required this.needsBkIntervention,
  });
}

/// Layanan Buku Poin Tata Tertib, Pelanggaran & Apresiasi Prestasi SMA Negeri 2 Tondano.
class DisciplinePointsService {
  DisciplinePointsService._();

  static const String collectionName = 'discipline_records';
  static const int baseConductScore = 100;

  static const List<({String title, int points})> violationPresets =
      <({String title, int points})>[
    (title: 'Terlambat masuk gerbang / kelas tanpa izin', points: 5),
    (title: 'Atribut / seragam sekolah tidak lengkap', points: 5),
    (title: 'Menggunakan ponsel saat KBM tanpa izin guru', points: 10),
    (title: 'Meninggalkan pelajaran / bolos jam tengah', points: 20),
    (title: 'Merusak fasilitas atau pelanggaran berat tata tertib', points: 35),
  ];

  static const List<({String title, int points})> achievementPresets =
      <({String title, int points})>[
    (title: 'Petugas upacara / kegiatan sekolah dengan baik', points: 5),
    (title: 'Aktif kepengurusan OSIS / MPK / Ekstrakurikuler', points: 10),
    (title: 'Juara lomba akademik / olahraga tingkat Kabupaten', points: 20),
    (title: 'Juara lomba OSN / O2SN / FLS2N tingkat Provinsi/Nasional', points: 35),
  ];

  /// Menghitung skor kedisiplinan bersih (Skor Dasar 100 - Pelanggaran + Prestasi)
  /// dan menentukan apakah perlu pembinaan BK.
  static DisciplineSummary computeSummary(List<DisciplinePointRecord> records) {
    int violation = 0;
    int achievement = 0;
    for (final DisciplinePointRecord r in records) {
      if (r.type == DisciplineRecordType.violation) {
        violation += r.points;
      } else {
        achievement += r.points;
      }
    }
    final int net = (baseConductScore - violation + achievement).clamp(0, 200);
    final bool needsBk = violation >= 40 || net < 70;
    final String label = violation >= 60
        ? 'Pembinaan Intensif BK / SP'
        : (violation >= 30
            ? 'Perlu Perhatian Wali Kelas'
            : (achievement >= 20 && violation == 0
                ? 'Siswa Teladan / Berprestasi'
                : 'Baik'));

    return DisciplineSummary(
      totalViolationPoints: violation,
      totalAchievementPoints: achievement,
      netScore: net,
      standingLabel: label,
      needsBkIntervention: needsBk,
    );
  }

  static Future<void> addRecord({
    required String studentUid,
    required String studentName,
    required String studentClass,
    required DisciplineRecordType type,
    required String title,
    required int points,
    required String notes,
    required String recordedBy,
  }) async {
    final String todayKey = AcademicCalendarService.todayWitaDateKey();
    await FirebaseFirestore.instance.collection(collectionName).add({
      'student_uid': studentUid.trim(),
      'student_name': studentName.trim(),
      'kelas': studentClass.trim(),
      'type': type == DisciplineRecordType.achievement
          ? 'achievement'
          : 'violation',
      'title': title.trim(),
      'points': points.abs(),
      'tanggal_key': todayKey,
      'notes': notes.trim(),
      'recorded_by': recordedBy.trim(),
      'created_at': FieldValue.serverTimestamp(),
    });

    // Kirim pemberitahuan otomatis ke Portal Orang Tua
    final bool isAch = type == DisciplineRecordType.achievement;
    await NotificationService.sendParentAttendanceNotification(
      studentUid: studentUid,
      studentName: studentName,
      kelas: studentClass,
      mataPelajaran: isAch ? 'Apresiasi Prestasi' : 'Catatan Tata Tertib',
      status: isAch
          ? '+${points.abs()} Poin ($title)'
          : '-${points.abs()} Poin ($title)',
      metode: 'Oleh $recordedBy',
    );
  }

  static Future<void> deleteRecord(String id) async {
    if (id.trim().isEmpty) return;
    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(id.trim())
        .delete();
  }

  static Stream<List<DisciplinePointRecord>> streamForStudent(
    String studentUid,
  ) {
    final String clean = studentUid.trim();
    if (clean.isEmpty) {
      return Stream<List<DisciplinePointRecord>>.value(const []);
    }
    return FirebaseFirestore.instance
        .collection(collectionName)
        .where('student_uid', isEqualTo: clean)
        .snapshots()
        .map((snap) {
      final List<DisciplinePointRecord> list =
          snap.docs.map(DisciplinePointRecord.fromDoc).toList()
            ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return list;
    });
  }

  static Stream<List<DisciplinePointRecord>> streamAllRecords() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((snap) {
      final List<DisciplinePointRecord> list =
          snap.docs.map(DisciplinePointRecord.fromDoc).toList()
            ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return list;
    });
  }
}
