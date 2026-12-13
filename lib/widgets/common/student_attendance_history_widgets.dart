import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/models/student_attendance_models.dart';
import '../../data/repositories/class_service.dart';
import 'velora_responsive_containers.dart';

export '../../data/models/student_attendance_models.dart';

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
    if (ts is Timestamp) {
      return ts.toDate().toUtc().add(const Duration(hours: 8));
    }
    if (ts is DateTime) {
      return ts.toUtc().add(const Duration(hours: 8));
    }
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
      final DateTime dt = ts.toDate().toUtc().add(const Duration(hours: 8));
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

      final String verifAtt = (raw['status_verifikasi'] ??
              raw['statusVerifikasi'] ??
              raw['status_pengajuan'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (verifAtt == 'ditolak') continue;

      final bool isDailyLeave = raw['pengajuan_harian'] == true;
      final String leaveVerif = (raw['status'] ??
              raw['status_verifikasi'] ??
              raw['statusVerifikasi'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (leaveVerif == 'ditolak') continue;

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

      final bool isLate = raw['is_late'] == true ||
          raw['isLate'] == true ||
          raw['terlambat'] == true;
      final int lateMinutes = raw['terlambat_menit'] is num
          ? (raw['terlambat_menit'] as num).round()
          : int.tryParse((raw['terlambat_menit'] ?? '0').toString()) ?? 0;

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
          isLate: isLate,
          lateMinutes: lateMinutes,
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

      final String leaveVerif = (raw['status'] ??
              raw['status_verifikasi'] ??
              raw['statusVerifikasi'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (leaveVerif == 'ditolak') continue;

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
    int terlambat = 0;
    int izin = 0;
    int sakit = 0;
    int alpa = 0;
    for (final entry in sorted) {
      switch (entry.status) {
        case 'Hadir':
          hadir++;
          if (entry.isLate) terlambat++;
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
      terlambat: terlambat,
      izin: izin,
      sakit: sakit,
      alpa: alpa,
    );
  }
}

/// Halaman Penuh Riwayat Kehadiran Individu Siswa untuk Guru pada tab "Rekap Kelas".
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
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => StudentAttendanceHistorySheet(
          studentUid: studentUid,
          studentName: studentName,
          studentNisn: studentNisn,
          studentClass: studentClass,
          teacherMapel: teacherMapel,
          onEditStatus: onEditStatus,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String initial = studentName.trim().isNotEmpty
        ? studentName.trim()[0].toUpperCase()
        : 'S';

    return Scaffold(
      backgroundColor: StudentAttendanceHistoryHelper.bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: 'Riwayat Kehadiran Siswa',
        subtitle: '$studentClass • $teacherMapel',
        desktopActions: onEditStatus == null
            ? const <Widget>[]
            : <Widget>[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: StudentAttendanceHistoryHelper.navyDark,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: onEditStatus,
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: Text(
                    'Ubah Status Kehadiran',
                    style: AppTypography.button(
                      fontSize: 13.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
      ),
      body: ResponsivePageContainer(
        type: ResponsivePageWidth.form,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: studentUid.trim().isNotEmpty
              ? FirebaseFirestore.instance
                  .collection('attendance_records')
                  .where(
                    Filter.or(
                      Filter('siswa_id', isEqualTo: studentUid.trim()),
                      Filter('userId', isEqualTo: studentUid.trim()),
                      Filter('uid', isEqualTo: studentUid.trim()),
                    ),
                  )
                  .snapshots()
              : FirebaseFirestore.instance
                  .collection('attendance_records')
                  .where('nisn', isEqualTo: studentNisn.trim())
                  .snapshots(),
          builder: (context, attSnap) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: studentUid.trim().isNotEmpty
                  ? FirebaseFirestore.instance
                      .collection('izin')
                      .where(
                        Filter.or(
                          Filter('siswa_id', isEqualTo: studentUid.trim()),
                          Filter('userId', isEqualTo: studentUid.trim()),
                          Filter('uid', isEqualTo: studentUid.trim()),
                        ),
                      )
                      .snapshots()
                  : FirebaseFirestore.instance
                      .collection('izin')
                      .where('nisn', isEqualTo: studentNisn.trim())
                      .snapshots(),
              builder: (context, leaveSnap) {
                if ((attSnap.connectionState == ConnectionState.waiting &&
                        !attSnap.hasData) ||
                    (leaveSnap.connectionState == ConnectionState.waiting &&
                        !leaveSnap.hasData)) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: StudentAttendanceHistoryHelper.navyDark,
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
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // KARTU IDENTITAS SISWA & MAPEL
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 23,
                                  backgroundColor: const Color(0xFFEAF2FF),
                                  child: Text(
                                    initial,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: StudentAttendanceHistoryHelper
                                          .navyDark,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        studentName,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: StudentAttendanceHistoryHelper
                                              .navyDark,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'NISN: $studentNisn • $studentClass',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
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
                                    size: 15,
                                    color:
                                        StudentAttendanceHistoryHelper.navyDark,
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      'Mata Pelajaran: $teacherMapel',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: StudentAttendanceHistoryHelper
                                            .navyDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildPercentageCard(summary),
                      const SizedBox(height: 10),
                      _buildFourStatsRow(summary),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(
                            Icons.history_rounded,
                            size: 16,
                            color: StudentAttendanceHistoryHelper.navyDark,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'Catatan Pertemuan & Tanggal',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: StudentAttendanceHistoryHelper.navyDark,
                              ),
                            ),
                          ),
                          Text(
                            '${summary.total} Catatan',
                            style: const TextStyle(
                              fontSize: 11.5,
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
      bottomNavigationBar: (onEditStatus == null ||
              ResponsiveLayout.isDesktop(context))
          ? null
          : VeloraFormBottomBar(
              maxWidth: 820,
              alignRightOnDesktop: true,
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: StudentAttendanceHistoryHelper.navyDark,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onEditStatus,
                  icon: const Icon(Icons.edit_note_rounded, size: 19),
                  label: Text(
                    'Ubah Status Kehadiran',
                    style: AppTypography.button(
                      fontSize: 14.5,
                      color: Colors.white,
                    ),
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
                        style: AppTypography.clockStatus(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkMuted,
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
