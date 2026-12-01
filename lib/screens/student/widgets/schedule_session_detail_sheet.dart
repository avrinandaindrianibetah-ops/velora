import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/theme/app_typography.dart';
import 'local_image_preview.dart';

/// Model data terpadu untuk menampilkan rincian jadwal, status sesi guru,
/// serta bukti kehadiran / pengajuan izin siswa pada [ScheduleSessionDetailSheet].
class StudentScheduleSessionDetail {
  final String scheduleId;
  final String subjectName;
  final IconData subjectIcon;
  final Color subjectIconColor;
  final String classNameDisplay;
  final String categoryLabel;
  final String cleanRoomName;
  final String teacherLabel;
  final bool isTeacherLinked;
  final String teacherRawName;
  final String dayName;
  final String startTime;
  final String endTime;
  final String timeRangeLabel;
  final bool isToday;

  // Status sesi guru hari ini (kosong jika belum ada sesi dibuka)
  final String sessionId;
  final bool isSessionActive;
  final bool isSessionClosed;
  final DateTime? sessionOpenedAt;
  final DateTime? sessionClosedAt;
  final String sessionCloseDeadlineLabel;
  final int? pertemuanKe;

  // Status kehadiran / izin siswa hari ini (kosong jika belum tercatat)
  final String attendanceStatus; // '', 'Hadir', 'Izin', 'Sakit', 'Alpa'
  final DateTime? recordedAt;
  final String recordedTimeWita;
  final String gpsDistanceLabel;
  final String gpsAccuracyLabel;
  final bool isPendingSync;
  final String reason;
  final String verificationStatus; // '', 'Menunggu', 'Disetujui', 'Ditolak'
  final String photoUrl;
  final String photoBase64;
  final String localPhotoPath;
  final String attachmentName;
  final bool isDailyLeave;

  const StudentScheduleSessionDetail({
    required this.scheduleId,
    required this.subjectName,
    required this.subjectIcon,
    required this.subjectIconColor,
    required this.classNameDisplay,
    required this.categoryLabel,
    required this.cleanRoomName,
    required this.teacherLabel,
    required this.isTeacherLinked,
    required this.teacherRawName,
    required this.dayName,
    required this.startTime,
    required this.endTime,
    required this.timeRangeLabel,
    required this.isToday,
    this.sessionId = '',
    this.isSessionActive = false,
    this.isSessionClosed = false,
    this.sessionOpenedAt,
    this.sessionClosedAt,
    this.sessionCloseDeadlineLabel = '',
    this.pertemuanKe,
    this.attendanceStatus = '',
    this.recordedAt,
    this.recordedTimeWita = '',
    this.gpsDistanceLabel = '',
    this.gpsAccuracyLabel = '',
    this.isPendingSync = false,
    this.reason = '',
    this.verificationStatus = '',
    this.photoUrl = '',
    this.photoBase64 = '',
    this.localPhotoPath = '',
    this.attachmentName = '',
    this.isDailyLeave = false,
  });

  /// Label pil status real-time sesuai prioritas domain VELORA.
  String get resolvedStatusLabel {
    if (!isToday) return 'Terjadwal';
    final String lower = attendanceStatus.trim().toLowerCase();
    if (lower == 'hadir') return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpa' || lower == 'alpha') return 'Alpa';
    if (isSessionActive) return 'Sesi Dibuka';
    if (isSessionClosed) return 'Sesi Selesai';
    final int? endMin = _parseHHmmToMinutes(endTime);
    if (endMin != null) {
      final DateTime nowWita =
          DateTime.now().toUtc().add(const Duration(hours: 8));
      final int nowMin = (nowWita.hour * 60) + nowWita.minute;
      if (nowMin > endMin) return 'Sesi Selesai';
    }
    return 'Terjadwal';
  }

  bool get canSubmitPresenceNow =>
      isToday && isSessionActive && sessionId.isNotEmpty && attendanceStatus.isEmpty;

