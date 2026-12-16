/// Model terstandar untuk satu baris riwayat kehadiran siswa (dari `attendance_records` / `izin`).
class StudentAttendanceEntry {
  final String docId;
  final String sessionId;
  final String status; // Hadir | Izin | Sakit | Alpa
  final String mapel;
  final String kelas;
  final int? pertemuanKe;
  final String tanggalKey;
  final String dateDisplay;
  final String timeDisplay;
  final String note;
  final bool isDailyLeave;
  final bool isLate;
  final int lateMinutes;
  final String photoUrl;
  final String imageBase64;
  final String metodePresensi;
  final String jarakMeter;
  final String akurasiGps;
  final double? faceMatchScore;
  final String faceMatchLabel;
  final bool livenessVerified;
  final String verificationStatus;
  final DateTime sortTime;

  const StudentAttendanceEntry({
    required this.docId,
    this.sessionId = '',
    required this.status,
    required this.mapel,
    required this.kelas,
    required this.pertemuanKe,
    required this.tanggalKey,
    required this.dateDisplay,
    required this.timeDisplay,
    required this.note,
    required this.isDailyLeave,
    this.isLate = false,
    this.lateMinutes = 0,
    this.photoUrl = '',
    this.imageBase64 = '',
    this.metodePresensi = '',
    this.jarakMeter = '',
    this.akurasiGps = '',
    this.faceMatchScore,
    this.faceMatchLabel = '',
    this.livenessVerified = false,
    this.verificationStatus = '',
    required this.sortTime,
  });

  bool get hasPhoto => photoUrl.trim().isNotEmpty || imageBase64.trim().isNotEmpty;
}

class StudentAttendanceSummaryData {
  final List<StudentAttendanceEntry> entries;
  final int hadir;
  final int terlambat;
  final int izin;
  final int sakit;
  final int alpa;

  const StudentAttendanceSummaryData({
    required this.entries,
    required this.hadir,
    this.terlambat = 0,
    required this.izin,
    required this.sakit,
    required this.alpa,
  });

  int get total => entries.length;

  double get attendancePercent {
    if (total <= 0) return 0.0;
    return ((hadir / total) * 100.0).clamp(0.0, 100.0);
  }

  bool get isLowAttendance => total > 0 && attendancePercent < 75.0;
}
