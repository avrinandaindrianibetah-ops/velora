import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/utils/user_field_helper.dart';
import '../data/repositories/class_service.dart';

enum EwsSeverity { critical, warning, normal }

class DailyTrendPoint {
  final String dateKey;
  final String shortLabel;
  final int hadir;
  final int terlambat;
  final int izin;
  final int sakit;
  final int alpa;

  const DailyTrendPoint({
    required this.dateKey,
    required this.shortLabel,
    required this.hadir,
    required this.terlambat,
    required this.izin,
    required this.sakit,
    required this.alpa,
  });

  int get total => hadir + izin + sakit + alpa;

  double get attendancePercent =>
      total > 0 ? ((hadir / total) * 100.0).clamp(0.0, 100.0) : 0.0;
}

class ClassAttendanceStat {
  final String className;
  final int hadir;
  final int terlambat;
  final int izin;
  final int sakit;
  final int alpa;
  final int atRiskCount;

  const ClassAttendanceStat({
    required this.className,
    required this.hadir,
    required this.terlambat,
    required this.izin,
    required this.sakit,
    required this.alpa,
    required this.atRiskCount,
  });

  int get total => hadir + izin + sakit + alpa;

  double get attendancePercent =>
      total > 0 ? ((hadir / total) * 100.0).clamp(0.0, 100.0) : 0.0;
}

class EwsStudentAlert {
  final String studentUid;
  final String studentName;
  final String nisn;
  final String kelas;
  final int total;
  final int hadir;
  final int terlambat;
  final int izin;
  final int sakit;
  final int alpa;
  final double attendancePercent;
  final EwsSeverity severity;
  final String reasonSummary;

  const EwsStudentAlert({
    required this.studentUid,
    required this.studentName,
    required this.nisn,
    required this.kelas,
    required this.total,
    required this.hadir,
    required this.terlambat,
    required this.izin,
    required this.sakit,
    required this.alpa,
    required this.attendancePercent,
    required this.severity,
    required this.reasonSummary,
  });

  String get severityLabel {
    switch (severity) {
      case EwsSeverity.critical:
        return 'Kritis';
      case EwsSeverity.warning:
        return 'Perhatian';
      case EwsSeverity.normal:
        return 'Aman';
    }
  }
}

class AttendanceAnalyticsSnapshot {
  final int totalRecords;
  final int totalHadir;
  final int totalTerlambat;
  final int totalIzin;
  final int totalSakit;
  final int totalAlpa;
  final double overallAttendancePercent;
  final List<DailyTrendPoint> dailyTrend;
  final List<ClassAttendanceStat> classStats;
  final List<EwsStudentAlert> ewsAlerts;
  final List<EwsStudentAlert> allStudentRecaps;

  const AttendanceAnalyticsSnapshot({
    required this.totalRecords,
    required this.totalHadir,
    required this.totalTerlambat,
    required this.totalIzin,
    required this.totalSakit,
    required this.totalAlpa,
    required this.overallAttendancePercent,
    required this.dailyTrend,
    required this.classStats,
    required this.ewsAlerts,
    required this.allStudentRecaps,
  });
}

class _MutableCounter {
  int hadir = 0;
  int terlambat = 0;
  int izin = 0;
  int sakit = 0;
  int alpa = 0;
}

/// Mesin analitik kehadiran & Early Warning System (EWS) berbasis pure Dart
/// untuk memantau tren harian, perbandingan antar kelas, dan siswa rawan bolos.
class AttendanceAnalyticsService {
  AttendanceAnalyticsService._();

  static String _normalizeStatus(dynamic raw) {
    final String lower = (raw ?? '').toString().trim().toLowerCase();
    if (lower == 'hadir' || lower.contains('terlambat')) return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpa' || lower == 'alpha') return 'Alpa';
    return 'Hadir';
  }

  static String formatWitaDateKey(DateTime dt) {
    final DateTime wita = dt.toUtc().add(const Duration(hours: 8));
    return '${wita.year.toString().padLeft(4, '0')}-'
        '${wita.month.toString().padLeft(2, '0')}-'
        '${wita.day.toString().padLeft(2, '0')}';
  }

  static String _shortDateLabel(String dateKey) {
    final List<String> parts = dateKey.split('-');
    if (parts.length == 3) {
      return '${parts[2]}/${parts[1]}';
    }
    return dateKey;
  }

