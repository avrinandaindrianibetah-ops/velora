import 'dart:convert';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../services/face_profile_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import 'presence_screen.dart';

/// Halaman Pendaftaran & Pembaruan Profil Referensi Wajah 1-ke-1 (Siswa).
/// Mendukung kamera depan (Android APK & Chrome WebRTC) serta unggah foto fallback.
class FaceEnrollmentScreen extends StatefulWidget {
  final String uid;
  final String studentName;
  final String studentClass;

  const FaceEnrollmentScreen({
    super.key,
    required this.uid,
    required this.studentName,
    required this.studentClass,
  });

  @override
  State<FaceEnrollmentScreen> createState() => _FaceEnrollmentScreenState();
}

class _FaceEnrollmentScreenState extends State<FaceEnrollmentScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  CameraController? _cameraController;
  bool _isInitializingCamera = false;
  bool _cameraReady = false;
  String? _cameraError;
  Uint8List? _capturedBytes;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _initFrontCamera();
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _initFrontCamera() async {
    setState(() {
      _isInitializingCamera = true;
      _cameraError = null;
    });
    try {
      final List<CameraDescription> cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _cameraError =
              'Kamera tidak terdeteksi. Anda tetap dapat mengunggah foto wajah yang jelas.';
          _isInitializingCamera = false;
        });
        return;
      }
      final CameraDescription front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final CameraController ctrl = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _cameraController = ctrl;
        _cameraReady = true;
        _isInitializingCamera = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameraError =
            'Izin kamera tidak tersedia atau perangkat tanpa kamera. Gunakan tombol Unggah Foto Wajah di bawah.';
        _isInitializingCamera = false;
      });
    }
  }

  Future<void> _captureFromCamera() async {
    final CameraController? ctrl = _cameraController;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    try {
      final XFile shot = await ctrl.takePicture();
      final Uint8List bytes = await shot.readAsBytes();
      if (!mounted) return;
      setState(() => _capturedBytes = bytes);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengambil foto kamera: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _pickPhotoFile() async {
    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.image,
      );
      if (file == null) return;
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      
      if (!mounted) return;
      setState(() => _capturedBytes = bytes);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memilih foto: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _saveFaceProfile() async {
    final Uint8List? bytes = _capturedBytes;
    if (bytes == null || bytes.isEmpty) return;

    final String effectiveUid = widget.uid.trim().isNotEmpty
        ? widget.uid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    if (effectiveUid.isEmpty) return;

    setState(() => _isSaving = true);
    try {
      await FaceProfileService.saveFaceProfile(
        uid: effectiveUid,
        studentName: widget.studentName,
        studentClass: widget.studentClass,
        imageBytes: bytes,
      );
      if (!mounted) return;
      setState(() => _capturedBytes = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Profil Referensi Wajah 1-ke-1 berhasil disimpan dan aktif untuk verifikasi presensi.',
          ),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan profil wajah: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final String effectiveUid = widget.uid.trim().isNotEmpty
        ? widget.uid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');

    return Scaffold(
      backgroundColor: _bg,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Verifikasi Profil Wajah',
        subtitle: 'Foto referensi pribadi untuk pencocokan saat presensi KBM',
      ),
      body: StreamBuilder<FaceProfileData?>(
        stream: FaceProfileService.streamFaceProfile(effectiveUid),
        builder: (
          BuildContext context,
          AsyncSnapshot<FaceProfileData?> snap,
        ) {
          final FaceProfileData? enrolled = snap.data;
          Uint8List? existingPhoto;
          if (enrolled != null && enrolled.referenceImageBase64.isNotEmpty) {
            try {
              existingPhoto = base64Decode(enrolled.referenceImageBase64);
            } catch (_) {}
          }

          final Widget captureCard = Container(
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
                      icon: Icons.face_retouching_natural_rounded,
                      tone: Velora3DIconTone.primary,
                      size: Velora3DIconSize.medium,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ambil Foto Referensi Wajah',
                            style: AppTypography.cardTitle(
                              fontSize: 15.5,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          Text(
                            'Pastikan pencahayaan terang, tanpa masker, dan menghadap lurus ke kamera.',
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
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 320,
                    color: const Color(0xFF0F172A),
                    alignment: Alignment.center,
                    child: _capturedBytes != null
                        ? Image.memory(
                            _capturedBytes!,
                            width: double.infinity,
                            height: 320,
                            fit: BoxFit.contain,
                          )
                        : (_cameraReady && _cameraController != null)
                            ? PresenceScreen.buildAdaptiveCameraPreview(
                                _cameraController!,
                                backgroundColor: const Color(0xFF0F172A),
                              )
                            : Padding(
                                padding: const EdgeInsets.all(20),
                                child: _isInitializingCamera
                                    ? const CircularProgressIndicator(
                                        color: Colors.white,
                                      )
                                    : Text(
                                        _cameraError ?? 'Menyiapkan kamera...',
                                        textAlign: TextAlign.center,
                                        style: AppTypography.supporting(
                                          color: Colors.white70,
                                        ),
                                      ),
                              ),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (_capturedBytes == null && _cameraReady)
                      FilledButton.icon(
                        onPressed: _captureFromCamera,
                        style: FilledButton.styleFrom(
                          backgroundColor: _navy,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: const Icon(Icons.camera_alt_rounded, size: 18),
                        label: const Text('Ambil Foto Wajah'),
                      ),
                    if (_capturedBytes != null) ...[
                      FilledButton.icon(
                        onPressed: _isSaving ? null : _saveFaceProfile,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: _isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.verified_rounded, size: 18),
                        label: const Text('Simpan Sebagai Profil Wajah'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _capturedBytes = null),
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        label: const Text('Ulangi Foto'),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: _pickPhotoFile,
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: const Text('Unggah Foto dari Galeri'),
                    ),
                  ],
                ),
              ],
            ),
          );

          final Widget statusCard = Container(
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
                Text(
                  'Status Profil Wajah Terdaftar',
                  style: AppTypography.cardTitle(
                    fontSize: 15.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
                const SizedBox(height: 12),
                if (enrolled != null && enrolled.hasValidSignature) ...[
                  DesktopStatusDot.active(
                    label: 'Aktif & Siap Pencocokan 1-ke-1',
                  ),
                  const SizedBox(height: 14),
                  if (existingPhoto != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        existingPhoto,
                        width: 140,
                        height: 140,
                        fit: BoxFit.cover,
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    'Saat Anda mengirim presensi swafoto di kelas, sistem otomatis membandingkan kecocokan dengan profil referensi ini. '
                    'Skor di bawah 70% tidak memblokir KBM darurat, tetapi ditandai "Perlu Review Guru" pada panel Monitoring.',
                    style: AppTypography.supporting(
                      fontSize: 12.5,
                      color: AppTypography.inkMuted,
                      height: 1.5,
                    ),
                  ),
                ] else ...[
                  DesktopStatusDot.inactive(label: 'Belum Terdaftar'),
                  const SizedBox(height: 10),
                  Text(
                    'Daftarkan 1 foto wajah jelas Anda agar identitas presensi swafoto terverifikasi otomatis 1-ke-1 dan foto tampil di Kartu Pelajar Digital.',
                    style: AppTypography.supporting(
                      fontSize: 12.5,
                      color: AppTypography.inkMuted,
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          );

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveLayout.horizontalPadding(context),
              vertical: 20,
            ),
            child: ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              child: isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: captureCard),
                        const SizedBox(width: 22),
                        Expanded(flex: 2, child: statusCard),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        captureCard,
                        const SizedBox(height: 16),
                        statusCard,
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}
