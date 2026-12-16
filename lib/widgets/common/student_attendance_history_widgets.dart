import 'dart:convert';
import 'dart:typed_data';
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

  static String extractPhotoUrl(Map<String, dynamic> raw) {
    const List<String> keys = <String>[
      'foto_url',
      'photoUrl',
      'photo_url',
      'selfie_url',
      'selfieUrl',
      'bukti_url',
      'buktiUrl',
      'lampiran_url',
      'attachment_url',
    ];
    for (final String k in keys) {
      final String val = (raw[k] ?? '').toString().trim();
      if (val.isNotEmpty &&
          (val.startsWith('http://') || val.startsWith('https://'))) {
        return val;
      }
    }
    return '';
  }

  static String extractImageBase64(Map<String, dynamic> raw) {
    const List<String> keys = <String>[
      'selfie_base64',
      'photoBase64',
      'foto_base64',
      'lampiran_base64',
      'attachment_base64',
      'bukti_base64',
    ];
    for (final String k in keys) {
      final String val = (raw[k] ?? '').toString().trim();
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  static Uint8List? tryDecodeBase64(String raw) {
    final String clean = raw.trim();
    if (clean.isEmpty) return null;
    try {
      final String payload =
          clean.contains(',') ? clean.split(',').last.trim() : clean;
      if (payload.isEmpty) return null;
      return base64Decode(payload);
    } catch (_) {
      return null;
    }
  }

  static String formatMethodLabel(
    String rawMethod, {
    required bool isDailyLeave,
    required String status,
  }) {
    final String norm = rawMethod.trim().toLowerCase();
    if (isDailyLeave) return 'Pengajuan Izin / Sakit Harian';
    switch (norm) {
      case 'selfie_liveness_ai':
      case 'mlkit_active_liveness':
        return 'Selfie + Liveness AI & GPS';
      case 'selfie_face_ai':
      case 'mlkit_face_detection':
        return 'Selfie + Deteksi Wajah & GPS';
      case 'selfie_gps':
      case 'web_camera':
      case 'camera_capture':
        return 'Selfie Kamera & GPS';
      case 'qr_darurat':
      case 'qr_darurat_offline':
        return 'QR Presensi Darurat';
      case 'manual_guru':
      case 'koreksi_guru':
      case 'override_guru':
        return 'Input / Koreksi Manual Guru';
      case 'auto_alpa':
      case 'session_closed_alpa':
        return 'Otomatis saat Sesi Ditutup';
    }
    if (norm.contains('qr')) return 'QR Presensi Darurat';
    if (norm.contains('selfie') || norm.contains('camera')) {
      return 'Selfie Kamera & GPS';
    }
    if (norm.contains('manual') || norm.contains('override')) {
      return 'Input / Koreksi Manual Guru';
    }
    if (norm.isNotEmpty) return rawMethod.trim();
    if (status == 'Alpa') return 'Tidak Melakukan Presensi';
    if (status == 'Izin' || status == 'Sakit') return 'Catatan Ketidakhadiran';
    return 'Presensi Terverifikasi';
  }

  static int _statusPriority(String status) {
    switch (normalizeStatus(status)) {
      case 'Hadir':
        return 4;
      case 'Sakit':
        return 3;
      case 'Izin':
        return 2;
      case 'Alpa':
        return 1;
      default:
        return 0;
    }
  }

  static bool _shouldReplaceEntry(
    StudentAttendanceEntry current,
    StudentAttendanceEntry candidate,
  ) {
    final int curP = _statusPriority(current.status);
    final int canP = _statusPriority(candidate.status);
    if (canP != curP) return canP > curP;
    if (candidate.hasPhoto != current.hasPhoto) return candidate.hasPhoto;
    return candidate.sortTime.isAfter(current.sortTime);
  }

  static String _extractVerificationStatus(Map<String, dynamic> raw) {
    final String rawVerif = (raw['status_verifikasi'] ??
            raw['statusVerifikasi'] ??
            raw['status_pengajuan'] ??
            '')
        .toString()
        .trim();
    if (rawVerif.isNotEmpty) return rawVerif;
    final String rawStatus = (raw['status'] ?? '').toString().trim().toLowerCase();
    if (rawStatus == 'ditolak' ||
        rawStatus == 'menunggu' ||
        rawStatus == 'disetujui') {
      return (raw['status'] ?? '').toString().trim();
    }
    return '';
  }

  static double? _parseNullableDouble(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim());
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
    final Map<String, int> sessionIndexMap = <String, int>{};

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

      final String verifLabel = _extractVerificationStatus(raw);
      final String verifLower = verifLabel.toLowerCase();
      if (verifLower == 'ditolak' || verifLower == 'rejected') continue;

      final bool isDailyLeave = raw['pengajuan_harian'] == true;
      if (isDailyLeave &&
          (verifLower == 'menunggu' || verifLower == 'pending')) {
        continue;
      }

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

      final String metodeRaw = (raw['metode_presensi'] ??
              raw['face_verification_method'] ??
              raw['metode'] ??
              '')
          .toString()
          .trim();
      final String jarakRaw =
          (raw['jarak_meter'] ?? raw['jarak'] ?? '').toString().trim();
      final String akurasiRaw = (raw['akurasi_gps'] ?? '').toString().trim();
      final double? faceScore = _parseNullableDouble(raw['face_match_score']);
      final String faceLabel =
          (raw['face_match_label'] ?? '').toString().trim();
      final bool livenessOk = raw['liveness_verified'] == true;

      final StudentAttendanceEntry entry = StudentAttendanceEntry(
        docId: doc.id,
        sessionId: sessionId,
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
        photoUrl: extractPhotoUrl(raw),
        imageBase64: extractImageBase64(raw),
        metodePresensi: metodeRaw,
        jarakMeter: jarakRaw == '-' ? '' : jarakRaw,
        akurasiGps: akurasiRaw == '-' ? '' : akurasiRaw,
        faceMatchScore: faceScore,
        faceMatchLabel: faceLabel,
        livenessVerified: livenessOk,
        verificationStatus: verifLabel,
        sortTime: sortTime,
      );

      if (!isDailyLeave && sessionId.isNotEmpty) {
        final String dedupSession = '$sessionId|${rawMapel.toLowerCase()}';
        final int? existingIdx = sessionIndexMap[dedupSession];
        if (existingIdx != null) {
          if (_shouldReplaceEntry(collected[existingIdx], entry)) {
            collected[existingIdx] = entry;
          }
          continue;
        }
        sessionIndexMap[dedupSession] = collected.length;
      }

      collected.add(entry);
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

      final String verifLabel = _extractVerificationStatus(raw);
      final String verifLower = verifLabel.toLowerCase();
      if (verifLower == 'ditolak' ||
          verifLower == 'rejected' ||
          verifLower == 'menunggu' ||
          verifLower == 'pending') {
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
          photoUrl: extractPhotoUrl(raw),
          imageBase64: extractImageBase64(raw),
          metodePresensi: 'pengajuan_izin',
          verificationStatus: verifLabel.isEmpty ? 'Disetujui' : verifLabel,
          sortTime: sortTime,
        ),
      );
    }

    // Urutkan list mutable dari yang paling baru ke paling lama
    final List<StudentAttendanceEntry> sorted =
        List<StudentAttendanceEntry>.of(collected)
          ..sort((a, b) {
            final int cmp = b.sortTime.compareTo(a.sortTime);
            if (cmp != 0) return cmp;
            return (b.pertemuanKe ?? 0).compareTo(a.pertemuanKe ?? 0);
          });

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
                        ...summary.entries.map(
                          (StudentAttendanceEntry entry) =>
                              _buildEntryTile(context, entry),
                        ),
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

  Widget _buildEntryTile(BuildContext context, StudentAttendanceEntry entry) {
    final Color statusColor =
        StudentAttendanceHistoryHelper.statusTextColor(entry.status);
    final Color statusBg =
        StudentAttendanceHistoryHelper.statusBgColor(entry.status);
    final IconData statusIcon =
        StudentAttendanceHistoryHelper.statusIcon(entry.status);

    final String titleText = entry.pertemuanKe != null && entry.pertemuanKe! > 0
        ? 'Pertemuan ${entry.pertemuanKe} • ${entry.dateDisplay}'
        : '${entry.isDailyLeave ? '${entry.status} Harian' : entry.mapel} • ${entry.dateDisplay}';
    final String methodShort = StudentAttendanceHistoryHelper.formatMethodLabel(
      entry.metodePresensi,
      isDailyLeave: entry.isDailyLeave,
      status: entry.status,
    );
    final List<String> metaParts = <String>[
      entry.timeDisplay,
      if (entry.jarakMeter.isNotEmpty) entry.jarakMeter,
      if (entry.status == 'Hadir' && methodShort.isNotEmpty) methodShort,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          hoverColor: const Color(0xFFF8FAFC),
          onTap: () => _openEntryDetailModal(context, entry),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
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
                                fontSize: 12.8,
                                fontWeight: FontWeight.bold,
                                color: StudentAttendanceHistoryHelper.navyDark,
                              ),
                            ),
                          ),
                          if (entry.hasPhoto) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFBFDBFE),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.photo_camera_outlined,
                                    size: 11,
                                    color: StudentAttendanceHistoryHelper
                                        .brightBlue,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Foto',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: StudentAttendanceHistoryHelper
                                          .brightBlue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (entry.isLate) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFFDE68A),
                                ),
                              ),
                              child: Text(
                                entry.lateMinutes > 0
                                    ? 'Terlambat +${entry.lateMinutes}m'
                                    : 'Terlambat',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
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
                      const SizedBox(height: 4),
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
                              metaParts.join(' • '),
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
                const SizedBox(width: 6),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openEntryDetailModal(
    BuildContext context,
    StudentAttendanceEntry entry,
  ) {
    return showVeloraAdaptiveModal<void>(
      context: context,
      maxWidth: 560,
      builder: (BuildContext modalCtx) => _StudentAttendanceEntryDetailDialog(
        entry: entry,
        studentUid: studentUid,
        studentName: studentName,
        studentNisn: studentNisn,
        studentClass: studentClass,
        teacherMapel: teacherMapel,
        onEditStatus: onEditStatus,
      ),
    );
  }
}