  static int? _parseHHmmToMinutes(String raw) {
    final RegExpMatch? match = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (match == null) return null;
    final int? h = int.tryParse(match.group(1) ?? '');
    final int? m = int.tryParse(match.group(2) ?? '');
    if (h == null || m == null) return null;
    return (h * 60) + m;
  }
}

/// Membuka [ScheduleSessionDetailSheet] secara seragam dari Beranda Siswa
/// maupun Tab Jadwal Pelajaran Siswa.
Future<void> showScheduleSessionDetailSheet(
  BuildContext context, {
  required StudentScheduleSessionDetail detail,
  VoidCallback? onOpenPresence,
  VoidCallback? onRequestLeave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (BuildContext sheetContext) {
      return ScheduleSessionDetailSheet(
        detail: detail,
        onOpenPresence: onOpenPresence,
        onRequestLeave: onRequestLeave,
      );
    },
  );
}

/// Modal Bottom Sheet terpadu untuk detail mata pelajaran, status sesi presensi
/// berdasarkan waktu WITA saat ini, dan bukti catatan kehadiran/izin siswa.
class ScheduleSessionDetailSheet extends StatefulWidget {
  final StudentScheduleSessionDetail detail;
  final VoidCallback? onOpenPresence;
  final VoidCallback? onRequestLeave;

  const ScheduleSessionDetailSheet({
    super.key,
    required this.detail,
    this.onOpenPresence,
    this.onRequestLeave,
  });

  @override
  State<ScheduleSessionDetailSheet> createState() =>
      _ScheduleSessionDetailSheetState();
}

