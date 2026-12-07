import 'package:cloud_firestore/cloud_firestore.dart';
import 'academic_calendar_service.dart';
import 'gate_attendance_service.dart';

/// Status kehadiran harian Guru / Tenaga Kependidikan.
class TeacherDutyStatus {
  TeacherDutyStatus._();

  static const String present = 'Hadir';
  static const String late = 'Terlambat';
  static const String officialDuty = 'Dinas Luar';
  static const String leave = 'Izin / Sakit';

  static const List<String> all = <String>[
    present,
    late,
    officialDuty,
    leave,
  ];
}

/// Model satu catatan kehadiran harian Guru/Tendik (`teacher_daily_attendance`).
class TeacherDailyAttendanceRecord {
  final String docId;
  final String teacherUid;
  final String teacherName;
  final String nip;
  final String tanggalKey; // YYYY-MM-DD (WITA)
  final String status;
  final String checkInWita;
  final String checkOutWita;
  final int lateMinutes;
  final double? distanceMeters;
  final String note;

  const TeacherDailyAttendanceRecord({
    required this.docId,
    required this.teacherUid,
    required this.teacherName,
    required this.nip,
    required this.tanggalKey,
    required this.status,
    required this.checkInWita,
    this.checkOutWita = '',
    this.lateMinutes = 0,
    this.distanceMeters,
    this.note = '',
  });

  bool get hasCheckedIn => checkInWita.trim().isNotEmpty;
  bool get hasCheckedOut => checkOutWita.trim().isNotEmpty;

  factory TeacherDailyAttendanceRecord.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    return TeacherDailyAttendanceRecord(
      docId: doc.id,
      teacherUid: (d['teacher_uid'] ?? '').toString().trim(),
      teacherName: (d['teacher_name'] ?? 'Guru').toString().trim(),
      nip: (d['nip'] ?? '-').toString().trim(),
      tanggalKey: (d['tanggal_key'] ?? '').toString().trim(),
      status: (d['status'] ?? TeacherDutyStatus.present).toString().trim(),
      checkInWita: (d['check_in_wita'] ?? '').toString().trim(),
      checkOutWita: (d['check_out_wita'] ?? '').toString().trim(),
      lateMinutes: d['late_minutes'] is num ? (d['late_minutes'] as num).toInt() : 0,
      distanceMeters:
          d['distance_meters'] is num ? (d['distance_meters'] as num).toDouble() : null,
      note: (d['note'] ?? '').toString().trim(),
    );
  }
}

/// Ringkasan kedisiplinan satu guru pada periode tertentu.
class TeacherMonthlySummary {
  final String teacherUid;
  final String teacherName;
  final String nip;
  final int hadirCount;
  final int lateCount;
  final int dinasLuarCount;
  final int izinCount;

  const TeacherMonthlySummary({
    required this.teacherUid,
    required this.teacherName,
    required this.nip,
    required this.hadirCount,
    required this.lateCount,
    required this.dinasLuarCount,
    required this.izinCount,
  });

  int get totalDays => hadirCount + dinasLuarCount + izinCount;

  double get attendanceScorePct =>
      totalDays > 0 ? (((hadirCount + dinasLuarCount) / totalDays) * 100.0) : 0.0;
}

/// Layanan Presensi Harian, Dinas Luar, dan Rekap Kedisiplinan Guru/Tendik.
class TeacherDailyAttendanceService {
  TeacherDailyAttendanceService._();

  static const String collectionName = 'teacher_daily_attendance';

  static String buildDocId(String teacherUid, String tanggalKey) =>
      '${teacherUid.trim()}_${tanggalKey.trim()}';

  /// Mengagregasi ringkasan bulanan/periode per guru dari daftar catatan kehadiran harian.
  static List<TeacherMonthlySummary> summarizeByTeacher(
    List<TeacherDailyAttendanceRecord> records,
  ) {
    final Map<
        String,
        ({
          String name,
          String nip,
          int hadir,
          int late,
          int dinas,
          int izin,
        })> agg = <String,
        ({
          String name,
          String nip,
          int hadir,
          int late,
          int dinas,
          int izin,
        })>{};

    for (final TeacherDailyAttendanceRecord r in records) {
      final cur = agg[r.teacherUid] ??
          (name: r.teacherName, nip: r.nip, hadir: 0, late: 0, dinas: 0, izin: 0);
      final String st = r.status.toLowerCase();
      final bool isDinas = st.contains('dinas');
      final bool isIzin = st.contains('izin') || st.contains('sakit');
      final bool isLate = st.contains('terlambat') || r.lateMinutes > 0;
      agg[r.teacherUid] = (
        name: r.teacherName.isNotEmpty ? r.teacherName : cur.name,
        nip: r.nip.isNotEmpty ? r.nip : cur.nip,
        hadir: cur.hadir + (!isDinas && !isIzin ? 1 : 0),
        late: cur.late + (!isDinas && !isIzin && isLate ? 1 : 0),
        dinas: cur.dinas + (isDinas ? 1 : 0),
        izin: cur.izin + (isIzin ? 1 : 0),
      );
    }

    final List<TeacherMonthlySummary> out = agg.entries.map((e) {
      return TeacherMonthlySummary(
        teacherUid: e.key,
        teacherName: e.value.name,
        nip: e.value.nip,
        hadirCount: e.value.hadir,
        lateCount: e.value.late,
        dinasLuarCount: e.value.dinas,
        izinCount: e.value.izin,
      );
    }).toList()
      ..sort(
        (a, b) => a.teacherName.toLowerCase().compareTo(b.teacherName.toLowerCase()),
      );
    return out;
  }

