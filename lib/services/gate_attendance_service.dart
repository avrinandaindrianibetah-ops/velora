import 'package:cloud_firestore/cloud_firestore.dart';
import 'academic_calendar_service.dart';
import 'notification_service.dart';

/// Hasil evaluasi keterlambatan Check-In gerbang sekolah (default batas 07:15 WITA).
class GateLatenessResult {
  final bool isLate;
  final int lateMinutes;
  final String statusLabel;

  const GateLatenessResult({
    required this.isLate,
    required this.lateMinutes,
    required this.statusLabel,
  });
}

/// Model rekaman Presensi Gerbang Sekolah (Check-In Pagi & Check-Out Pulang).
class GateAttendanceRecord {
  final String docId;
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String tanggalKey; // YYYY-MM-DD (WITA)
  final String checkInWita; // HH:mm
  final String checkInStatus; // 'Tepat Waktu' | 'Terlambat'
  final int lateMinutes;
  final String checkOutWita; // HH:mm atau ''
  final double? distanceMeters;
  final String method; // 'GPS Mandiri' | 'Scan QR Piket'
  final String verifiedBy;

  const GateAttendanceRecord({
    required this.docId,
    required this.studentUid,
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
    required this.tanggalKey,
    required this.checkInWita,
    required this.checkInStatus,
    this.lateMinutes = 0,
    this.checkOutWita = '',
    this.distanceMeters,
    this.method = 'GPS Mandiri',
    this.verifiedBy = '',
  });

  bool get hasCheckedIn => checkInWita.trim().isNotEmpty;
  bool get hasCheckedOut => checkOutWita.trim().isNotEmpty;

  factory GateAttendanceRecord.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    final dynamic rawDist = d['distance_meters'];
    double? dist;
    if (rawDist is num) dist = rawDist.toDouble();
    final dynamic rawLate = d['late_minutes'];
    int late = 0;
    if (rawLate is num) late = rawLate.toInt();

    return GateAttendanceRecord(
      docId: doc.id,
      studentUid: (d['student_uid'] ?? '').toString().trim(),
      studentName: (d['student_name'] ?? 'Siswa').toString().trim(),
      studentNisn: (d['student_nisn'] ?? '-').toString().trim(),
      studentClass: (d['kelas'] ?? '-').toString().trim(),
      tanggalKey: (d['tanggal_key'] ?? '').toString().trim(),
      checkInWita: (d['check_in_wita'] ?? '').toString().trim(),
      checkInStatus: (d['check_in_status'] ?? 'Tepat Waktu').toString().trim(),
      lateMinutes: late,
      checkOutWita: (d['check_out_wita'] ?? '').toString().trim(),
      distanceMeters: dist,
      method: (d['method'] ?? 'GPS Mandiri').toString().trim(),
      verifiedBy: (d['verified_by'] ?? '').toString().trim(),
    );
  }
}

/// Layanan Presensi 2-Lapis: Check-In & Check-Out Gerbang SMA Negeri 2 Tondano.
class GateAttendanceService {
  GateAttendanceService._();

  static const String collectionName = 'gate_attendance';
  static const int defaultCutoffHour = 7;
  static const int defaultCutoffMinute = 15;

  static String buildDocId(String studentUid, String tanggalKey) =>
      '${studentUid.trim()}_${tanggalKey.trim()}';

