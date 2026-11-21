import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/class_service.dart';

/// Model terstandar untuk satu baris riwayat kehadiran siswa (dari `attendance_records` / `izin`).
class StudentAttendanceEntry {
  final String docId;
  final String status; // Hadir | Izin | Sakit | Alpa
  final String mapel;
  final String kelas;
  final int? pertemuanKe;
  final String tanggalKey;
  final String dateDisplay;
  final String timeDisplay;
  final String note;
  final bool isDailyLeave;
  final DateTime sortTime;

  const StudentAttendanceEntry({
    required this.docId,
    required this.status,
    required this.mapel,
    required this.kelas,
    required this.pertemuanKe,
    required this.tanggalKey,
    required this.dateDisplay,
    required this.timeDisplay,
    required this.note,
    required this.isDailyLeave,
    required this.sortTime,
  });
}

class StudentAttendanceSummaryData {
  final List<StudentAttendanceEntry> entries;
  final int hadir;
  final int izin;
  final int sakit;
  final int alpa;

  const StudentAttendanceSummaryData({
    required this.entries,
    required this.hadir,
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

class StudentAttendanceHistoryHelper {
  static const Color navyDark = Color(0xFF0B2454);
  static const Color brightBlue = Color(0xFF1769D2);
  static const Color bgSoft = Color(0xFFF3F6FC);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color orangeWarning = Color(0xFFF59E0B);
  static const Color redDanger = Color(0xFFDC2626);

  static String normalizeStatus(String raw) {
    final String lower = raw.trim().toLowerCase();
    if (lower == 'hadir') return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpa' || lower == 'alpha') return 'Alpa';
    return raw.trim().isNotEmpty ? raw.trim() : 'Hadir';
  }

  static Color statusTextColor(String status) {
    switch (normalizeStatus(status)) {
      case 'Hadir':
        return greenSuccess;
      case 'Izin':
        return brightBlue;
      case 'Sakit':
        return orangeWarning;
      case 'Alpa':
        return redDanger;
      default:
        return navyDark;
    }
  }

  static Color statusBgColor(String status) {
    switch (normalizeStatus(status)) {
      case 'Hadir':
        return const Color(0xFFE1F7EE);
      case 'Izin':
        return const Color(0xFFEAF2FF);
      case 'Sakit':
        return const Color(0xFFFFFBEB);
      case 'Alpa':
        return const Color(0xFFFEF2F2);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  static IconData statusIcon(String status) {
    switch (normalizeStatus(status)) {
      case 'Hadir':
        return Icons.check_circle_rounded;
      case 'Izin':
        return Icons.assignment_rounded;
      case 'Sakit':
        return Icons.healing_rounded;
      case 'Alpa':
        return Icons.cancel_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  static String formatDateIndonesia(DateTime dt) {
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = months[(dt.month - 1).clamp(0, 11)];
    return '$day $month ${dt.year}';
  }

  static String formatDateKey(DateTime dt) {
    final String y = dt.year.toString().padLeft(4, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? _parseDateKey(String key) {
    final RegExpMatch? m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
    if (m == null) return null;
    final int? y = int.tryParse(m.group(1) ?? '');
    final int? mo = int.tryParse(m.group(2) ?? '');
    final int? d = int.tryParse(m.group(3) ?? '');
    if (y == null || mo == null || d == null) return null;
    return DateTime(y, mo, d);
  }

  static DateTime _extractDateTime(Map<String, dynamic> raw) {
    final dynamic ts = raw['waktuPresensi'] ??
        raw['waktu_absen'] ??
        raw['waktu_koreksi'] ??
        raw['createdAt'] ??
        raw['created_at'];
    if (ts is Timestamp) return ts.toDate();
    if (ts is DateTime) return ts;
    final String key = (raw['tanggalKey'] ?? '').toString().trim();
    final DateTime? parsedKey = _parseDateKey(key);
    if (parsedKey != null) return parsedKey;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  static String _formatTimeWita(Map<String, dynamic> raw, bool isDailyLeave) {
    if (isDailyLeave) return 'Satu Hari Penuh';
    final dynamic ts = raw['waktuPresensi'] ??
        raw['waktu_absen'] ??
        raw['waktu_koreksi'] ??
        raw['createdAt'] ??
        raw['created_at'];
    if (ts is Timestamp) {
      final DateTime dt = ts.toDate();
      final String h = dt.hour.toString().padLeft(2, '0');
      final String m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m WITA';
    }
    if (ts is String && ts.trim().isNotEmpty) {
      return ts.trim();
    }
    return '-';
  }

  static bool _matchesStudent(
    Map<String, dynamic> raw,
    String docId, {
    required String studentUid,
    required String studentNisn,
  }) {
    final String cleanUid = studentUid.trim();
    final String cleanNisn = studentNisn.trim();

    if (cleanUid.isNotEmpty) {
      final List<String> uidFields = <String>[
        (raw['siswa_id'] ?? '').toString().trim(),
        (raw['userId'] ?? '').toString().trim(),
        (raw['uid'] ?? '').toString().trim(),
      ];
      if (uidFields.contains(cleanUid) || docId == cleanUid) {
        return true;
      }
    }

    if (cleanNisn.isNotEmpty && cleanNisn != '-') {
      final List<String> nisnFields = <String>[
        (raw['nisn'] ?? '').toString().trim(),
        (raw['nisn_nip'] ?? '').toString().trim(),
        (raw['nis_nip'] ?? '').toString().trim(),
      ];
      if (nisnFields.contains(cleanNisn)) {
        return true;
      }
    }

    return false;
  }

  /// Mengumpulkan, menormalisasi, menyaring, dan mengurutkan riwayat kehadiran siswa
  /// secara aman (tanpa membutuhkan composite index Firestore & tanpa memodifikasi list read-only).
  static StudentAttendanceSummaryData buildSummary({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> attendanceDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leaveDocs,
    required String studentUid,
    required String studentNisn,
    String? filterSubject,
    String? filterClass,
  }) {
    final String normSubject = (filterSubject ?? '').trim().toLowerCase();
    final String normClass =
        ClassService.normalizeClassName((filterClass ?? '').trim());

    final List<StudentAttendanceEntry> collected = <StudentAttendanceEntry>[];
    final Set<String> seenDailyLeaveKeys = <String>{};
    final Set<String> seenSessionKeys = <String>{};

    // 1. Proses dokumen dari koleksi `attendance_records`
    for (final doc in attendanceDocs) {
      final Map<String, dynamic> raw = doc.data();
      if (!_matchesStudent(
        raw,
        doc.id,
        studentUid: studentUid,
        studentNisn: studentNisn,
      )) {
        continue;
      }

      final bool isDailyLeave = raw['pengajuan_harian'] == true;
      final String docKelas =
          (raw['kelas'] ?? raw['kelasNormalized'] ?? '').toString().trim();
      if (normClass.isNotEmpty &&
          docKelas.isNotEmpty &&
          ClassService.normalizeClassName(docKelas) != normClass) {
        continue;
      }

      final String status = normalizeStatus(
        (raw['status'] ?? raw['jenis'] ?? 'Hadir').toString(),
      );
      final String rawMapel = (raw['mataPelajaran'] ??
              raw['mata_pelajaran'] ??
              raw['mapel'] ??
              '')
          .toString()
          .trim();

      if (normSubject.isNotEmpty && !isDailyLeave) {
        if (rawMapel.isNotEmpty && rawMapel.toLowerCase() != normSubject) {
          continue;
        }
      }

      final DateTime sortTime = _extractDateTime(raw);
      final String tanggalKey = (raw['tanggalKey'] ?? '').toString().trim().isNotEmpty
          ? (raw['tanggalKey'] ?? '').toString().trim()
          : (sortTime.millisecondsSinceEpoch > 0 ? formatDateKey(sortTime) : '');

      if (isDailyLeave && tanggalKey.isNotEmpty) {
        if (seenDailyLeaveKeys.contains(tanggalKey)) continue;
        seenDailyLeaveKeys.add(tanggalKey);
      }

      final String sessionId =
          (raw['sessionId'] ?? raw['session_id'] ?? '').toString().trim();
      if (!isDailyLeave && sessionId.isNotEmpty) {
        final String dedupSession = '$sessionId|${rawMapel.toLowerCase()}';
        if (seenSessionKeys.contains(dedupSession)) continue;
        seenSessionKeys.add(dedupSession);
      }

      final int? pertemuan = int.tryParse(
        (raw['pertemuanKe'] ?? raw['pertemuan_ke'] ?? '').toString().trim(),
      );
      final String tanggalLabel = (raw['tanggalLabel'] ?? '').toString().trim();
      final String dateDisplay = tanggalLabel.isNotEmpty
          ? tanggalLabel
          : (sortTime.millisecondsSinceEpoch > 0
              ? formatDateIndonesia(sortTime)
              : (tanggalKey.isNotEmpty ? tanggalKey : '-'));
      final String note = (raw['catatan_guru'] ??
              raw['alasan'] ??
              raw['keterangan'] ??
              '')
          .toString()
          .trim();

      collected.add(
        StudentAttendanceEntry(
          docId: doc.id,
          status: status,
          mapel: rawMapel.isNotEmpty
              ? rawMapel
              : (isDailyLeave ? '$status Harian' : 'Mata Pelajaran'),
          kelas: docKelas,
          pertemuanKe: pertemuan,
          tanggalKey: tanggalKey,
          dateDisplay: dateDisplay,
          timeDisplay: _formatTimeWita(raw, isDailyLeave),
          note: note,
          isDailyLeave: isDailyLeave,
          sortTime: sortTime,
        ),
      );
    }

    // 2. Gabungkan dokumen pengajuan harian dari koleksi `izin` yang belum tercatat di atas
    for (final doc in leaveDocs) {
      final Map<String, dynamic> raw = doc.data();
      if (!_matchesStudent(
        raw,
        doc.id,
        studentUid: studentUid,
        studentNisn: studentNisn,
      )) {
        continue;
      }

      final String docKelas =
          (raw['kelas'] ?? raw['kelasNormalized'] ?? '').toString().trim();
      if (normClass.isNotEmpty &&
          docKelas.isNotEmpty &&
          ClassService.normalizeClassName(docKelas) != normClass) {
        continue;
      }

      final DateTime sortTime = _extractDateTime(raw);
      final String tanggalKey = (raw['tanggalKey'] ?? '').toString().trim().isNotEmpty
          ? (raw['tanggalKey'] ?? '').toString().trim()
          : (sortTime.millisecondsSinceEpoch > 0 ? formatDateKey(sortTime) : '');

      if (tanggalKey.isNotEmpty && seenDailyLeaveKeys.contains(tanggalKey)) {
        continue;
      }
      if (tanggalKey.isNotEmpty) {
        seenDailyLeaveKeys.add(tanggalKey);
      }

      final String status = normalizeStatus(
        (raw['jenis'] ?? raw['status'] ?? 'Izin').toString(),
      );
      final String tanggalLabel = (raw['tanggalLabel'] ?? '').toString().trim();
      final String dateDisplay = tanggalLabel.isNotEmpty
          ? tanggalLabel
          : (sortTime.millisecondsSinceEpoch > 0
              ? formatDateIndonesia(sortTime)
              : (tanggalKey.isNotEmpty ? tanggalKey : '-'));
      final String note =
          (raw['alasan'] ?? raw['keterangan'] ?? '').toString().trim();

      collected.add(
        StudentAttendanceEntry(
          docId: 'izin_${doc.id}',
          status: status,
          mapel: '$status Harian',
          kelas: docKelas,
          pertemuanKe: null,
          tanggalKey: tanggalKey,
          dateDisplay: dateDisplay,
          timeDisplay: 'Satu Hari Penuh',
          note: note,
          isDailyLeave: true,
          sortTime: sortTime,
        ),
      );
    }

    // Urutkan list mutable dari yang paling baru ke paling lama
    final List<StudentAttendanceEntry> sorted =
        List<StudentAttendanceEntry>.of(collected)
          ..sort((a, b) => b.sortTime.compareTo(a.sortTime));

    int hadir = 0;
    int izin = 0;
    int sakit = 0;
    int alpa = 0;
    for (final entry in sorted) {
      switch (entry.status) {
        case 'Hadir':
          hadir++;
          break;
        case 'Izin':
          izin++;
          break;
        case 'Sakit':
          sakit++;
          break;
        case 'Alpa':
          alpa++;
          break;
      }
    }

    return StudentAttendanceSummaryData(
      entries: sorted,
      hadir: hadir,
      izin: izin,
      sakit: sakit,
      alpa: alpa,
    );
  }
}

/// Modal Riwayat Kehadiran Individu Siswa untuk Guru pada tab "Rekap Kelas".
class StudentAttendanceHistorySheet extends StatelessWidget {
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String teacherMapel;
  final VoidCallback? onEditStatus;

  const StudentAttendanceHistorySheet({
    super.key,
    required this.studentUid,
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
    required this.teacherMapel,
    this.onEditStatus,
  });

  static Future<void> show(
    BuildContext context, {
    required String studentUid,
    required String studentName,
    required String studentNisn,
    required String studentClass,
    required String teacherMapel,
    VoidCallback? onEditStatus,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StudentAttendanceHistorySheet(
        studentUid: studentUid,
        studentName: studentName,
        studentNisn: studentNisn,
        studentClass: studentClass,
        teacherMapel: teacherMapel,
        onEditStatus: onEditStatus,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double maxHeight = MediaQuery.of(context).size.height * 0.88;
    final String initial = studentName.trim().isNotEmpty
        ? studentName.trim()[0].toUpperCase()
        : 'S';

    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 680,
            maxHeight: maxHeight,
          ),
          child: Container(
            decoration: const BoxDecoration(
              color: StudentAttendanceHistoryHelper.bgSoft,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // HEADER PUTIH IDENTITAS SISWA
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 14),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(22)),
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: const Color(0xFFEAF2FF),
                            child: Text(
                              initial,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: StudentAttendanceHistoryHelper.navyDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Riwayat Kehadiran Siswa',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        StudentAttendanceHistoryHelper.brightBlue,
                                  ),
                                ),
                                Text(
                                  studentName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color:
                                        StudentAttendanceHistoryHelper.navyDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'NISN: $studentNisn • $studentClass',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Tutup',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: StudentAttendanceHistoryHelper.bgSoft,
                                borderRadius: BorderRadius.circular(10),
                                border:
                                    Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.menu_book_rounded,
                                    size: 14,
                                    color:
                                        StudentAttendanceHistoryHelper.navyDark,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      teacherMapel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: StudentAttendanceHistoryHelper
                                            .navyDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (onEditStatus != null) ...[
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    StudentAttendanceHistoryHelper.navyDark,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () {
                                Navigator.of(context).pop();
                                onEditStatus!();
                              },
                              icon: const Icon(
                                Icons.edit_note_rounded,
                                size: 16,
                              ),
                              label: const Text(
                                'Ubah Status',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // ISI RIWAYAT REAL-TIME
                Flexible(
                  child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: FirebaseFirestore.instance
                        .collection('attendance_records')
                        .limit(250)
                        .snapshots(),
                    builder: (context, attSnap) {
                      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: FirebaseFirestore.instance
                            .collection('izin')
                            .limit(150)
                            .snapshots(),
                        builder: (context, leaveSnap) {
                          if ((attSnap.connectionState ==
                                      ConnectionState.waiting &&
                                  !attSnap.hasData) ||
                              (leaveSnap.connectionState ==
                                      ConnectionState.waiting &&
                                  !leaveSnap.hasData)) {
                            return const Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(
                                child: CircularProgressIndicator(
                                  color: StudentAttendanceHistoryHelper.navyDark,
                                ),
                              ),
                            );
                          }

                          final StudentAttendanceSummaryData summary =
                              StudentAttendanceHistoryHelper.buildSummary(
                            attendanceDocs: attSnap.data?.docs ?? const [],
                            leaveDocs: leaveSnap.data?.docs ?? const [],
                            studentUid: studentUid,
                            studentNisn: studentNisn,
                            filterSubject: teacherMapel,
                            filterClass: studentClass,
                          );

                          return SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildPercentageCard(summary),
                                const SizedBox(height: 10),
                                _buildFourStatsRow(summary),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.history_rounded,
                                      size: 16,
                                      color: StudentAttendanceHistoryHelper
                                          .navyDark,
                                    ),
                                    const SizedBox(width: 6),
                                    const Expanded(
                                      child: Text(
                                        'Catatan Pertemuan & Tanggal',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: StudentAttendanceHistoryHelper
                                              .navyDark,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${summary.total} Catatan',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (summary.entries.isEmpty)
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(20),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    child: const Column(
                                      children: [
                                        Icon(
                                          Icons.fact_check_outlined,
                                          size: 34,
                                          color: Color(0xFF94A3B8),
                                        ),
                                        SizedBox(height: 8),
                                        Text(
                                          'Belum ada riwayat kehadiran tercatat untuk mata pelajaran ini.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  ...summary.entries.map(_buildEntryTile),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPercentageCard(StudentAttendanceSummaryData summary) {
    final bool isLow = summary.isLowAttendance;
    final bool hasData = summary.total > 0;
    final Color accentColor = !hasData
        ? const Color(0xFF64748B)
        : (isLow
            ? StudentAttendanceHistoryHelper.redDanger
            : StudentAttendanceHistoryHelper.greenSuccess);
    final Color cardBg = isLow ? const Color(0xFFFEF2F2) : Colors.white;
    final Color cardBorder = isLow
        ? const Color(0xFFFCA5A5)
        : const Color(0xFFE2E8F0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cardBorder),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: hasData
                      ? (summary.attendancePercent / 100.0).clamp(0.0, 1.0)
                      : 0.0,
                  strokeWidth: 6,
                  backgroundColor: isLow
                      ? const Color(0xFFFEE2E2)
                      : const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        hasData
                            ? '${summary.attendancePercent.toStringAsFixed(0)}%'
                            : '-',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isLow
                              ? StudentAttendanceHistoryHelper.redDanger
                              : StudentAttendanceHistoryHelper.navyDark,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasData
                      ? '${summary.hadir} dari ${summary.total} Pertemuan Hadir'
                      : 'Belum Ada Pertemuan Tercatat',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isLow
                        ? const Color(0xFF991B1B)
                        : StudentAttendanceHistoryHelper.navyDark,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      isLow
                          ? Icons.warning_amber_rounded
                          : (hasData
                              ? Icons.verified_rounded
                              : Icons.info_outline_rounded),
                      size: 15,
                      color: isLow
                          ? StudentAttendanceHistoryHelper.redDanger
                          : accentColor,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        isLow
                            ? 'Peringatan: Kehadiran di bawah batas minimal 75%'
                            : (hasData
                                ? 'Persentase kehadiran memenuhi batas minimal 75%'
                                : 'Data akan muncul otomatis saat presensi tercatat'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isLow
                              ? const Color(0xFFB91C1C)
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFourStatsRow(StudentAttendanceSummaryData summary) {
    return Row(
      children: [
        Expanded(
          child: _buildMiniStatBox(
            label: 'Hadir',
            count: summary.hadir,
            color: StudentAttendanceHistoryHelper.greenSuccess,
            bgColor: const Color(0xFFE1F7EE),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _buildMiniStatBox(
            label: 'Izin',
            count: summary.izin,
            color: StudentAttendanceHistoryHelper.brightBlue,
            bgColor: const Color(0xFFEAF2FF),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _buildMiniStatBox(
            label: 'Sakit',
            count: summary.sakit,
            color: StudentAttendanceHistoryHelper.orangeWarning,
            bgColor: const Color(0xFFFFFBEB),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _buildMiniStatBox(
            label: 'Alpa',
            count: summary.alpa,
            color: StudentAttendanceHistoryHelper.redDanger,
            bgColor: const Color(0xFFFEF2F2),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniStatBox({
    required String label,
    required int count,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryTile(StudentAttendanceEntry entry) {
    final Color statusColor =
        StudentAttendanceHistoryHelper.statusTextColor(entry.status);
    final Color statusBg =
        StudentAttendanceHistoryHelper.statusBgColor(entry.status);
    final IconData statusIcon =
        StudentAttendanceHistoryHelper.statusIcon(entry.status);

    final String titleText = entry.pertemuanKe != null && entry.pertemuanKe! > 0
        ? 'Pertemuan ${entry.pertemuanKe} • ${entry.dateDisplay}'
        : '${entry.isDailyLeave ? '${entry.status} Harian' : entry.mapel} • ${entry.dateDisplay}';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(statusIcon, size: 18, color: statusColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        titleText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: StudentAttendanceHistoryHelper.navyDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        entry.status,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 12,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        entry.timeDisplay,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                if (entry.note.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: StudentAttendanceHistoryHelper.bgSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Keterangan: ${entry.note}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF475569),
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu Ringkasan "Riwayat Kehadiran" Siswa di halaman Detail Pengguna Admin.
class AdminStudentAttendanceSummaryCard extends StatelessWidget {
  final String studentUid;
  final String studentNisn;

  const AdminStudentAttendanceSummaryCard({
    super.key,
    required this.studentUid,
    required this.studentNisn,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('attendance_records')
          .limit(250)
          .snapshots(),
      builder: (context, attSnap) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('izin')
              .limit(150)
              .snapshots(),
          builder: (context, leaveSnap) {
            final bool isLoading =
                (attSnap.connectionState == ConnectionState.waiting &&
                        !attSnap.hasData) ||
                    (leaveSnap.connectionState == ConnectionState.waiting &&
                        !leaveSnap.hasData);

            final StudentAttendanceSummaryData summary =
                StudentAttendanceHistoryHelper.buildSummary(
              attendanceDocs: attSnap.data?.docs ?? const [],
              leaveDocs: leaveSnap.data?.docs ?? const [],
              studentUid: studentUid,
              studentNisn: studentNisn,
            );

            final bool hasData = summary.total > 0;
            final bool isLow = summary.isLowAttendance;
            final List<StudentAttendanceEntry> recentFive =
                summary.entries.take(5).toList();

            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isLow
                      ? const Color(0xFFFCA5A5)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isLow
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          Icons.fact_check_rounded,
                          size: 16,
                          color: isLow
                              ? StudentAttendanceHistoryHelper.redDanger
                              : StudentAttendanceHistoryHelper.navyDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Riwayat Kehadiran',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: StudentAttendanceHistoryHelper.navyDark,
                              ),
                            ),
                            Text(
                              'Ringkasan kehadiran & 5 catatan terbaru',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: !hasData
                              ? const Color(0xFFF1F5F9)
                              : (isLow
                                  ? const Color(0xFFFEF2F2)
                                  : const Color(0xFFE1F7EE)),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          !hasData
                              ? '0%'
                              : '${summary.attendancePercent.toStringAsFixed(0)}%',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: !hasData
                                ? const Color(0xFF64748B)
                                : (isLow
                                    ? StudentAttendanceHistoryHelper.redDanger
                                    : StudentAttendanceHistoryHelper
                                        .greenSuccess),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: StudentAttendanceHistoryHelper.navyDark,
                          ),
                        ),
                      ),
                    )
                  else ...[
                    if (isLow) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              size: 15,
                              color: StudentAttendanceHistoryHelper.redDanger,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Kehadiran di bawah 75% (${summary.hadir}/${summary.total} pertemuan).',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFB91C1C),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: _buildCompactCountPill(
                            label: 'Hadir',
                            count: summary.hadir,
                            color: StudentAttendanceHistoryHelper.greenSuccess,
                            bg: const Color(0xFFE1F7EE),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: _buildCompactCountPill(
                            label: 'Izin',
                            count: summary.izin,
                            color: StudentAttendanceHistoryHelper.brightBlue,
                            bg: const Color(0xFFEAF2FF),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: _buildCompactCountPill(
                            label: 'Sakit',
                            count: summary.sakit,
                            color: StudentAttendanceHistoryHelper.orangeWarning,
                            bg: const Color(0xFFFFFBEB),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: _buildCompactCountPill(
                            label: 'Alpa',
                            count: summary.alpa,
                            color: StudentAttendanceHistoryHelper.redDanger,
                            bg: const Color(0xFFFEF2F2),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (recentFive.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: StudentAttendanceHistoryHelper.bgSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'Belum ada catatan kehadiran untuk siswa ini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      )
                    else ...[
                      const Text(
                        '5 Catatan Kehadiran Terbaru',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...recentFive.map(_buildCompactHistoryRow),
                      if (summary.total > 5)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Menampilkan 5 dari ${summary.total} catatan kehadiran terbaru.',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFF64748B),
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                    ],
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCompactCountPill({
    required String label,
    required int count,
    required Color color,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: color,
                height: 1.1,
              ),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactHistoryRow(StudentAttendanceEntry entry) {
    final Color statusColor =
        StudentAttendanceHistoryHelper.statusTextColor(entry.status);
    final Color statusBg =
        StudentAttendanceHistoryHelper.statusBgColor(entry.status);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: StudentAttendanceHistoryHelper.bgSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.pertemuanKe != null && entry.pertemuanKe! > 0
                      ? '${entry.mapel} (P${entry.pertemuanKe})'
                      : entry.mapel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: StudentAttendanceHistoryHelper.navyDark,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '${entry.dateDisplay} • ${entry.timeDisplay}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF64748B),
                  ),
                ),
                if (entry.note.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF475569),
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              entry.status,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
