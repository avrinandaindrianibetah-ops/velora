import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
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
  Timer? _ticker;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _presensiStream;

  @override
  void initState() {
    super.initState();
    _activeToken = _buildCurrentToken();
    if (widget.isSessionOnline &&
        !_activeToken.sessionId.startsWith('offline_qr_')) {
      _presensiStream = FirebaseFirestore.instance
          .collection('sessions')
          .doc(_activeToken.sessionId)
          .collection('presensi')
          .snapshots();
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _activeToken = _buildCurrentToken();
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
    super.dispose();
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
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFCBD5E1),
                width: 1.4,
              ),
            ),
            child: QrImageView(
              data: _activeToken.payload,
              version: QrVersions.auto,
              size: isDesktop ? 268 : 236,
              gapless: true,
              backgroundColor: Colors.white,
              errorCorrectionLevel: QrErrorCorrectLevel.M,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: _navyDark,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: _navyDark,
              ),
            ),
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
                  'Minta siswa membuka menu "Presensi QR Darurat" pada Beranda Siswa dan mengarahkan kamera ke QR ini. Tetap berfungsi tanpa internet maupun GPS.',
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
