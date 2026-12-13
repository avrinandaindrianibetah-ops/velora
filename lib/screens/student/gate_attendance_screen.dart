import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/gate_attendance_service.dart';
import '../../services/student_id_card_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Presensi 2-Lapis Gerbang Sekolah (Check-In Pagi & Check-Out Pulang).
///
/// - Mode Siswa (`piketMode: false`): Siswa mencatat Check-In & Check-Out berbasis GPS
///   (otomatis mengecek radius sekolah & mengirim notifikasi real-time ke Orang Tua).
/// - Mode Piket (`piketMode: true`): Guru Piket / Admin memindai QR Kartu Pelajar Digital
///   siswa (Kamera Scanner atau input QR manual) dan memantau daftar kedatangan hari ini.
class GateAttendanceScreen extends StatefulWidget {
  final bool piketMode;
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;

  const GateAttendanceScreen({
    super.key,
    this.piketMode = false,
    this.studentUid = '',
    this.studentName = '',
    this.studentNisn = '',
    this.studentClass = '',
  });

  @override
  State<GateAttendanceScreen> createState() => _GateAttendanceScreenState();
}

class _GateAttendanceScreenState extends State<GateAttendanceScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _manualQrCtrl = TextEditingController();
  bool _isSubmitting = false;
  bool _isCheckingGps = false;
  bool _piketActionCheckOut = false;
  bool _showCameraScanner = false;
  double? _lastDistanceMeters;
  double _schoolRadiusMeters = 100.0;
  bool _isInsideSchoolRadius = false;
  String? _gpsStatusText;
  String? _lastScanFeedback;
  bool _lastScanIsError = false;
  bool _isMockLocationBlocked = false;
  String? _lastDetectedQrRaw;
  DateTime? _lastDetectedQrAt;
  String _resolvedActorName = 'Guru Piket';

  @override
  void initState() {
    super.initState();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _resolvedActorName = name);
    });
    if (!widget.piketMode) {
      _refreshGpsLocation();
    }
  }

  @override
  void dispose() {
    _manualQrCtrl.dispose();
    super.dispose();
  }

  String get _actorName => _resolvedActorName;

  Future<void> _refreshGpsLocation() async {
    setState(() {
      _isCheckingGps = true;
      _gpsStatusText = 'Memeriksa koordinat GPS sekolah...';
    });
    try {
      final SecuritySettings settings =
          await SecuritySettingsService.fetchSettings();
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _gpsStatusText =
              'Izin lokasi belum aktif. Aktifkan GPS untuk validasi jarak gerbang.';
          _isCheckingGps = false;
        });
        return;
      }

      final Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (pos.isMocked) {
        if (!mounted) return;
        setState(() {
          _lastDistanceMeters = null;
          _isInsideSchoolRadius = false;
          _isMockLocationBlocked = true;
          _gpsStatusText =
              'Lokasi palsu (Fake GPS) terdeteksi. Nonaktifkan aplikasi lokasi palsu untuk melakukan presensi gerbang.';
          _isCheckingGps = false;
        });
        return;
      }
      final double dist = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        settings.schoolLat,
        settings.schoolLng,
      );
      if (!mounted) return;
      final bool inside = dist <= settings.schoolRadiusMeters;
      setState(() {
        _lastDistanceMeters = dist;
        _schoolRadiusMeters = settings.schoolRadiusMeters;
        _isInsideSchoolRadius = inside;
        _isMockLocationBlocked = false;
        _gpsStatusText = inside
            ? 'Dalam radius sekolah (${dist.toStringAsFixed(0)} m dari titik gerbang).'
            : 'Di luar radius sekolah (${dist.toStringAsFixed(0)} m; batas ${settings.schoolRadiusMeters.toStringAsFixed(0)} m).';
        _isCheckingGps = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _lastDistanceMeters = null;
        _isInsideSchoolRadius = false;
        _isMockLocationBlocked = false;
        _gpsStatusText =
            'Lokasi GPS belum terbaca. Aktifkan izin lokasi atau pindai QR di meja Guru Piket.';
        _isCheckingGps = false;
      });
    }
  }

  Future<void> _handleStudentGateSubmit({required bool isCheckOut}) async {
    final String uid = widget.studentUid.trim().isNotEmpty
        ? widget.studentUid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    if (uid.isEmpty) return;

    // Selalu segarkan koordinat GPS terbaru agar jarak lama tidak dipakai ulang
    await _refreshGpsLocation();
    if (_isMockLocationBlocked) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Fake GPS / lokasi palsu terdeteksi. Presensi gerbang ditolak.',
          ),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }
    if (!_isInsideSchoolRadius || _lastDistanceMeters == null) {
      if (!mounted) return;
      final String msg = _lastDistanceMeters == null
          ? 'Lokasi GPS belum terverifikasi. Aktifkan lokasi perangkat atau lakukan pemindaian di meja Guru Piket.'
          : 'Anda berada ${_lastDistanceMeters!.toStringAsFixed(0)} m dari sekolah (batas ${_schoolRadiusMeters.toStringAsFixed(0)} m). Presensi gerbang hanya dapat dilakukan di area sekolah.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final GateAttendanceRecord rec = isCheckOut
          ? await GateAttendanceService.submitGateCheckOut(
              studentUid: uid,
              studentName: widget.studentName.isEmpty
                  ? _actorName
                  : widget.studentName,
              studentNisn: widget.studentNisn,
              studentClass: widget.studentClass,
              distanceMeters: _lastDistanceMeters,
              method: kIsWeb ? 'GPS Web Mandiri' : 'GPS Mandiri',
            )
          : await GateAttendanceService.submitGateCheckIn(
              studentUid: uid,
              studentName: widget.studentName.isEmpty
                  ? _actorName
                  : widget.studentName,
              studentNisn: widget.studentNisn,
              studentClass: widget.studentClass,
              distanceMeters: _lastDistanceMeters,
              method: kIsWeb ? 'GPS Web Mandiri' : 'GPS Mandiri',
            );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isCheckOut
                ? 'Check-Out Pulang tercatat pukul ${rec.checkOutWita} WITA. Notifikasi terkirim ke Orang Tua.'
                : 'Check-In Gerbang tercatat pukul ${rec.checkInWita} WITA (${rec.checkInStatus}). Notifikasi terkirim ke Orang Tua.',
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mencatat presensi gerbang: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _processScannedQr(String rawQr) async {
    if (_isSubmitting) return;
    final StudentIdQrVerificationResult ver =
        StudentIdCardService.verifyIdQrPayload(rawQr);
    if (!ver.isValid || ver.data == null) {
      setState(() {
        _lastScanIsError = true;
        _lastScanFeedback = ver.errorMessage ?? 'QR tidak valid.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ver.errorMessage ?? 'QR Kartu Pelajar tidak valid.'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    final StudentIdCardPayload student = ver.data!;
    setState(() => _isSubmitting = true);
    try {
      final GateAttendanceRecord rec = _piketActionCheckOut
          ? await GateAttendanceService.submitGateCheckOut(
              studentUid: student.uid,
              studentName: student.nama,
              studentNisn: student.nisn,
              studentClass: student.kelas,
              method: 'Scan QR Piket',
              verifiedBy: _actorName,
            )
          : await GateAttendanceService.submitGateCheckIn(
              studentUid: student.uid,
              studentName: student.nama,
              studentNisn: student.nisn,
              studentClass: student.kelas,
              method: 'Scan QR Piket',
              verifiedBy: _actorName,
            );
      if (!mounted) return;
      _manualQrCtrl.clear();
      setState(() {
        _showCameraScanner = false;
        _lastScanIsError = false;
        _lastScanFeedback = _piketActionCheckOut
            ? 'Berhasil Check-Out Pulang: ${student.nama} (${student.kelas}) pukul ${rec.checkOutWita} WITA.'
            : 'Berhasil Check-In Pagi: ${student.nama} (${student.kelas}) pukul ${rec.checkInWita} WITA (${rec.checkInStatus}).';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_lastScanFeedback!),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan presensi QR Piket: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _buildStudentView(BuildContext context) {
    final String uid = widget.studentUid.trim().isNotEmpty
        ? widget.studentUid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    final DateTime witaNow = AcademicCalendarService.nowWita();
    final String timeNow =
        GateAttendanceService.formatWitaTime(witaNow, alreadyWita: true);
    final GateLatenessResult previewLate =
        GateAttendanceService.evaluateGateLateness(witaNow);

    return StreamBuilder<GateAttendanceRecord?>(
      stream: GateAttendanceService.streamTodayGateRecord(uid),
      builder: (
        BuildContext context,
        AsyncSnapshot<GateAttendanceRecord?> snap,
      ) {
        final GateAttendanceRecord? rec = snap.data;
        final bool checkedIn = rec?.hasCheckedIn == true;
        final bool checkedOut = rec?.hasCheckedOut == true;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: ResponsiveLayout.horizontalPadding(context),
            vertical: 20,
          ),
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Velora3DIconBadge(
                            icon: Icons.sensor_door_rounded,
                            tone: Velora3DIconTone.primary,
                            size: Velora3DIconSize.large,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Presensi Gerbang Hari Ini',
                                  style: AppTypography.cardTitle(
                                    fontSize: 16.5,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                Text(
                                  '${AcademicCalendarService.todayWitaDateKey()} • Pukul $timeNow WITA (Batas Masuk 07:15)',
                                  style: AppTypography.supporting(
                                    fontSize: 12.5,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _isCheckingGps
                                  ? Icons.gps_not_fixed_rounded
                                  : Icons.location_on_rounded,
                              color: _navy,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _gpsStatusText ?? 'Siap memeriksa lokasi GPS.',
                                style: AppTypography.body(
                                  fontSize: 13,
                                  color: AppTypography.inkBody,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Perbarui GPS',
                              onPressed:
                                  _isCheckingGps ? null : _refreshGpsLocation,
                              icon: const Icon(Icons.refresh_rounded, size: 19),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      VeloraFormFieldRow(
                        left: _gateStatusTile(
                          title: 'Check-In Pagi (Masuk)',
                          timeText: checkedIn
                              ? '${rec!.checkInWita} WITA'
                              : 'Belum tercatat',
                          statusLabel: checkedIn
                              ? (rec!.lateMinutes > 0
                                  ? 'Terlambat +${rec.lateMinutes} mnt'
                                  : 'Tepat Waktu')
                              : (previewLate.isLate
                                  ? 'Melewati batas 07:15'
                                  : 'Dalam batas 07:15'),
                          done: checkedIn,
                          isLate: checkedIn
                              ? rec!.lateMinutes > 0
                              : previewLate.isLate,
                        ),
                        right: _gateStatusTile(
                          title: 'Check-Out Sore (Pulang)',
                          timeText: checkedOut
                              ? '${rec!.checkOutWita} WITA'
                              : 'Belum tercatat',
                          statusLabel: checkedOut
                              ? 'Sudah tercatat pulang'
                              : 'Aktif setelah Check-In',
                          done: checkedOut,
                          isLate: false,
                        ),
                      ),
                      const SizedBox(height: 20),
                      VeloraFormFieldRow(
                        left: FilledButton.icon(
                          onPressed: (checkedIn || _isSubmitting)
                              ? null
                              : () =>
                                  _handleStudentGateSubmit(isCheckOut: false),
                          style: FilledButton.styleFrom(
                            backgroundColor: _navy,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.login_rounded, size: 19),
                          label: Text(
                            checkedIn
                                ? 'Sudah Check-In (${rec!.checkInWita})'
                                : 'Check-In Gerbang Sekolah',
                          ),
                        ),
                        right: FilledButton.icon(
                          onPressed: (!checkedIn || checkedOut || _isSubmitting)
                              ? null
                              : () =>
                                  _handleStudentGateSubmit(isCheckOut: true),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.logout_rounded, size: 19),
                          label: Text(
                            checkedOut
                                ? 'Sudah Check-Out (${rec!.checkOutWita})'
                                : 'Check-Out Pulang Sekolah',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Setiap Check-In & Check-Out Gerbang secara otomatis mengirimkan notifikasi kehadiran ke akun Orang Tua / Wali.',
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _gateStatusTile({
    required String title,
    required String timeText,
    required String statusLabel,
    required bool done,
    required bool isLate,
  }) {
    final Color accent = done
        ? (isLate ? const Color(0xFFD97706) : const Color(0xFF059669))
        : const Color(0xFF64748B);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: done ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: done
              ? accent.withValues(alpha: 0.35)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.supporting(
              fontSize: 12,
              color: AppTypography.inkMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            timeText,
            style: AppTypography.heroMetric(
              fontSize: 17,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 4),
          DesktopStatusDot(label: statusLabel, color: accent),
        ],
      ),
    );
  }

  Widget _buildPiketView(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    return StreamBuilder<List<GateAttendanceRecord>>(
      stream: GateAttendanceService.streamTodayAllGateRecords(),
      builder: (
        BuildContext context,
        AsyncSnapshot<List<GateAttendanceRecord>> snap,
      ) {
        final List<GateAttendanceRecord> records =
            snap.data ?? const <GateAttendanceRecord>[];
        final int lateCount = records.where((r) => r.lateMinutes > 0).length;
        final int outCount = records.where((r) => r.hasCheckedOut).length;

        final Widget scannerCard = Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Velora3DIconBadge(
                    icon: Icons.qr_code_scanner_rounded,
                    tone: Velora3DIconTone.primary,
                    size: Velora3DIconSize.medium,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Meja Piket Gerbang (QR Kartu Pelajar)',
                          style: AppTypography.cardTitle(
                            fontSize: 15.5,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        Text(
                          'Pindai QR Kartu Pelajar Digital siswa untuk mencatat tiba/pulang',
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: const <ButtonSegment<bool>>[
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Check-In Pagi'),
                    icon: Icon(Icons.login_rounded, size: 17),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('Check-Out Pulang'),
                    icon: Icon(Icons.logout_rounded, size: 17),
                  ),
                ],
                selected: <bool>{_piketActionCheckOut},
                onSelectionChanged: (Set<bool> next) {
                  setState(() => _piketActionCheckOut = next.first);
                },
              ),
              const SizedBox(height: 14),
              if (_showCameraScanner) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 240,
                    child: MobileScanner(
                      errorBuilder: (context, error) => Container(
                        color: const Color(0xFFF1F5F9),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Kamera pemindai belum tersedia. Gunakan kolom tempel token QR / scanner USB di bawah.',
                          textAlign: TextAlign.center,
                          style: AppTypography.supporting(fontSize: 12.5),
                        ),
                      ),
                      onDetect: (BarcodeCapture capture) {
                        final DateTime now = DateTime.now();
                        for (final Barcode code in capture.barcodes) {
                          final String? raw = code.rawValue?.trim();
                          if (raw != null && raw.startsWith('VLRID1|')) {
                            if (_lastDetectedQrRaw == raw &&
                                _lastDetectedQrAt != null &&
                                now.difference(_lastDetectedQrAt!) <
                                    const Duration(milliseconds: 2500)) {
                              break;
                            }
                            _lastDetectedQrRaw = raw;
                            _lastDetectedQrAt = now;
                            _processScannedQr(raw);
                            break;
                          }
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _showCameraScanner = false),
                  icon: const Icon(Icons.close_rounded, size: 17),
                  label: const Text('Tutup Kamera Pemindai'),
                ),
              ] else
                FilledButton.icon(
                  onPressed: () => setState(() => _showCameraScanner = true),
                  style: FilledButton.styleFrom(
                    backgroundColor: _navy,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                  label: const Text('Buka Kamera Pemindai QR'),
                ),
              const SizedBox(height: 14),
              TextField(
                controller: _manualQrCtrl,
                decoration: InputDecoration(
                  labelText: 'Atau Tempel Token QR / Scanner USB',
                  hintText: 'VLRID1|...',
                  suffixIcon: IconButton(
                    tooltip: 'Proses Token',
                    onPressed: _isSubmitting
                        ? null
                        : () => _processScannedQr(_manualQrCtrl.text),
                    icon: const Icon(Icons.send_rounded, color: _navy),
                  ),
                ),
                onSubmitted: _processScannedQr,
              ),
              if (_lastScanFeedback != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _lastScanIsError
                        ? const Color(0xFFFEF2F2)
                        : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (_lastScanIsError
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF10B981))
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _lastScanIsError
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 17,
                        color: _lastScanIsError
                            ? const Color(0xFFDC2626)
                            : const Color(0xFF059669),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _lastScanFeedback!,
                          style: AppTypography.body(
                            fontSize: 12.5,
                            color: _lastScanIsError
                                ? const Color(0xFF991B1B)
                                : const Color(0xFF065F46),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );

        final Widget logTable = DesktopDataTableCard(
          emptyTitle: 'Belum ada catatan gerbang hari ini',
          emptySubtitle:
              'Siswa yang Check-In mandiri maupun lewat QR Piket akan tampil real-time di sini.',
          emptyIcon: Icons.sensor_door_outlined,
          columns: const [
            DesktopTableColumn(label: 'Siswa & Kelas', flex: 3),
            DesktopTableColumn(label: 'Masuk (WITA)', flex: 2),
            DesktopTableColumn(label: 'Pulang (WITA)', flex: 2),
            DesktopTableColumn(label: 'Status', flex: 2),
          ],
          rows: records.map((r) {
            return DesktopTableRowData(
              cells: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      r.studentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardTitle(
                        fontSize: 13.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    Text(
                      '${r.studentClass} • ${r.method}',
                      style: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
                Text(
                  r.hasCheckedIn ? '${r.checkInWita} WITA' : '-',
                  style: AppTypography.heroMetric(fontSize: 13, color: _navy),
                ),
                Text(
                  r.hasCheckedOut ? '${r.checkOutWita} WITA' : 'Di Sekolah',
                  style: AppTypography.heroMetric(
                    fontSize: 13,
                    color: r.hasCheckedOut
                        ? const Color(0xFF059669)
                        : AppTypography.inkMuted,
                  ),
                ),
                DesktopStatusDot.attendance(
                  r.lateMinutes > 0
                      ? 'Terlambat (+${r.lateMinutes}m)'
                      : r.checkInStatus,
                ),
              ],
            );
          }).toList(),
        );

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: ResponsiveLayout.horizontalPadding(context),
            vertical: 20,
          ),
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    SizedBox(
                      width: isDesktop ? 260 : double.infinity,
                      child: DesktopKpiCard(
                        label: 'Siswa Tiba Hari Ini',
                        value: '${records.length}',
                        icon: Icons.login_rounded,
                        iconTone: Velora3DIconTone.success,
                      ),
                    ),
                    SizedBox(
                      width: isDesktop ? 260 : double.infinity,
                      child: DesktopKpiCard(
                        label: 'Terlambat (> 07:15)',
                        value: '$lateCount',
                        icon: Icons.schedule_rounded,
                        iconTone: lateCount > 0
                            ? Velora3DIconTone.warning
                            : Velora3DIconTone.neutral,
                      ),
                    ),
                    SizedBox(
                      width: isDesktop ? 260 : double.infinity,
                      child: DesktopKpiCard(
                        label: 'Sudah Check-Out Pulang',
                        value: '$outCount',
                        icon: Icons.logout_rounded,
                        iconTone: Velora3DIconTone.info,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 400, child: scannerCard),
                      const SizedBox(width: 22),
                      Expanded(child: logTable),
                    ],
                  )
                else ...[
                  scannerCard,
                  const SizedBox(height: 16),
                  logTable,
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: widget.piketMode
            ? 'Presensi Gerbang & Piket Sekolah'
            : 'Check-In / Check-Out Gerbang Sekolah',
        subtitle: widget.piketMode
            ? 'Pemindaian QR Kartu Pelajar & log kedatangan harian'
            : 'Presensi Lapis-1 kedatangan & kepulangan SMA Negeri 2 Tondano',
      ),
      body: widget.piketMode
          ? _buildPiketView(context)
          : _buildStudentView(context),
    );
  }
}