class _StudentAttendanceEntryDetailDialog extends StatefulWidget {
  final StudentAttendanceEntry entry;
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String teacherMapel;
  final VoidCallback? onEditStatus;

  const _StudentAttendanceEntryDetailDialog({
    required this.entry,
    required this.studentUid,
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
    required this.teacherMapel,
    this.onEditStatus,
  });

  @override
  State<_StudentAttendanceEntryDetailDialog> createState() =>
      _StudentAttendanceEntryDetailDialogState();
}

class _StudentAttendanceEntryDetailDialogState
    extends State<_StudentAttendanceEntryDetailDialog> {
  String _resolvedPhotoUrl = '';
  Uint8List? _resolvedPhotoBytes;
  String _resolvedJarak = '';
  String _resolvedAkurasi = '';
  String _resolvedMetode = '';
  bool _isLoadingFallback = false;

  @override
  void initState() {
    super.initState();
    _resolvedPhotoUrl = widget.entry.photoUrl;
    _resolvedPhotoBytes =
        StudentAttendanceHistoryHelper.tryDecodeBase64(widget.entry.imageBase64);
    _resolvedJarak = widget.entry.jarakMeter;
    _resolvedAkurasi = widget.entry.akurasiGps;
    _resolvedMetode = widget.entry.metodePresensi;

    final bool needsFallbackLookup = _resolvedPhotoBytes == null &&
        _resolvedPhotoUrl.isEmpty &&
        widget.entry.sessionId.trim().isNotEmpty &&
        widget.studentUid.trim().isNotEmpty &&
        widget.entry.status == 'Hadir';
    if (needsFallbackLookup) {
      _loadFallbackSessionProof();
    }
  }

  Future<void> _loadFallbackSessionProof() async {
    setState(() => _isLoadingFallback = true);
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('sessions')
          .doc(widget.entry.sessionId.trim())
          .collection('presensi')
          .doc(widget.studentUid.trim())
          .get()
          .timeout(const Duration(seconds: 5));
      final Map<String, dynamic>? raw = snap.data();
      if (!mounted || raw == null) {
        if (mounted) setState(() => _isLoadingFallback = false);
        return;
      }
      final String url = StudentAttendanceHistoryHelper.extractPhotoUrl(raw);
      final String b64 = StudentAttendanceHistoryHelper.extractImageBase64(raw);
      final Uint8List? bytes =
          StudentAttendanceHistoryHelper.tryDecodeBase64(b64);
      final String jarak =
          (raw['jarak_meter'] ?? raw['jarak'] ?? '').toString().trim();
      final String akurasi = (raw['akurasi_gps'] ?? '').toString().trim();
      final String metode = (raw['metode_presensi'] ??
              raw['face_verification_method'] ??
              '')
          .toString()
          .trim();

      setState(() {
        if (url.isNotEmpty) _resolvedPhotoUrl = url;
        if (bytes != null) _resolvedPhotoBytes = bytes;
        if (_resolvedJarak.isEmpty && jarak.isNotEmpty && jarak != '-') {
          _resolvedJarak = jarak;
        }
        if (_resolvedAkurasi.isEmpty && akurasi.isNotEmpty && akurasi != '-') {
          _resolvedAkurasi = akurasi;
        }
        if (_resolvedMetode.isEmpty && metode.isNotEmpty) {
          _resolvedMetode = metode;
        }
        _isLoadingFallback = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingFallback = false);
    }
  }

  void _openFullScreenPhoto(BuildContext context) {
    if (_resolvedPhotoBytes == null && _resolvedPhotoUrl.isEmpty) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (BuildContext ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: _resolvedPhotoBytes != null
                    ? Image.memory(
                        _resolvedPhotoBytes!,
                        fit: BoxFit.contain,
                      )
                    : Image.network(
                        _resolvedPhotoUrl,
                        fit: BoxFit.contain,
                      ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: AppTypography.supporting(
                fontSize: 12.2,
                color: AppTypography.inkMuted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.dataValue(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: valueColor ?? AppTypography.inkHeading,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final StudentAttendanceEntry entry = widget.entry;
    final Color statusColor =
        StudentAttendanceHistoryHelper.statusTextColor(entry.status);
    final Color statusBg =
        StudentAttendanceHistoryHelper.statusBgColor(entry.status);
    final IconData statusIcon =
        StudentAttendanceHistoryHelper.statusIcon(entry.status);
    final bool hasProofPhoto =
        _resolvedPhotoBytes != null || _resolvedPhotoUrl.isNotEmpty;
    final bool isLeave = entry.status == 'Izin' || entry.status == 'Sakit';
    final String pertemuanLabel =
        entry.pertemuanKe != null && entry.pertemuanKe! > 0
            ? 'Pertemuan ${entry.pertemuanKe}'
            : (entry.isDailyLeave ? '${entry.status} Harian' : 'Sesi KBM');
    final String methodLabel = StudentAttendanceHistoryHelper.formatMethodLabel(
      _resolvedMetode,
      isDailyLeave: entry.isDailyLeave,
      status: entry.status,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Modal
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(statusIcon, size: 22, color: statusColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Detail Hasil Presensi',
                      style: AppTypography.sectionTitle(
                        fontSize: 16,
                        color: StudentAttendanceHistoryHelper.navyDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$pertemuanLabel • ${entry.dateDisplay}',
                      style: AppTypography.supporting(
                        fontSize: 12.2,
                        color: AppTypography.inkMuted,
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
          const SizedBox(height: 14),

          // Foto Bukti Selfie / Lampiran Surat Izin
          if (_isLoadingFallback)
            Container(
              height: 140,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: StudentAttendanceHistoryHelper.navyDark,
                ),
              ),
            )
          else if (hasProofPhoto)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isLeave ? 'LAMPIRAN BUKTI SURAT' : 'FOTO BUKTI PRESENSI',
                  style: AppTypography.groupLabel(
                    fontSize: 10.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
                const SizedBox(height: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _openFullScreenPhoto(context),
                  child: Container(
                    width: double.infinity,
                    height: 230,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _resolvedPhotoBytes != null
                            ? Image.memory(
                                _resolvedPhotoBytes!,
                                fit: BoxFit.contain,
                              )
                            : Image.network(
                                _resolvedPhotoUrl,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => const Center(
                                  child: Text(
                                    'Foto tidak dapat dimuat',
                                    style: TextStyle(color: Colors.white70),
                                  ),
                                ),
                              ),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.62),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.zoom_in_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Perbesar Foto',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.no_photography_outlined,
                    size: 19,
                    color: Color(0xFF94A3B8),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      entry.status == 'Alpa'
                          ? 'Tidak ada bukti foto karena siswa tercatat Alpa pada pertemuan ini.'
                          : isLeave
                              ? 'Tidak ada lampiran foto surat pada pengajuan ini.'
                              : 'Tidak ada lampiran foto selfie (dicatat lewat QR Darurat atau input manual).',
                      style: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkMuted,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 14),

          // Rincian Metadata Verifikasi
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                _buildDetailRow(
                  'Status Kehadiran',
                  entry.isLate && entry.lateMinutes > 0
                      ? '${entry.status} (Terlambat +${entry.lateMinutes} mnt)'
                      : (entry.isLate
                          ? '${entry.status} (Terlambat)'
                          : entry.status),
                  valueColor: statusColor,
                ),
                const Divider(height: 10, color: Color(0xFFE2E8F0)),
                _buildDetailRow('Nama Siswa', widget.studentName),
                _buildDetailRow(
                  'NISN / Kelas',
                  '${widget.studentNisn} • ${widget.studentClass}',
                ),
                _buildDetailRow('Mata Pelajaran', entry.mapel),
                _buildDetailRow('Waktu Tercatat', entry.timeDisplay),
                _buildDetailRow('Metode Presensi', methodLabel),
                if (_resolvedJarak.isNotEmpty)
                  _buildDetailRow('Jarak dari Sekolah', _resolvedJarak),
                if (_resolvedAkurasi.isNotEmpty)
                  _buildDetailRow('Akurasi GPS', _resolvedAkurasi),
                if (entry.faceMatchScore != null)
                  _buildDetailRow(
                    'Verifikasi Wajah',
                    entry.faceMatchLabel.isNotEmpty
                        ? '${entry.faceMatchScore!.toStringAsFixed(0)}% (${entry.faceMatchLabel})'
                        : '${entry.faceMatchScore!.toStringAsFixed(0)}%',
                  ),
                if (entry.livenessVerified)
                  _buildDetailRow(
                    'Liveness Check',
                    'Terverifikasi',
                    valueColor: StudentAttendanceHistoryHelper.greenSuccess,
                  ),
              ],
            ),
          ),

          if (entry.note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Keterangan / Catatan',
                    style: AppTypography.groupLabel(
                      fontSize: 10.5,
                      color: AppTypography.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.note,
                    style: AppTypography.body(
                      fontSize: 12.5,
                      color: AppTypography.inkSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Tombol Aksi
          Row(
            children: [
              if (widget.onEditStatus != null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: StudentAttendanceHistoryHelper.navyDark,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onEditStatus!();
                    },
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text('Ubah Status'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: StudentAttendanceHistoryHelper.navyDark,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