class _ScheduleSessionDetailSheetState
    extends State<ScheduleSessionDetailSheet> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _tealDark = Color(0xFF0F766E);
  static const Color _tealDot = Color(0xFF14B8A6);
  static const Color _greenText = Color(0xFF15803D);
  static const Color _amberText = Color(0xFFB45309);
  static const Color _redText = Color(0xFFDC2626);

  Timer? _tickTimer;
  DateTime _nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));
  Uint8List? _decodedPhotoBytes;

  @override
  void initState() {
    super.initState();
    _decodedPhotoBytes = _tryDecodeBase64(widget.detail.photoBase64);
    if (widget.detail.isToday) {
      _tickTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!mounted) return;
        setState(() {
          _nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));
        });
      });
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  Uint8List? _tryDecodeBase64(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final String payload =
          trimmed.contains(',') ? trimmed.split(',').last.trim() : trimmed;
      final Uint8List bytes = base64Decode(payload);
      return bytes.isNotEmpty ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  String _formatClockHHmm(DateTime? dt) {
    if (dt == null || dt.millisecondsSinceEpoch <= 0) return '';
    final DateTime wita = dt.toUtc().add(const Duration(hours: 8));
    final String h = wita.hour.toString().padLeft(2, '0');
    final String m = wita.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _cleanHHmm(String raw) {
    final RegExpMatch? match = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (match == null) {
      return raw
          .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
          .trim();
    }
    final String h = (match.group(1) ?? '00').padLeft(2, '0');
    final String m = (match.group(2) ?? '00').padLeft(2, '0');
    return '$h:$m';
  }

  String _formatCountdownMinutes(int totalMinutes) {
    if (totalMinutes <= 1) return 'sebentar lagi';
    final int hours = totalMinutes ~/ 60;
    final int mins = totalMinutes % 60;
    if (hours <= 0) return '$mins menit lagi';
    if (mins == 0) return '$hours jam lagi';
    return '$hours jam $mins menit lagi';
  }

  String _formatDistanceDisplay(String raw) {
    final String clean = raw.trim();
    if (clean.isEmpty || clean == '-') return '';
    final RegExpMatch? m =
        RegExp(r'([0-9]+(?:[.,][0-9]+)?)').firstMatch(clean);
    if (m == null) return clean;
    final double? val = double.tryParse((m.group(1) ?? '').replaceAll(',', '.'));
    if (val == null || val.isNaN || val.isInfinite || val < 0) return clean;
    final bool isAlreadyKm = clean.toLowerCase().contains('km');
    final double meters = isAlreadyKm ? val * 1000.0 : val;
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    final double km = meters / 1000.0;
    final List<String> parts = km.toStringAsFixed(1).split('.');
    final String intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (Match match) => '${match[1]}.',
    );
    final String decPart = parts.length > 1 ? parts[1] : '0';
    return '$intPart,$decPart km';
  }

  bool get _hasVisualProof {
    if (widget.detail.photoUrl.trim().isNotEmpty) return true;
    if (_decodedPhotoBytes != null && _decodedPhotoBytes!.isNotEmpty) {
      return true;
    }
    if (localImageFileExists(widget.detail.localPhotoPath)) return true;
    return false;
  }

  Widget? _buildProofImage({BoxFit fit = BoxFit.cover}) {
    final String url = widget.detail.photoUrl.trim();
    if (url.isNotEmpty) {
      return Image.network(
        url,
        fit: fit,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _brightBlue,
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) => Center(
          child: Text(
            'Pratinjau gambar tidak tersedia',
            style: AppTypography.supporting(fontSize: 12),
          ),
        ),
      );
    }
    if (_decodedPhotoBytes != null && _decodedPhotoBytes!.isNotEmpty) {
      return Image.memory(
        _decodedPhotoBytes!,
        fit: fit,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    return buildLocalImagePreview(widget.detail.localPhotoPath, fit: fit);
  }

  void _openFullScreenPhoto(String title) {
    final Widget? fullImg = _buildProofImage(fit: BoxFit.contain);
    if (fullImg == null) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.primaryInfo(
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    color: const Color(0xFF090E1A),
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.72,
                    ),
                    child: InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 4.0,
                      child: fullImg,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  ({Color bg, Color border, Color text, bool showLiveDot}) _statusPillStyle(
    String status,
  ) {
    switch (status) {
      case 'Hadir':
        return (
          bg: const Color(0xFFDCFCE7),
          border: const Color(0xFFBBF7D0),
          text: _greenText,
          showLiveDot: false,
        );
      case 'Izin':
        return (
          bg: const Color(0xFFEFF6FF),
          border: const Color(0xFFBFDBFE),
          text: _brightBlue,
          showLiveDot: false,
        );
      case 'Sakit':
        return (
          bg: const Color(0xFFFFFBEB),
          border: const Color(0xFFFDE68A),
          text: _amberText,
          showLiveDot: false,
        );
      case 'Alpa':
        return (
          bg: const Color(0xFFFEF2F2),
          border: const Color(0xFFFECACA),
          text: _redText,
          showLiveDot: false,
        );
      case 'Sesi Dibuka':
        return (
          bg: const Color(0xFFF0FDFA),
          border: const Color(0xFF99F6E4),
          text: _tealDark,
          showLiveDot: true,
        );
      case 'Sesi Selesai':
      case 'Terjadwal':
      default:
        return (
          bg: const Color(0xFFF1F5F9),
          border: const Color(0xFFE2E8F0),
          text: AppTypography.inkSecondary,
          showLiveDot: false,
        );
    }
  }

  Widget _buildSessionTimeContextCard() {
    final StudentScheduleSessionDetail d = widget.detail;
    final String cleanStart = _cleanHHmm(d.startTime);
    final String cleanEnd = _cleanHHmm(d.endTime);

    Widget statusIndicator;
    String statusMessage;
    String? secondaryNote;
    Color statusTextColor = AppTypography.inkSecondary;

    if (d.isToday && d.isSessionActive) {
      final String openedClock = _formatClockHHmm(d.sessionOpenedAt);
      final String openedText =
          openedClock.isNotEmpty ? openedClock : (cleanStart.isNotEmpty ? cleanStart : '-');
      statusIndicator = Container(
        width: 8,
        height: 8,
        margin: const EdgeInsets.only(top: 5),
        decoration: const BoxDecoration(
          color: Color(0xFF16A34A),
          shape: BoxShape.circle,
        ),
      );
      statusMessage = 'Sesi dibuka pukul $openedText WITA';
      statusTextColor = _tealDark;

      final String cleanDeadline = _cleanHHmm(d.sessionCloseDeadlineLabel);
      if (cleanDeadline.isNotEmpty) {
        secondaryNote = 'Batas presensi hingga $cleanDeadline WITA';
      } else if (d.pertemuanKe != null && d.pertemuanKe! > 0) {
        secondaryNote = 'Pertemuan ${d.pertemuanKe} sedang berlangsung';
      }
    } else if (d.isToday && d.isSessionClosed) {
      final String openedClock = _formatClockHHmm(d.sessionOpenedAt);
      final String closedClock = _formatClockHHmm(d.sessionClosedAt);
      statusIndicator = const Padding(
        padding: EdgeInsets.only(top: 2),
        child: Icon(
          Icons.lock_clock_outlined,
          size: 16,
          color: AppTypography.inkMuted,
        ),
      );
      if (openedClock.isNotEmpty && closedClock.isNotEmpty) {
        statusMessage =
            'Sesi berlangsung pukul $openedClock – $closedClock WITA (Ditutup)';
      } else if (openedClock.isNotEmpty) {
        statusMessage = 'Sesi dibuka pukul $openedClock WITA (Ditutup)';
      } else {
        statusMessage = 'Sesi presensi hari ini telah ditutup oleh guru.';
      }
      statusTextColor = AppTypography.inkSecondary;
    } else if (!d.isToday) {
      statusIndicator = const Padding(
        padding: EdgeInsets.only(top: 2),
        child: Icon(
          Icons.event_note_outlined,
          size: 16,
          color: _brightBlue,
        ),
      );
      final String startPart =
          cleanStart.isNotEmpty ? ', pukul $cleanStart WITA' : '';
      statusMessage =
          'Dijadwalkan pada hari ${d.dayName}$startPart. Sesi presensi dibuka oleh guru saat pelajaran berlangsung.';
      statusTextColor = AppTypography.inkSecondary;
    } else {
      // Hari ini, belum ada sesi yang dibuka guru
      final int? startMin =
          StudentScheduleSessionDetail._parseHHmmToMinutes(d.startTime);
      final int? endMin =
          StudentScheduleSessionDetail._parseHHmmToMinutes(d.endTime);
      final int nowMin = (_nowWita.hour * 60) + _nowWita.minute;

      if (startMin != null && nowMin < startMin) {
        final int diff = startMin - nowMin;
        final String countdown = _formatCountdownMinutes(diff);
        statusIndicator = const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.hourglass_top_rounded,
            size: 16,
            color: _brightBlue,
          ),
        );
        statusMessage =
            'Dimulai pukul $cleanStart WITA ($countdown) — menunggu guru membuka sesi.';
        statusTextColor = AppTypography.inkSecondary;
      } else if (endMin != null && nowMin > endMin) {
        statusIndicator = const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.schedule_outlined,
            size: 16,
            color: AppTypography.inkMuted,
          ),
        );
        statusMessage = cleanEnd.isNotEmpty
            ? 'Jam pelajaran berakhir pukul $cleanEnd WITA — tidak ada sesi presensi yang dibuka.'
            : 'Jam pelajaran hari ini telah berakhir.';
        statusTextColor = AppTypography.inkMuted;
      } else {
        statusIndicator = const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.pending_actions_rounded,
            size: 16,
            color: _amberText,
          ),
        );
        statusMessage =
            'Jam pelajaran sedang berlangsung — menunggu guru membuka sesi presensi.';
        statusTextColor = AppTypography.inkSecondary;
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'WAKTU & SESI PRESENSI',
            style: AppTypography.groupLabel(fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 16,
                color: _navyDark,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${d.dayName} • ${d.timeRangeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.clockStatus(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _navyDark,
                  ),
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              thickness: 0.8,
              color: Color(0xFFE2E8F0),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              statusIndicator,
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusMessage,
                      style: AppTypography.clockStatus(
                        fontSize: 12.5,
                        fontWeight: (d.isToday && d.isSessionActive)
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: statusTextColor,
                        letterSpacing: -0.1,
                        height: 1.4,
                      ),
                    ),
                    if (secondaryNote != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        secondaryNote,
                        style: AppTypography.clockStatus(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkMuted,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCleanInfoRow({
    required String label,
    required Widget valueWidget,
    Color dividerColor = const Color(0xFFE2E8F0),
    bool showTopDivider = true,
  }) {
    return Column(
      children: [
        if (showTopDivider)
          Divider(height: 1, thickness: 0.8, color: dividerColor),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 118,
                child: Text(
                  label,
                  style: AppTypography.supporting(
                    fontSize: 12,
                    color: AppTypography.inkSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: valueWidget,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProofPreviewTile({
    required String title,
    required Color borderColor,
  }) {
    final Widget? img = _buildProofImage(fit: BoxFit.cover);
    if (img == null) return const SizedBox.shrink();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openFullScreenPhoto(title),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                height: 132,
                child: img,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.zoom_in_rounded,
                      size: 15,
                      color: AppTypography.inkMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Ketuk foto untuk memperbesar',
                        style: AppTypography.supporting(
                          fontSize: 11.5,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAttendanceStatusBlock() {
    final StudentScheduleSessionDetail d = widget.detail;
    final String lower = d.attendanceStatus.trim().toLowerCase();
    if (lower.isEmpty) return const SizedBox.shrink();

    // 1. HADIR
    if (lower == 'hadir') {
      final String formattedDist = _formatDistanceDisplay(d.gpsDistanceLabel);
      final String recordedText = d.recordedTimeWita.trim().isNotEmpty
          ? d.recordedTimeWita.trim()
          : (_formatClockHHmm(d.recordedAt).isNotEmpty
              ? '${_formatClockHHmm(d.recordedAt)} WITA'
              : 'Tercatat hari ini');

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFBBF7D0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 17,
                  color: _greenText,
                ),
                const SizedBox(width: 7),
                Text(
                  'STATUS KEHADIRAN ANDA',
                  style: AppTypography.groupLabel(
                    fontSize: 11,
                    color: _greenText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _buildCleanInfoRow(
              label: 'Status',
              showTopDivider: false,
              dividerColor: const Color(0xFFDCFCE7),
              valueWidget: Text(
                'Hadir',
                textAlign: TextAlign.right,
                style: AppTypography.primaryInfo(
                  fontSize: 13.5,
                  color: _greenText,
                ),
              ),
            ),
            _buildCleanInfoRow(
              label: 'Waktu Tercatat',
              dividerColor: const Color(0xFFDCFCE7),
              valueWidget: Text(
                recordedText,
                textAlign: TextAlign.right,
                style: AppTypography.clockStatus(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _navyDark,
                ),
              ),
            ),
            if (formattedDist.isNotEmpty)
              _buildCleanInfoRow(
                label: 'Verifikasi Lokasi',
                dividerColor: const Color(0xFFDCFCE7),
                valueWidget: Text(
                  d.gpsAccuracyLabel.trim().isNotEmpty
                      ? '$formattedDist (Akurasi ${d.gpsAccuracyLabel.trim()})'
                      : formattedDist,
                  textAlign: TextAlign.right,
                  style: AppTypography.clockStatus(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: _navyDark,
                  ),
                ),
              ),
            _buildCleanInfoRow(
              label: 'Status Data',
              dividerColor: const Color(0xFFDCFCE7),
              valueWidget: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    d.isPendingSync
                        ? Icons.cloud_upload_outlined
                        : Icons.cloud_done_outlined,
                    size: 14,
                    color: d.isPendingSync ? _amberText : _greenText,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      d.isPendingSync
                          ? 'Menunggu sinkronisasi'
                          : 'Tersimpan di server',
                      textAlign: TextAlign.right,
                      style: AppTypography.subtitle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: d.isPendingSync ? _amberText : _greenText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_hasVisualProof) ...[
              const SizedBox(height: 6),
              _buildProofPreviewTile(
                title: 'Foto Verifikasi Kehadiran',
                borderColor: const Color(0xFFBBF7D0),
              ),
              const SizedBox(height: 4),
            ],
          ],
        ),
      );
    }

    // 2. IZIN / SAKIT
    if (lower == 'izin' || lower == 'sakit') {
      final bool isIzin = lower == 'izin';
      final Color bg =
          isIzin ? const Color(0xFFEFF6FF) : const Color(0xFFFFFBEB);
      final Color border =
          isIzin ? const Color(0xFFBFDBFE) : const Color(0xFFFDE68A);
      final Color divider =
          isIzin ? const Color(0xFFDBEAFE) : const Color(0xFFFEF3C7);
      final Color accent = isIzin ? _brightBlue : _amberText;

      final String verifLabel = d.verificationStatus.trim().isNotEmpty
          ? d.verificationStatus.trim()
          : 'Menunggu';
      Color verifBg = const Color(0xFFFEF3C7);
      Color verifText = _amberText;
      if (verifLabel == 'Disetujui') {
        verifBg = const Color(0xFFDCFCE7);
        verifText = _greenText;
      } else if (verifLabel == 'Ditolak') {
        verifBg = const Color(0xFFFEE2E2);
        verifText = _redText;
      }

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isIzin
                      ? Icons.assignment_turned_in_rounded
                      : Icons.medical_services_outlined,
                  size: 17,
                  color: accent,
                ),
                const SizedBox(width: 7),
                Text(
                  'STATUS KEHADIRAN ANDA',
                  style: AppTypography.groupLabel(
                    fontSize: 11,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _buildCleanInfoRow(
              label: 'Status',
              showTopDivider: false,
              dividerColor: divider,
              valueWidget: Text(
                d.isDailyLeave
                    ? '${d.attendanceStatus} (Satu Hari Penuh)'
                    : d.attendanceStatus,
                textAlign: TextAlign.right,
                style: AppTypography.primaryInfo(
                  fontSize: 13.5,
                  color: accent,
                ),
              ),
            ),
            _buildCleanInfoRow(
              label: 'Verifikasi Guru',
              dividerColor: divider,
              valueWidget: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: verifBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  verifLabel,
                  style: AppTypography.subtitle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: verifText,
                  ),
                ),
              ),
            ),
            if (d.reason.trim().isNotEmpty)
              _buildCleanInfoRow(
                label: 'Alasan',
                dividerColor: divider,
                valueWidget: Text(
                  d.reason.trim(),
                  textAlign: TextAlign.right,
                  style: AppTypography.body(
                    fontSize: 12.5,
                    color: AppTypography.inkBody,
                    height: 1.4,
                  ),
                ),
              ),
            if (_hasVisualProof) ...[
              const SizedBox(height: 6),
              _buildProofPreviewTile(
                title: 'Lampiran Bukti ${d.attendanceStatus}',
                borderColor: border,
              ),
              const SizedBox(height: 4),
            ] else if (d.attachmentName.trim().isNotEmpty)
              _buildCleanInfoRow(
                label: 'Lampiran Bukti',
                dividerColor: divider,
                valueWidget: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.attach_file_rounded, size: 14, color: accent),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        d.attachmentName.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: AppTypography.subtitle(
                          fontSize: 12,
                          color: _navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    // 3. ALPA
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.cancel_outlined,
            size: 19,
            color: _redText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alpa',
                  style: AppTypography.primaryInfo(
                    fontSize: 14,
                    color: _redText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tidak tercatat hadir hingga sesi ditutup',
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: const Color(0xFF991B1B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterActions() {
    final StudentScheduleSessionDetail d = widget.detail;

    if (d.canSubmitPresenceNow && widget.onOpenPresence != null) {
      return SizedBox(
        width: double.infinity,
        height: 46,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _navyDark,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () {
            Navigator.of(context).pop();
            widget.onOpenPresence?.call();
          },
          icon: const Icon(Icons.camera_alt_outlined, size: 19),
          label: Text(
            'Presensi Sekarang',
            style: AppTypography.button(color: Colors.white),
          ),
        ),
      );
    }

    final bool showSecondaryLeave = d.isToday &&
        d.attendanceStatus.trim().isEmpty &&
        widget.onRequestLeave != null;

    if (showSecondaryLeave) {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _brightBlue,
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onRequestLeave?.call();
                },
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Ajukan Izin / Sakit',
                    style: AppTypography.button(
                      fontSize: 13.5,
                      color: _brightBlue,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 44,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _navyDark,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Tutup',
                  style: AppTypography.button(
                    fontSize: 13.5,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 44,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFF1F5F9),
          foregroundColor: _navyDark,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: () => Navigator.of(context).pop(),
        child: Text(
          'Tutup',
          style: AppTypography.button(
            fontSize: 14,
            color: _navyDark,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final StudentScheduleSessionDetail d = widget.detail;
    final String statusLabel = d.resolvedStatusLabel;
    final ({Color bg, Color border, Color text, bool showLiveDot}) pill =
        _statusPillStyle(statusLabel);

    final List<String> roomMetaParts = <String>[
      if (d.classNameDisplay.trim().isNotEmpty && d.classNameDisplay != '-')
        d.classNameDisplay.trim(),
      if (d.categoryLabel.trim().isNotEmpty) d.categoryLabel.trim(),
      if (d.cleanRoomName.trim().isNotEmpty && d.cleanRoomName != '-')
        d.cleanRoomName.trim(),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),

          // Konten scrollable
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. HEADER MATA PELAJARAN
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: d.isSessionActive && d.isToday
                              ? const Color(0xFFF0FDFA)
                              : const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          d.subjectIcon,
                          size: 23,
                          color: d.isSessionActive && d.isToday
                              ? _tealDark
                              : d.subjectIconColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    d.subjectName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.primaryInfo(
                                      fontSize: 16.5,
                                      color: _navyDark,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: pill.bg,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: pill.border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (pill.showLiveDot) ...[
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: const BoxDecoration(
                                            color: _tealDot,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Text(
                                        statusLabel,
                                        style: AppTypography.subtitle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: pill.text,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (roomMetaParts.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                roomMetaParts.join(' • '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.supporting(
                                  fontSize: 12.5,
                                  color: AppTypography.inkSecondary,
                                  height: 1.35,
                                ),
                              ),
                            ],
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                const Icon(
                                  Icons.person_outline_rounded,
                                  size: 14.5,
                                  color: AppTypography.inkMuted,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    d.teacherLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.supporting(
                                      fontSize: 12.5,
                                      fontWeight: d.isTeacherLinked
                                          ? FontWeight.w500
                                          : FontWeight.w400,
                                      color: d.isTeacherLinked
                                          ? AppTypography.inkSecondary
                                          : AppTypography.inkMuted,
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
                  const SizedBox(height: 16),

                  // 2. BLOK WAKTU & SESI PRESENSI
                  _buildSessionTimeContextCard(),

                  // 3. BLOK STATUS KEHADIRAN ANDA (bila sudah ada catatan hari ini)
                  if (d.isToday && d.attendanceStatus.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _buildAttendanceStatusBlock(),
                  ],
                ],
              ),
            ),
          ),

          // 4. TOMBOL AKSI FOOTER
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFF1F5F9))),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: _buildFooterActions(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
