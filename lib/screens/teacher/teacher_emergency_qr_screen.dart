import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../services/emergency_qr_service.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Layar QR Code Dinamis (Mode Presensi Darurat Online & Offline) untuk Guru.
/// Token QR berganti otomatis setiap 30 detik dengan tanda tangan HMAC-SHA256
/// sehingga aman terhadap penyalahgunaan tangkapan layar dan tetap dapat
/// dipindai siswa meskipun koneksi internet atau GPS sedang terganggu.
class TeacherEmergencyQrScreen extends StatefulWidget {
  final String sessionId;
  final String kelas;
  final String mataPelajaran;
  final String guruUid;
  final String guruNama;
  final bool isSessionOnline;

  const TeacherEmergencyQrScreen({
    super.key,
    required this.sessionId,
    required this.kelas,
    required this.mataPelajaran,
    required this.guruUid,
    required this.guruNama,
    this.isSessionOnline = true,
  });

  @override
  State<TeacherEmergencyQrScreen> createState() =>
      _TeacherEmergencyQrScreenState();
}

class _TeacherEmergencyQrScreenState extends State<TeacherEmergencyQrScreen> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);

  late EmergencyQrToken _activeToken;
  late final ValueNotifier<EmergencyQrToken> _tokenNotifier;
  late final String _backupPin;
  Timer? _ticker;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _presensiStream;

  @override
  void initState() {
    super.initState();
    _activeToken = _buildCurrentToken();
    _tokenNotifier = ValueNotifier<EmergencyQrToken>(_activeToken);
    _backupPin = EmergencyQrService.generateBackupPin(
      sessionId: _activeToken.sessionId,
      dateKey: _activeToken.dateKey,
    );
    if (widget.isSessionOnline &&
        !_activeToken.sessionId.startsWith('offline_qr_')) {
      _presensiStream = FirebaseFirestore.instance
          .collection('sessions')
          .doc(_activeToken.sessionId)
          .collection('presensi')
          .snapshots();
      EmergencyQrService.publishSessionBackupPin(
        sessionId: _activeToken.sessionId,
        pin: _backupPin,
        dateKey: _activeToken.dateKey,
      );
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final EmergencyQrToken next = _buildCurrentToken();
      _tokenNotifier.value = next;
      setState(() {
        _activeToken = next;
      });
    });
  }

  EmergencyQrToken _buildCurrentToken() {
    return EmergencyQrService.generateToken(
      sessionId: widget.sessionId,
      kelas: widget.kelas,
      mataPelajaran: widget.mataPelajaran,
      guruUid: widget.guruUid,
      guruNama: widget.guruNama,
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _tokenNotifier.dispose();
    super.dispose();
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: _navyDark,
        duration: const Duration(seconds: 2),
        content: Text('$label disalin ke papan klip.'),
      ),
    );
  }

  Widget _buildHighContrastQr(String payload, double size) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFCBD5E1),
          width: 1.4,
        ),
      ),
      child: QrImageView(
        data: payload,
        version: QrVersions.auto,
        size: size,
        gapless: true,
        padding: EdgeInsets.zero,
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.L,
        eyeStyle: const QrEyeStyle(
          eyeShape: QrEyeShape.square,
          color: Colors.black,
        ),
        dataModuleStyle: const QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.square,
          color: Colors.black,
        ),
      ),
    );
  }

  Future<void> _showFullscreenQrDialog(bool isOnlineSession) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (BuildContext dialogCtx) {
        final Size screen = MediaQuery.sizeOf(dialogCtx);
        final double qrSize =
            math.min(math.min(screen.width - 112, screen.height - 260), 420.0)
                .clamp(220.0, 420.0);
        return Dialog(
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.all(20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 22),
              child: ValueListenableBuilder<EmergencyQrToken>(
                valueListenable: _tokenNotifier,
                builder: (_, EmergencyQrToken token, __) {
                  final double progress = (token.secondsRemaining /
                          EmergencyQrService.rotationSeconds)
                      .clamp(0.0, 1.0);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${token.kelas} • ${token.mataPelajaran}',
                                  style: AppTypography.cardTitle(
                                    fontSize: 16,
                                    color: _navyDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Pindai dari menu Presensi QR Darurat di VELORA',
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
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _buildHighContrastQr(token.payload, qrSize),
                      const SizedBox(height: 16),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 7,
                          backgroundColor: const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            token.secondsRemaining <= 6
                                ? const Color(0xFFD97706)
                                : _brightBlue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Diperbarui otomatis dalam ${token.secondsRemaining} detik',
                            style: AppTypography.supporting(
                              color: AppTypography.inkMuted,
                            ),
                          ),
                          if (isOnlineSession)
                            Text(
                              'Kode: ${EmergencyQrService.formatBackupPinDisplay(_backupPin)}',
                              style: AppTypography.primaryInfo(
                                fontSize: 14,
                                color: _navyDark,
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final double progress = (_activeToken.secondsRemaining /
            EmergencyQrService.rotationSeconds)
        .clamp(0.0, 1.0);
    final bool isOnlineSession = widget.isSessionOnline &&
        !_activeToken.sessionId.startsWith('offline_qr_');
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    final Widget qrCard = Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: _navyDark.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.verified_user_rounded,
                  size: 15,
                  color: _brightBlue,
                ),
                const SizedBox(width: 6),
                Text(
                  'QR Dinamis Anti-Screenshot (30 dtk)',
                  style: AppTypography.subtitle(
                    fontSize: 12,
                    color: _brightBlue,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildHighContrastQr(
            _activeToken.payload,
            isDesktop ? 304 : 264,
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(
                _activeToken.secondsRemaining <= 6
                    ? const Color(0xFFD97706)
                    : _brightBlue,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Diperbarui otomatis dalam',
                style: AppTypography.supporting(
                  color: AppTypography.inkMuted,
                ),
              ),
              Text(
                '${_activeToken.secondsRemaining} detik',
                style: AppTypography.primaryInfo(
                  fontSize: 13.5,
                  color: _activeToken.secondsRemaining <= 6
                      ? const Color(0xFFD97706)
                      : _navyDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showFullscreenQrDialog(isOnlineSession),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _navyDark,
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  icon: const Icon(Icons.fullscreen_rounded, size: 18),
                  label: Text(
                    'Perbesar QR',
                    style: AppTypography.button(
                      fontSize: 12.5,
                      color: _navyDark,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _copyText(
                    isOnlineSession ? _backupPin : _activeToken.payload,
                    isOnlineSession ? 'Kode Presensi 6 digit' : 'Token QR',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _brightBlue,
                    side: const BorderSide(color: Color(0xFFBFDBFE)),
                    backgroundColor: const Color(0xFFF0F7FF),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: Text(
                    isOnlineSession ? 'Salin Kode' : 'Salin Token',
                    style: AppTypography.button(
                      fontSize: 12.5,
                      color: _brightBlue,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final Widget infoColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isOnlineSession && _presensiStream != null)
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _presensiStream,
            builder: (context, snapshot) {
              final int count = (snapshot.data?.docs ?? const []).where((doc) {
                final String st =
                    (doc.data()['status'] ?? '').toString().trim().toLowerCase();
                return st == 'hadir' || st == 'terlambat';
              }).length;
              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1F7EE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _greenSuccess.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.how_to_reg_rounded,
                      color: _greenSuccess,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Siswa tercatat hadir di sesi ini',
                        style: AppTypography.subtitle(
                          fontSize: 13,
                          color: _navyDark,
                        ),
                      ),
                    ),
                    Text(
                      '$count siswa',
                      style: AppTypography.primaryInfo(
                        fontSize: 14,
                        color: _greenSuccess,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        if (isOnlineSession)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF2FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.pin_rounded,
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
                        'Kode Presensi Cadangan (6 Digit)',
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        EmergencyQrService.formatBackupPinDisplay(_backupPin),
                        style: AppTypography.pageTitle(
                          fontSize: 22,
                          color: _navyDark,
                        ).copyWith(letterSpacing: 2.2),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Salin Kode 6 Digit',
                  onPressed: () =>
                      _copyText(_backupPin, 'Kode Presensi 6 digit'),
                  icon: const Icon(
                    Icons.copy_rounded,
                    color: _brightBlue,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Informasi Sesi QR',
                style: AppTypography.cardTitle(color: _navyDark),
              ),
              const SizedBox(height: 12),
              _buildDetailRow('Kelas', _activeToken.kelas),
              _buildDetailRow(
                'Mata Pelajaran',
                _activeToken.mataPelajaran,
              ),
              _buildDetailRow('Guru Pengampu', _activeToken.guruNama),
              _buildDetailRow('Tanggal (WITA)', _activeToken.dateKey),
              _buildDetailRow(
                'Mode Verifikasi',
                isOnlineSession
                    ? 'Sesi Aktif + Siap Offline'
                    : 'Darurat Offline (Auto-Sync)',
                isLast: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.offline_bolt_rounded,
                color: _brightBlue,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Minta siswa membuka menu "Presensi QR Darurat" di dalam aplikasi VELORA (bukan kamera bawaan HP) lalu arahkan ke QR ini. Jika kamera siswa terkendala fokus/izin, siswa dapat mengetuk "Input Kode Manual" dan memasukkan Kode Presensi 6 digit di atas.',
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkSecondary,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: 'QR Presensi Darurat',
        subtitle: '${_activeToken.kelas} • ${_activeToken.mataPelajaran}',
      ),
      body: ResponsivePageContainer(
        type: isDesktop ? ResponsivePageWidth.wide : ResponsivePageWidth.form,
        maxWidthOverride: isDesktop ? 980 : 560,
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: ResponsiveLayout.horizontalPadding(context),
            vertical: isDesktop ? 24 : 18,
          ),
          child: isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: qrCard),
                    const SizedBox(width: 20),
                    Expanded(flex: 5, child: infoColumn),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    qrCard,
                    const SizedBox(height: 14),
                    infoColumn,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isLast = false}) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: AppTypography.supporting(color: AppTypography.inkMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.primaryInfo(
                fontSize: 13,
                color: _navyDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
