import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme/app_typography.dart';
import '../../services/emergency_qr_service.dart';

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
    facing: CameraFacing.back,
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
  );

  bool _isProcessing = false;
  bool _torchOn = false;
  String? _errorNotice;
  DateTime? _lastRejectedAt;
  String _lastRejectedRaw = '';

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    try {
      await _scannerController.toggleTorch();
      if (mounted) {
        setState(() => _torchOn = !_torchOn);
      }
    } catch (_) {}
  }

  Future<void> _handleBarcodeCapture(BarcodeCapture capture) async {
    if (_isProcessing) return;

    String rawValue = '';
    for (final Barcode barcode in capture.barcodes) {
      final String candidate = (barcode.rawValue ?? '').trim();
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

    final EmergencyQrPayloadData qrData = verification.data!;
    final EmergencyQrSubmitResult submitResult =
        await EmergencyQrService.recordQrAttendance(
      qrData: qrData,
      studentUid: widget.studentUid,
      studentName: widget.studentName,
      studentNisn: widget.studentNisn,
      studentClass: widget.studentClass,
    );

    if (!mounted) return;
    await _showResultDialog(qrData: qrData, result: submitResult);

    if (!mounted) return;
    Navigator.of(context).pop(true);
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
              tapToFocus: true,
              onDetect: _handleBarcodeCapture,
              errorBuilder:
                  (BuildContext context, MobileScannerException error) {
                return Container(
                  color: const Color(0xFF0F172A),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        color: Colors.white70,
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Kamera pemindai QR belum dapat diakses',
                        textAlign: TextAlign.center,
                        style: AppTypography.cardTitle(color: Colors.white),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Pastikan izin kamera telah diaktifkan pada perangkat Anda.',
                        textAlign: TextAlign.center,
                        style: AppTypography.body(
                          fontSize: 13,
                          color: Colors.white70,
                        ),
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
                          tooltip: _torchOn ? 'Matikan Senter' : 'Nyalakan Senter',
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
                            'Bekerja secara online maupun offline. Jika internet terputus, presensi otomatis disimpan ke antrean perangkat.',
                            style: AppTypography.supporting(
                              color: AppTypography.inkMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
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