  static Future<TeacherDailyAttendanceRecord> submitCheckIn({
    required String teacherUid,
    required String teacherName,
    required String nip,
    double? distanceMeters,
    String note = '',
  }) async {
    final DateTime wita = AcademicCalendarService.nowWita();
    final String todayKey =
        AcademicCalendarService.formatWitaDateKey(wita, alreadyWita: true);
    final String timeStr =
        GateAttendanceService.formatWitaTime(wita, alreadyWita: true);
    final GateLatenessResult lateEval =
        GateAttendanceService.evaluateGateLateness(wita);
    final String docId = buildDocId(teacherUid, todayKey);
    final String status =
        lateEval.isLate ? TeacherDutyStatus.late : TeacherDutyStatus.present;

    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(docId)
        .set(<String, dynamic>{
      'teacher_uid': teacherUid.trim(),
      'teacher_name': teacherName.trim(),
      'nip': nip.trim(),
      'tanggal_key': todayKey,
      'status': status,
      'check_in_wita': timeStr,
      'late_minutes': lateEval.lateMinutes,
      if (distanceMeters != null) 'distance_meters': distanceMeters,
      'note': note.trim(),
      'check_in_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return TeacherDailyAttendanceRecord(
      docId: docId,
      teacherUid: teacherUid.trim(),
      teacherName: teacherName.trim(),
      nip: nip.trim(),
      tanggalKey: todayKey,
      status: status,
      checkInWita: timeStr,
      lateMinutes: lateEval.lateMinutes,
      distanceMeters: distanceMeters,
      note: note.trim(),
    );
  }

  static Future<TeacherDailyAttendanceRecord> submitCheckOut({
    required String teacherUid,
    required String teacherName,
    required String nip,
  }) async {
    final DateTime wita = AcademicCalendarService.nowWita();
    final String todayKey =
        AcademicCalendarService.formatWitaDateKey(wita, alreadyWita: true);
    final String timeStr =
        GateAttendanceService.formatWitaTime(wita, alreadyWita: true);
    final String docId = buildDocId(teacherUid, todayKey);
    final DocumentReference<Map<String, dynamic>> ref =
        FirebaseFirestore.instance.collection(collectionName).doc(docId);

    final DocumentSnapshot<Map<String, dynamic>> existing = await ref.get();
    final String existingIn =
        (existing.data()?['check_in_wita'] ?? timeStr).toString().trim();
    final String existingStatus =
        (existing.data()?['status'] ?? TeacherDutyStatus.present)
            .toString()
            .trim();

    await ref.set(<String, dynamic>{
      'teacher_uid': teacherUid.trim(),
      'teacher_name': teacherName.trim(),
      'nip': nip.trim(),
      'tanggal_key': todayKey,
      'status': existingStatus,
      'check_in_wita': existingIn,
      'check_out_wita': timeStr,
      'check_out_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return TeacherDailyAttendanceRecord(
      docId: docId,
      teacherUid: teacherUid.trim(),
      teacherName: teacherName.trim(),
      nip: nip.trim(),
      tanggalKey: todayKey,
      status: existingStatus,
      checkInWita: existingIn,
      checkOutWita: timeStr,
    );
  }

  /// Mencatat status Dinas Luar atau Izin/Sakit guru pada tanggal tertentu.
  static Future<void> submitDutyLeave({
    required String teacherUid,
    required String teacherName,
    required String nip,
    required String status,
    required String note,
    String? tanggalKeyOverride,
  }) async {
    final String dateKey = (tanggalKeyOverride?.trim().isNotEmpty == true)
        ? tanggalKeyOverride!.trim()
        : AcademicCalendarService.todayWitaDateKey();
    final String docId = buildDocId(teacherUid, dateKey);

    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(docId)
        .set(<String, dynamic>{
      'teacher_uid': teacherUid.trim(),
      'teacher_name': teacherName.trim(),
      'nip': nip.trim(),
      'tanggal_key': dateKey,
      'status': status.trim(),
      'check_in_wita': '-',
      'late_minutes': 0,
      'note': note.trim(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Stream<TeacherDailyAttendanceRecord?> streamTodayForTeacher(
    String teacherUid,
  ) {
    final String clean = teacherUid.trim();
    if (clean.isEmpty) {
      return Stream<TeacherDailyAttendanceRecord?>.value(null);
    }
    final String docId =
        buildDocId(clean, AcademicCalendarService.todayWitaDateKey());
    return FirebaseFirestore.instance
        .collection(collectionName)
        .doc(docId)
        .snapshots()
        .map((doc) => doc.exists ? TeacherDailyAttendanceRecord.fromDoc(doc) : null);
  }

  static Stream<List<TeacherDailyAttendanceRecord>> streamAllRecords() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((snap) {
      final List<TeacherDailyAttendanceRecord> list = snap.docs
          .map(TeacherDailyAttendanceRecord.fromDoc)
          .toList()
        ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return list;
    });
  }
}
