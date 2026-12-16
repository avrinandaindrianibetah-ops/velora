import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme/app_typography.dart';
import '../../services/emergency_qr_service.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Layar pemindai QR Code Darurat untuk Siswa.
/// Memverifikasi token dinamis 30 detik (HMAC-SHA256) secara lokal di perangkat
/// dan mencatat kehadiran ke Firestore (online) atau antrean SQLite (offline).
class StudentQrPresenceScreen extends StatefulWidget {
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;

  const StudentQrPresenceScreen({
    super.key,
    required this.studentUid,
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
  });

  @override
  State<StudentQrPresenceScreen> createState() =>
      _StudentQrPresenceScreenState();
}

class _StudentQrPresenceScreenState extends State<StudentQrPresenceScreen> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    detectionTimeoutMs: 180,
    facing: CameraFacing.back,
    cameraResolution: const Size(1280, 720),
    autoZoom: !kIsWeb,
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
  );

  bool _isProcessing = false;
  bool _torchOn = false;
  bool _isManualModalOpen = false;
  String? _errorNotice;
  DateTime? _lastRejectedAt;
  String _lastRejectedRaw = '';

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    if (kIsWeb) return;
    try {
      await _scannerController.toggleTorch();
      if (mounted) {
        setState(() => _torchOn = !_torchOn);
      }
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    if (_isProcessing) return;
    try {
      await _scannerController.switchCamera();
      if (mounted && _torchOn) {
        setState(() => _torchOn = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorNotice =
            'Perangkat ini hanya memiliki satu kamera aktif atau browser tidak mengizinkan pergantian kamera.';
      });
    }
  }

  Future<void> _restartScanner() async {
    try {
      await _scannerController.stop();
    } catch (_) {}
    try {
      await _scannerController.start();
      if (mounted) {
        setState(() => _errorNotice = null);
      }
    } catch (_) {}
  }

  String _describeScannerError(MobileScannerException error) {
    switch (error.errorCode) {
      case MobileScannerErrorCode.permissionDenied:
        return kIsWeb
            ? 'Izin kamera Chrome ditolak. Klik ikon gembok/kamera di bilah alamat browser untuk mengizinkan kamera, lalu ketuk Coba Lagi.'
            : 'Izin kamera belum diaktifkan. Berikan izin kamera pada pengaturan perangkat, lalu ketuk Coba Lagi.';
      case MobileScannerErrorCode.unsupported:
        return 'Browser atau perangkat ini tidak mendukung akses kamera pemindai QR. Gunakan tombol Input Kode Manual di bawah.';
      default:
        return kIsWeb
            ? 'Kamera sedang digunakan tab/aplikasi lain atau gagal dibuka di browser. Tutup kamera lain lalu ketuk Coba Lagi, atau gunakan Input Kode Manual.'
            : 'Kamera pemindai belum dapat dibuka. Pastikan tidak sedang dipakai aplikasi lain, atau gunakan Input Kode Manual.';
    }
  }

  Future<void> _handleBarcodeCapture(BarcodeCapture capture) async {
    if (_isProcessing || _isManualModalOpen) return;

    String rawValue = '';
    for (final Barcode barcode in capture.barcodes) {
      final String candidate =
          (barcode.rawValue ?? barcode.displayValue ?? '').trim();
      if (candidate.isNotEmpty) {
        rawValue = candidate;
        break;
      }
    }
    if (rawValue.isEmpty) return;

    // Hindari spam pesan error berulang untuk QR invalid yang sama dalam 2.5 detik
    final DateTime now = DateTime.now();
    if (_lastRejectedRaw == rawValue &&
        _lastRejectedAt != null &&
        now.difference(_lastRejectedAt!).inMilliseconds < 2500) {
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _isProcessing = true;
      _errorNotice = null;
    });

    final EmergencyQrVerificationResult verification =
        EmergencyQrService.verifyToken(
      rawValue,
      studentClass: widget.studentClass,
    );

    if (!verification.isValid || verification.data == null) {
      _lastRejectedRaw = rawValue;
      _lastRejectedAt = DateTime.now();
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _errorNotice =
            verification.errorMessage ?? 'QR Code tidak dapat diverifikasi.';
      });
      return;
    }

    await _recordVerifiedAttendance(verification.data!);
  }

  Future<void> _recordVerifiedAttendance(EmergencyQrPayloadData qrData) async {
    final EmergencyQrSubmitResult submitResult =
        await EmergencyQrService.recordQrAttendance(
      qrData: qrData,
      studentUid: widget.studentUid,
      studentName: widget.studentName,
      studentNisn: widget.studentNisn,
      studentClass: widget.studentClass,
    );

    if (!mounted) return;
    if (!submitResult.success) {
      setState(() {
        _isProcessing = false;
        _errorNotice = submitResult.message;
      });
      return;
    }

    await _showResultDialog(qrData: qrData, result: submitResult);

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _openManualCodeModal() async {
    if (_isProcessing || _isManualModalOpen) return;
    final TextEditingController inputCtrl = TextEditingController();
    String? inlineError;
    bool isSubmitting = false;

    setState(() => _isManualModalOpen = true);
    try {
      final EmergencyQrPayloadData? verifiedData =
          await showVeloraAdaptiveModal<EmergencyQrPayloadData>(
        context: context,
        maxWidth: 460,
        builder: (BuildContext modalCtx) {
          return StatefulBuilder(
            builder: (BuildContext ctx, StateSetter setModalState) {
              Future<void> submitCode() async {
                final String raw = inputCtrl.text.trim();
                if (raw.isEmpty) {
                  setModalState(() {
                    inlineError =
                        'Masukkan Kode Presensi 6 digit atau tempel token QR Guru.';
                  });
                  return;
                }
                setModalState(() {
                  isSubmitting = true;
                  inlineError = null;
                });

                final EmergencyQrVerificationResult verification;
                if (raw.startsWith('${EmergencyQrService.protocolVersion}|')) {
                  verification = EmergencyQrService.verifyToken(
                    raw,
                    studentClass: widget.studentClass,
                  );
                } else {
                  verification = await EmergencyQrService.verifyBackupPinOnline(
                    raw,
                    studentClass: widget.studentClass,
                  );
                }

                if (!ctx.mounted) return;
                if (!verification.isValid || verification.data == null) {
                  setModalState(() {
                    isSubmitting = false;
                    inlineError = verification.errorMessage ??
                        'Kode tidak valid. Periksa kembali kode di layar Guru.';
                  });
                  return;
                }
                Navigator.of(modalCtx).pop(verification.data!);
              }

              return Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  18,
                  20,
                  20 + MediaQuery.viewInsetsOf(ctx).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(
                            Icons.pin_rounded,
                            color: _brightBlue,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Input Kode Presensi Manual',
                                style: AppTypography.cardTitle(
                                  fontSize: 15.5,
                                  color: _navyDark,
                                ),
                              ),
                              Text(
                                'Alternatif jika kamera sulit memindai QR',
                                style: AppTypography.supporting(
                                  fontSize: 12,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tutup',
                          onPressed: isSubmitting
                              ? null
                              : () => Navigator.of(modalCtx).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: inputCtrl,
                      enabled: !isSubmitting,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => submitCode(),
                      decoration: InputDecoration(
                        labelText: 'Kode 6 Digit atau Token QR (VLRQ1|...)',
                        hintText: 'Contoh: 482917',
                        prefixIcon: const Icon(Icons.dialpad_rounded),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: _brightBlue, width: 1.5),
                        ),
                      ),
                    ),
                    if (inlineError != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.error_outline_rounded,
                              size: 16,
                              color: _dangerRed,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              inlineError!,
                              style: AppTypography.supporting(
                                fontSize: 12.5,
                                color: _dangerRed,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: isSubmitting ? null : submitCode,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _navyDark,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded,
                                size: 19),
                        label: Text(
                          isSubmitting
                              ? 'Memverifikasi...'
                              : 'Verifikasi & Catat Hadir',
                          style: AppTypography.button(color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );

      if (verifiedData != null && mounted) {
        setState(() {
          _isProcessing = true;
          _errorNotice = null;
        });
        await _recordVerifiedAttendance(verifiedData);
      }
    } finally {
      inputCtrl.dispose();
      if (mounted) {
        setState(() => _isManualModalOpen = false);
      }
    }
  }

  Future<void> _showResultDialog({
    required EmergencyQrPayloadData qrData,
    required EmergencyQrSubmitResult result,
  }) async {
    final bool isOnline = result.syncedOnline;
    final Color accentColor =
        isOnline ? _greenSuccess : const Color(0xFFD97706);
    final IconData statusIcon = isOnline
        ? Icons.check_circle_rounded
        : Icons.cloud_upload_rounded;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(statusIcon, color: accentColor, size: 32),
            ),
            const SizedBox(height: 14),
            Text(
              result.alreadyRecorded
                  ? 'Kehadiran Sudah Tercatat'
                  : (isOnline
                      ? 'Presensi QR Berhasil'
                      : 'Tersimpan di Antrean Offline'),
              textAlign: TextAlign.center,
              style: AppTypography.sectionTitle(
                fontSize: 17,
                color: _navyDark,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              result.message,
              textAlign: TextAlign.center,
              style: AppTypography.body(
                fontSize: 13,
                color: AppTypography.inkSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  _dialogRow('Mata Pelajaran', qrData.mataPelajaran),
                  const SizedBox(height: 5),
                  _dialogRow('Kelas', qrData.kelas),
                  const SizedBox(height: 5),
                  _dialogRow('Waktu (WITA)', result.recordedTimeWita),
                  const SizedBox(height: 5),
                  _dialogRow(
                    'Status Sync',
                    isOnline ? 'Tersinkron Online' : 'Menunggu Internet',
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _navyDark,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(
                'Selesai',
                style: AppTypography.button(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dialogRow(String label, String value) {
    return Row(
      children: [
        Text(
          label,
          style: AppTypography.supporting(color: AppTypography.inkMuted),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.primaryInfo(fontSize: 12.5, color: _navyDark),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Kamera scanner penuh
            MobileScanner(
              controller: _scannerController,
              fit: BoxFit.cover,
              tapToFocus: !kIsWeb,
              onDetect: _handleBarcodeCapture,
              onDetectError: (Object error, StackTrace stackTrace) {
                // Abaikan galat pemindaian per-frame agar stream tetap berjalan
              },
              placeholderBuilder: (BuildContext context) {
                return Container(
                  color: const Color(0xFF0F172A),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 34,
                        height: 34,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Menyiapkan kamera pemindai QR...',
                        textAlign: TextAlign.center,
                        style: AppTypography.cardTitle(
                          fontSize: 14.5,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Izinkan akses kamera bila diminta oleh perangkat.',
                        textAlign: TextAlign.center,
                        style: AppTypography.supporting(
                          fontSize: 12.5,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                );
              },
              errorBuilder:
                  (BuildContext context, MobileScannerException error) {
                return Container(
                  color: const Color(0xFF0F172A),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.fromLTRB(28, 72, 28, 210),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        color: Colors.white70,
                        size: 46,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Kamera pemindai QR belum dapat diakses',
                        textAlign: TextAlign.center,
                        style: AppTypography.cardTitle(color: Colors.white),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _describeScannerError(error),
                        textAlign: TextAlign.center,
                        style: AppTypography.body(
                          fontSize: 13,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _restartScanner,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white54),
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Coba Lagi'),
                          ),
                          FilledButton.icon(
                            onPressed: _openManualCodeModal,
                            style: FilledButton.styleFrom(
                              backgroundColor: _brightBlue,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.pin_rounded, size: 18),
                            label: const Text('Input Kode Manual'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),

            // Header top scrim
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Color(0xB8000000),
                      Color(0x00000000),
                    ],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 22),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Kembali',
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                          ),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Scan QR Darurat',
                                style: AppTypography.pageTitle(
                                  fontSize: 18,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                widget.studentClass.isNotEmpty
                                    ? widget.studentClass
                                    : 'SMA Negeri 2 Tondano',
                                style: AppTypography.supporting(
                                  color: Colors.white.withValues(alpha: 0.82),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Ganti Kamera',
                          icon: const Icon(
                            Icons.cameraswitch_rounded,
                            color: Colors.white,
                          ),
                          onPressed: _switchCamera,
                        ),
                        if (!kIsWeb)
                          IconButton(
                            tooltip:
                                _torchOn ? 'Matikan Senter' : 'Nyalakan Senter',
                            icon: Icon(
                              _torchOn
                                  ? Icons.flash_on_rounded
                                  : Icons.flash_off_rounded,
                              color: Colors.white,
                            ),
                            onPressed: _toggleTorch,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Area bidik minimal di tengah viewfinder
            Center(
              child: IgnorePointer(
                child: Container(
                  width: 244,
                  height: 244,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _isProcessing
                          ? _greenSuccess
                          : Colors.white.withValues(alpha: 0.88),
                      width: 2.5,
                    ),
                  ),
                ),
              ),
            ),

            // Panel dock bawah bersih
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 20,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF2FF),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: _isProcessing
                                  ? const Padding(
                                      padding: EdgeInsets.all(10),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: _brightBlue,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.qr_code_scanner_rounded,
                                      color: _brightBlue,
                                      size: 22,
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isProcessing
                                        ? 'Memverifikasi QR Presensi...'
                                        : 'Arahkan Kamera ke QR Guru',
                                    style: AppTypography.cardTitle(
                                      fontSize: 14.5,
                                      color: _navyDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${widget.studentName} • ${widget.studentClass}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.supporting(
                                      color: AppTypography.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (_errorNotice != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFFECACA),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: _dangerRed,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorNotice!,
                                    style: AppTypography.supporting(
                                      color: _dangerRed,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: 10),
                          Text(
                            'Arahkan kotak bidik ke QR di layar Guru (jarak 15–30 cm). Bekerja online maupun offline.',
                            style: AppTypography.supporting(
                              color: AppTypography.inkMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed:
                                _isProcessing ? null : _openManualCodeModal,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _navyDark,
                              backgroundColor: const Color(0xFFF8FAFC),
                              side: const BorderSide(
                                color: Color(0xFFCBD5E1),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.pin_rounded, size: 18),
                            label: Text(
                              'Kamera sulit memindai? Input Kode Manual',
                              style: AppTypography.button(
                                fontSize: 12.5,
                                color: _navyDark,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