  static String _extractDateKey(Map<String, dynamic> raw) {
    final String direct = (raw['tanggalKey'] ?? '').toString().trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(direct)) return direct;
    final dynamic ts = raw['waktuPresensi'] ??
        raw['waktu_absen'] ??
        raw['createdAt'] ??
        raw['created_at'];
    if (ts is Timestamp) return formatWitaDateKey(ts.toDate());
    if (ts is DateTime) return formatWitaDateKey(ts);
    if (ts is String) {
      final DateTime? parsed = DateTime.tryParse(ts.trim());
      if (parsed != null) return formatWitaDateKey(parsed);
    }
    return '';
  }

  static String _resolveStandardClass(dynamic raw) {
    final String clean = (raw ?? '').toString().trim();
    if (clean.isEmpty || clean == '-') return '';
    return ClassService.normalizeToStandardClassName(clean) ?? clean;
  }

  static EwsSeverity evaluateSeverity({
    required int total,
    required int alpa,
    required int terlambat,
    required double attendancePercent,
  }) {
    if (alpa >= 3 || (total >= 3 && attendancePercent < 65.0)) {
      return EwsSeverity.critical;
    }
    if (alpa >= 2 || (total >= 3 && attendancePercent < 75.0) || terlambat >= 3) {
      return EwsSeverity.warning;
    }
    return EwsSeverity.normal;
  }

  static String buildReasonSummary({
    required int total,
    required int alpa,
    required int terlambat,
    required double attendancePercent,
  }) {
    final List<String> reasons = <String>[];
    if (alpa >= 2) {
      reasons.add('${alpa}x Alpa');
    }
    if (total >= 3 && attendancePercent < 75.0) {
      reasons.add('Kehadiran ${attendancePercent.toStringAsFixed(0)}%');
    }
    if (terlambat >= 3) {
      reasons.add('Terlambat ${terlambat}x');
    }
    if (reasons.isEmpty) {
      return total > 0
          ? 'Kehadiran ${attendancePercent.toStringAsFixed(0)}%'
          : 'Belum ada catatan';
    }
    return reasons.join(' • ');
  }

  /// Menghitung seluruh metrik tren, perbandingan kelas, dan daftar EWS.
  static AttendanceAnalyticsSnapshot compute({
    required List<({String id, Map<String, dynamic> data})> studentDocs,
    required List<({String id, Map<String, dynamic> data})> attendanceDocs,
    int trendDays = 7,
    String? filterClass,
    Set<String>? allowedClasses,
    DateTime? referenceNow,
  }) {
    final DateTime nowWita =
        (referenceNow ?? DateTime.now()).toUtc().add(const Duration(hours: 8));
    final DateTime todayWita =
        DateTime.utc(nowWita.year, nowWita.month, nowWita.day);

    final Set<String>? normAllowed = allowedClasses
        ?.map((String c) => ClassService.normalizeClassName(_resolveStandardClass(c)))
        .where((String c) => c.isNotEmpty)
        .toSet();

    final String normFilterClass = (filterClass != null &&
            filterClass.trim().isNotEmpty &&
            filterClass != 'Semua Kelas')
        ? ClassService.normalizeClassName(_resolveStandardClass(filterClass))
        : '';

    bool classMatchesScope(String stdClass) {
      if (stdClass.isEmpty) return normFilterClass.isEmpty && normAllowed == null;
      final String norm = ClassService.normalizeClassName(stdClass);
      if (normAllowed != null && !normAllowed.contains(norm)) {
        return false;
      }
      if (normFilterClass.isNotEmpty && norm != normFilterClass) {
        return false;
      }
      return true;
    }

    // Bangun rentang tanggal tren (kronologis dari lama -> hari ini)
    final int safeTrendDays = trendDays.clamp(5, 30);
    final List<String> trendDateKeys = <String>[];
    final Map<String, _MutableCounter> dailyMap = <String, _MutableCounter>{};
    for (int i = safeTrendDays - 1; i >= 0; i--) {
      final DateTime d = todayWita.subtract(Duration(days: i));
      final String key =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      trendDateKeys.add(key);
      dailyMap[key] = _MutableCounter();
    }

    // Indeks identitas siswa
    final Map<String, ({String name, String nisn, String kelas})> studentByUid =
        <String, ({String name, String nisn, String kelas})>{};
    final Set<String> inactiveUids = <String>{};
    final Set<String> inactiveNisns = <String>{};
    final Map<String, String> uidByNisn = <String, String>{};
    final Map<String, _MutableCounter> studentCounters =
        <String, _MutableCounter>{};

    for (final s in studentDocs) {
      final Map<String, dynamic> d = s.data;
      final String role = (d['role'] ?? 'siswa').toString().trim().toLowerCase();
      if (role.isNotEmpty && role != 'siswa') continue;
      final String nisn = (d['nisn_nip'] ??
              d['nis_nip'] ??
              d['nisn'] ??
              d['nis'] ??
              '')
          .toString()
          .trim();
      if (!UserFieldHelper.isActiveAccount(d)) {
        inactiveUids.add(s.id);
        if (nisn.isNotEmpty && nisn != '-') inactiveNisns.add(nisn);
        continue;
      }

      final String stdClass = _resolveStandardClass(d['kelas']);
      if (!classMatchesScope(stdClass)) continue;

      final String name = (d['nama_lengkap'] ?? d['nama'] ?? 'Siswa')
          .toString()
          .trim();
      studentByUid[s.id] = (name: name, nisn: nisn, kelas: stdClass);
      studentCounters[s.id] = _MutableCounter();
      if (nisn.isNotEmpty && nisn != '-') {
        uidByNisn[nisn] = s.id;
      }
    }

    final Map<String, _MutableCounter> classMap = <String, _MutableCounter>{};
    for (final String stdName in ClassService.standardClassNames) {
      if (classMatchesScope(stdName)) {
        classMap[stdName] = _MutableCounter();
      }
    }

    int totalHadir = 0;
    int totalTerlambat = 0;
    int totalIzin = 0;
    int totalSakit = 0;
    int totalAlpa = 0;

    final Set<String> seenRecordKeys = <String>{};

    for (final rec in attendanceDocs) {
      final Map<String, dynamic> raw = rec.data;
      String uid = (raw['siswa_id'] ?? raw['userId'] ?? raw['uid'] ?? '')
          .toString()
          .trim();
      final String rawNisn =
          (raw['nisn'] ?? raw['nisn_nip'] ?? raw['nis_nip'] ?? '')
              .toString()
              .trim();
      if (uid.isEmpty && rawNisn.isNotEmpty && uidByNisn.containsKey(rawNisn)) {
        uid = uidByNisn[rawNisn]!;
      }
      if ((uid.isNotEmpty && inactiveUids.contains(uid)) ||
          (rawNisn.isNotEmpty && inactiveNisns.contains(rawNisn))) {
        continue;
      }
      final String verif = (raw['status_verifikasi'] ??
              raw['statusVerifikasi'] ??
              raw['status_pengajuan'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (verif == 'ditolak' || verif == 'menunggu') {
        continue;
      }

      final String stdClass = _resolveStandardClass(
        raw['kelas'] ??
            raw['kelasNormalized'] ??
            studentByUid[uid]?.kelas ??
            '',
      );
      if (!classMatchesScope(stdClass)) continue;

      final String dateKey = _extractDateKey(raw);
      final String sessionId =
          (raw['sessionId'] ?? raw['session_id'] ?? '').toString().trim();
      final String dedupKey = sessionId.isNotEmpty && uid.isNotEmpty
          ? '$sessionId|$uid'
          : rec.id;
      if (seenRecordKeys.contains(dedupKey)) continue;
      seenRecordKeys.add(dedupKey);

      final String rawStatusStr =
          (raw['status'] ?? raw['jenis'] ?? '').toString().trim().toLowerCase();
      final String status = _normalizeStatus(raw['status'] ?? raw['jenis']);
      final bool isLate = status == 'Hadir' &&
          (raw['is_late'] == true ||
              raw['isLate'] == true ||
              raw['terlambat'] == true ||
              rawStatusStr.contains('terlambat'));

      void addCount(_MutableCounter target) {
        switch (status) {
          case 'Hadir':
            target.hadir++;
            if (isLate) target.terlambat++;
            break;
          case 'Izin':
            target.izin++;
            break;
          case 'Sakit':
            target.sakit++;
            break;
          case 'Alpa':
            target.alpa++;
            break;
        }
      }

      switch (status) {
        case 'Hadir':
          totalHadir++;
          if (isLate) totalTerlambat++;
          break;
        case 'Izin':
          totalIzin++;
          break;
        case 'Sakit':
          totalSakit++;
          break;
        case 'Alpa':
          totalAlpa++;
          break;
      }

      if (dailyMap.containsKey(dateKey)) {
        addCount(dailyMap[dateKey]!);
      }

      if (stdClass.isNotEmpty) {
        classMap.putIfAbsent(stdClass, () => _MutableCounter());
        addCount(classMap[stdClass]!);
      }

      if (uid.isNotEmpty) {
        if (!studentByUid.containsKey(uid)) {
          studentByUid[uid] = (
            name: (raw['nama_lengkap'] ?? raw['userName'] ?? raw['nama'] ?? 'Siswa')
                .toString()
                .trim(),
            nisn: rawNisn,
            kelas: stdClass,
          );
          studentCounters[uid] = _MutableCounter();
        }
        addCount(studentCounters[uid]!);
      }
    }

    // Bangun daftar rekap siswa & EWS
    final Map<String, int> atRiskPerClass = <String, int>{};
    final List<EwsStudentAlert> allRecaps = <EwsStudentAlert>[];

    studentByUid.forEach((String uid, info) {
      final _MutableCounter c = studentCounters[uid] ?? _MutableCounter();
      final int total = c.hadir + c.izin + c.sakit + c.alpa;
      final double pct =
          total > 0 ? ((c.hadir / total) * 100.0).clamp(0.0, 100.0) : 0.0;
      final EwsSeverity severity = evaluateSeverity(
        total: total,
        alpa: c.alpa,
        terlambat: c.terlambat,
        attendancePercent: pct,
      );
      if (severity != EwsSeverity.normal && info.kelas.isNotEmpty) {
        atRiskPerClass[info.kelas] = (atRiskPerClass[info.kelas] ?? 0) + 1;
      }
      allRecaps.add(
        EwsStudentAlert(
          studentUid: uid,
          studentName: info.name,
          nisn: info.nisn,
          kelas: info.kelas,
          total: total,
          hadir: c.hadir,
          terlambat: c.terlambat,
          izin: c.izin,
          sakit: c.sakit,
          alpa: c.alpa,
          attendancePercent: pct,
          severity: severity,
          reasonSummary: buildReasonSummary(
            total: total,
            alpa: c.alpa,
            terlambat: c.terlambat,
            attendancePercent: pct,
          ),
        ),
      );
    });

    allRecaps.sort((EwsStudentAlert a, EwsStudentAlert b) {
      final int sevCmp = a.severity.index.compareTo(b.severity.index);
      if (sevCmp != 0) return sevCmp;
      final int pctCmp = a.attendancePercent.compareTo(b.attendancePercent);
      if (pctCmp != 0) return pctCmp;
      return b.alpa.compareTo(a.alpa);
    });

    final List<EwsStudentAlert> ewsAlerts = allRecaps
        .where((EwsStudentAlert e) => e.severity != EwsSeverity.normal)
        .toList();

    final List<DailyTrendPoint> dailyTrend = trendDateKeys.map((String key) {
      final _MutableCounter c = dailyMap[key]!;
      return DailyTrendPoint(
        dateKey: key,
        shortLabel: _shortDateLabel(key),
        hadir: c.hadir,
        terlambat: c.terlambat,
        izin: c.izin,
        sakit: c.sakit,
        alpa: c.alpa,
      );
    }).toList();

    final List<ClassAttendanceStat> classStats = classMap.entries.map((entry) {
      final _MutableCounter c = entry.value;
      return ClassAttendanceStat(
        className: entry.key,
        hadir: c.hadir,
        terlambat: c.terlambat,
        izin: c.izin,
        sakit: c.sakit,
        alpa: c.alpa,
        atRiskCount: atRiskPerClass[entry.key] ?? 0,
      );
    }).toList();

    final int totalRecords = totalHadir + totalIzin + totalSakit + totalAlpa;
    final double overallPct = totalRecords > 0
        ? ((totalHadir / totalRecords) * 100.0).clamp(0.0, 100.0)
        : 0.0;

    return AttendanceAnalyticsSnapshot(
      totalRecords: totalRecords,
      totalHadir: totalHadir,
      totalTerlambat: totalTerlambat,
      totalIzin: totalIzin,
      totalSakit: totalSakit,
      totalAlpa: totalAlpa,
      overallAttendancePercent: overallPct,
      dailyTrend: dailyTrend,
      classStats: classStats,
      ewsAlerts: ewsAlerts,
      allStudentRecaps: allRecaps,
    );
  }
}