  static String formatWitaTime(DateTime dt, {bool alreadyWita = false}) {
    final DateTime wita =
        alreadyWita ? dt : dt.toUtc().add(const Duration(hours: 8));
    final String hh = wita.hour.toString().padLeft(2, '0');
    final String mm = wita.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// Mengevaluasi apakah waktu Check-In melewati batas gerbang sekolah (default 07:15 WITA).
  static GateLatenessResult evaluateGateLateness(
    DateTime nowWita, {
    int cutoffHour = defaultCutoffHour,
    int cutoffMinute = defaultCutoffMinute,
  }) {
    final int currentTotalMin = nowWita.hour * 60 + nowWita.minute;
    final int cutoffTotalMin = cutoffHour * 60 + cutoffMinute;
    if (currentTotalMin <= cutoffTotalMin) {
      return const GateLatenessResult(
        isLate: false,
        lateMinutes: 0,
        statusLabel: 'Tepat Waktu',
      );
    }
    final int diff = currentTotalMin - cutoffTotalMin;
    return GateLatenessResult(
      isLate: true,
      lateMinutes: diff,
      statusLabel: 'Terlambat',
    );
  }

  /// Mencatat Check-In Gerbang Sekolah dan mengirim notifikasi otomatis ke Orang Tua.
  static Future<GateAttendanceRecord> submitGateCheckIn({
    required String studentUid,
    required String studentName,
    required String studentNisn,
    required String studentClass,
    double? distanceMeters,
    String method = 'GPS Mandiri',
    String verifiedBy = '',
  }) async {
    final DateTime wita = AcademicCalendarService.nowWita();
    final String tanggalKey =
        AcademicCalendarService.formatWitaDateKey(wita, alreadyWita: true);
    final String waktu = formatWitaTime(wita, alreadyWita: true);
    final GateLatenessResult eval = evaluateGateLateness(wita);
    final String docId = buildDocId(studentUid, tanggalKey);

    final DocumentReference<Map<String, dynamic>> docRef =
        FirebaseFirestore.instance.collection(collectionName).doc(docId);

    final DocumentSnapshot<Map<String, dynamic>> existing = await docRef.get();
    if (existing.exists) {
      final GateAttendanceRecord current =
          GateAttendanceRecord.fromDoc(existing);
      if (current.hasCheckedIn) {
        return current;
      }
    }

    await docRef.set(<String, dynamic>{
      'student_uid': studentUid.trim(),
      'student_name': studentName.trim(),
      'student_nisn': studentNisn.trim(),
      'kelas': studentClass.trim(),
      'tanggal_key': tanggalKey,
      'check_in_wita': waktu,
      'check_in_status': eval.statusLabel,
      'late_minutes': eval.lateMinutes,
      if (distanceMeters != null) 'distance_meters': distanceMeters,
      'method': method.trim(),
      'verified_by': verifiedBy.trim(),
      'check_in_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Beri tahu Orang Tua secara real-time bahwa anak telah tiba di sekolah
    final String statusNotif = eval.isLate
        ? 'Tiba di Sekolah (Terlambat +${eval.lateMinutes} mnt)'
        : 'Tiba di Sekolah (Tepat Waktu)';
    await NotificationService.sendParentAttendanceNotification(
      studentUid: studentUid,
      studentName: studentName,
      kelas: studentClass,
      mataPelajaran: 'Gerbang Sekolah (Check-In)',
      status: statusNotif,
      metode: method,
      waktuLabel: '$waktu WITA',
    );

    return GateAttendanceRecord(
      docId: docId,
      studentUid: studentUid.trim(),
      studentName: studentName.trim(),
      studentNisn: studentNisn.trim(),
      studentClass: studentClass.trim(),
      tanggalKey: tanggalKey,
      checkInWita: waktu,
      checkInStatus: eval.statusLabel,
      lateMinutes: eval.lateMinutes,
      distanceMeters: distanceMeters,
      method: method.trim(),
      verifiedBy: verifiedBy.trim(),
    );
  }

  /// Mencatat Check-Out Pulang Sekolah dan mengirim notifikasi otomatis ke Orang Tua.
  static Future<GateAttendanceRecord> submitGateCheckOut({
    required String studentUid,
    required String studentName,
    required String studentNisn,
    required String studentClass,
    double? distanceMeters,
    String method = 'GPS Mandiri',
    String verifiedBy = '',
  }) async {
    final DateTime wita = AcademicCalendarService.nowWita();
    final String tanggalKey =
        AcademicCalendarService.formatWitaDateKey(wita, alreadyWita: true);
    final String waktu = formatWitaTime(wita, alreadyWita: true);
    final String docId = buildDocId(studentUid, tanggalKey);

    final DocumentReference<Map<String, dynamic>> docRef =
        FirebaseFirestore.instance.collection(collectionName).doc(docId);

    final DocumentSnapshot<Map<String, dynamic>> existing = await docRef.get();
    final String existingCheckIn =
        (existing.data()?['check_in_wita'] ?? '').toString().trim();
    final String existingStatus =
        (existing.data()?['check_in_status'] ?? 'Tepat Waktu')
            .toString()
            .trim();
    final int existingLate = existing.data()?['late_minutes'] is num
        ? (existing.data()!['late_minutes'] as num).toInt()
        : 0;

    await docRef.set(<String, dynamic>{
      'student_uid': studentUid.trim(),
      'student_name': studentName.trim(),
      'student_nisn': studentNisn.trim(),
      'kelas': studentClass.trim(),
      'tanggal_key': tanggalKey,
      if (existingCheckIn.isEmpty) 'check_in_wita': waktu,
      if (existingCheckIn.isEmpty) 'check_in_status': 'Tepat Waktu',
      'check_out_wita': waktu,
      'checkout_method': method.trim(),
      if (verifiedBy.trim().isNotEmpty) 'checkout_verified_by': verifiedBy.trim(),
      'check_out_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await NotificationService.sendParentAttendanceNotification(
      studentUid: studentUid,
      studentName: studentName,
      kelas: studentClass,
      mataPelajaran: 'Gerbang Sekolah (Check-Out Pulang)',
      status: 'Pulang dari Sekolah',
      metode: method,
      waktuLabel: '$waktu WITA',
    );

    return GateAttendanceRecord(
      docId: docId,
      studentUid: studentUid.trim(),
      studentName: studentName.trim(),
      studentNisn: studentNisn.trim(),
      studentClass: studentClass.trim(),
      tanggalKey: tanggalKey,
      checkInWita: existingCheckIn.isNotEmpty ? existingCheckIn : waktu,
      checkInStatus: existingStatus,
      lateMinutes: existingLate,
      checkOutWita: waktu,
      distanceMeters: distanceMeters,
      method: method.trim(),
      verifiedBy: verifiedBy.trim(),
    );
  }

  static Stream<GateAttendanceRecord?> streamTodayGateRecord(
    String studentUid,
  ) {
    final String cleanUid = studentUid.trim();
    if (cleanUid.isEmpty) return Stream<GateAttendanceRecord?>.value(null);
    final String todayKey = AcademicCalendarService.todayWitaDateKey();
    final String docId = buildDocId(cleanUid, todayKey);
    return FirebaseFirestore.instance
        .collection(collectionName)
        .doc(docId)
        .snapshots()
        .map((DocumentSnapshot<Map<String, dynamic>> doc) {
      if (!doc.exists) return null;
      return GateAttendanceRecord.fromDoc(doc);
    });
  }

  static Stream<List<GateAttendanceRecord>> streamTodayAllGateRecords() {
    final String todayKey = AcademicCalendarService.todayWitaDateKey();
    return FirebaseFirestore.instance
        .collection(collectionName)
        .where('tanggal_key', isEqualTo: todayKey)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
      final List<GateAttendanceRecord> list = snap.docs
          .map(GateAttendanceRecord.fromDoc)
          .toList()
        ..sort((a, b) => b.checkInWita.compareTo(a.checkInWita));
      return list;
    });
  }
}
