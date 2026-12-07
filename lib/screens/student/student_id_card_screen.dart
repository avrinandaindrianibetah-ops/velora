import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../services/face_profile_service.dart';
import '../../services/student_id_card_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Kartu Pelajar Digital & QR Identitas Resmi SMA Negeri 2 Tondano (Bertanda Tangan HMAC).
class StudentIdCardScreen extends StatelessWidget {
  final String uid;
  final String studentName;
  final String nisn;
  final String kelas;
  final String? academicYear;

  const StudentIdCardScreen({
    super.key,
    required this.uid,
    required this.studentName,
    required this.nisn,
    required this.kelas,
    this.academicYear,
  });

  String get _effectiveAcademicYear =>
      (academicYear != null && academicYear!.trim().isNotEmpty)
          ? academicYear!.trim()
          : AcademicYearHelper.getCurrentAcademicYear();

  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  String _initials(String name) {
    final List<String> parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'S';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final String qrPayload = StudentIdCardService.generateIdQrPayload(
      uid: uid,
      nisn: nisn,
      kelas: kelas,
      nama: studentName,
    );

    return Scaffold(
      backgroundColor: _bg,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Kartu Pelajar Digital',
        subtitle: 'Identitas resmi peserta didik SMA Negeri 2 Tondano + QR Piket',
      ),
      body: StreamBuilder<FaceProfileData?>(
        stream: FaceProfileService.streamFaceProfile(uid),
        builder: (
          BuildContext context,
          AsyncSnapshot<FaceProfileData?> faceSnap,
        ) {
          Uint8List? avatarBytes;
          final String b64 = faceSnap.data?.referenceImageBase64 ?? '';
          if (b64.isNotEmpty) {
            try {
              avatarBytes = base64Decode(b64);
            } catch (_) {
              avatarBytes = null;
            }
          }

          final Widget idCardWidget = Container(
            constraints: const BoxConstraints(maxWidth: 460),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color(0xFF153477),
                  Color(0xFF0B1F4B),
                  Color(0xFF071636),
                ],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF0B1F4B).withValues(alpha: 0.24),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          'assets/app_logo.png',
                          width: 36,
                          height: 36,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.school_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SMA NEGERI 2 TONDANO',
                              style: AppTypography.cardTitle(
                                fontSize: 13.5,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                            Text(
                              'KARTU PELAJAR DIGITAL • TA $_effectiveAcademicYear',
                              style: AppTypography.supporting(
                                fontSize: 10.5,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color:
                                const Color(0xFF34D399).withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          'AKTIF',
                          style: AppTypography.groupLabel(
                            fontSize: 10.5,
                            color: const Color(0xFF6EE7B7),
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                            width: 1.5,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: avatarBytes != null
                            ? Image.memory(avatarBytes, fit: BoxFit.cover)
                            : Center(
                                child: Text(
                                  _initials(studentName),
                                  style: AppTypography.pageTitle(
                                    fontSize: 22,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              studentName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.pageTitle(
                                fontSize: 18,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'NISN: ${nisn.isEmpty ? '-' : nisn}',
                              style: AppTypography.heroMetric(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Rombel: $kelas',
                              style: AppTypography.supporting(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        QrImageView(
                          data: qrPayload,
                          version: QrVersions.auto,
                          size: 112,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: _navy,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: _navy,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'QR Identitas Terenkripsi',
                                style: AppTypography.cardTitle(
                                  fontSize: 13.5,
                                  color: _navy,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Tunjukkan QR ini ke Guru Piket di gerbang sekolah atau perpustakaan untuk verifikasi cepat.',
                                style: AppTypography.supporting(
                                  fontSize: 11.5,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 8),
                              DesktopStatusDot.active(
                                label: 'QR Resmi Terverifikasi',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );

          final Widget infoPanel = Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.verified_user_outlined,
                        color: Color(0xFF047857),
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Keamanan & Penggunaan Kartu',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0B1F4B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '• Kode QR ini memiliki tanda pengesahan digital sekolah sehingga aman dan tidak dapat dipalsukan.\n'
                  '• Dapat dipindai langsung di Pos Gerbang Sekolah oleh Guru Piket untuk mencatat kehadiran harian.\n'
                  '• Foto kartu otomatis menyesuaikan foto verifikasi wajah Anda apabila sudah didaftarkan.',
                  style: AppTypography.body(
                    fontSize: 13,
                    color: AppTypography.inkBody,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: qrPayload));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Token QR Identitas disalin ke clipboard.',
                        ),
                        backgroundColor: Color(0xFF059669),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('Salin Token QR Identitas'),
                ),
              ],
            ),
          );

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveLayout.horizontalPadding(context),
              vertical: 24,
            ),
            child: ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              child: isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        idCardWidget,
                        const SizedBox(width: 24),
                        Expanded(child: infoPanel),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        idCardWidget,
                        const SizedBox(height: 18),
                        infoPanel,
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}
