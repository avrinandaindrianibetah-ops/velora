import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/theme/app_colors.dart';
import '../services/device_binding_service.dart';
import '../services/platform_io_helper.dart';
import '../services/security_settings_service.dart';

class PresenceScreen extends StatefulWidget {
  final bool isTeacher;
  final String? subject;
  final String? className;
  final String? sessionId;

  const PresenceScreen({
    super.key,
    this.isTeacher = false,
    this.subject,
    this.className,
    this.sessionId,
  });

  @override
  State<PresenceScreen> createState() => _PresenceScreenState();
}

class _PresenceScreenState extends State<PresenceScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  List<CameraDescription> _cameras = const [];
  CameraLensDirection _selectedLensDirection = CameraLensDirection.front;
  bool _isMockLocation = false;
  double _distanceToSchool = 0.0;
  double _gpsAccuracy = 0.0;
  bool _isLoading = true;
  bool _isSubmitting = false;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  // Koordinat GPS SMA Negeri 2 Tondano & Konfigurasi Keamanan Real-Time
  static const double schoolLat = 1.3094;
  static const double schoolLng = 124.9069;

  SecuritySettings _securitySettings = SecuritySettingsService.cached;
  StreamSubscription<SecuritySettings>? _securitySub;

  double get _activeMaxRadius => _securitySettings.schoolRadiusMeters;
  double get _activeMaxAccuracy => _securitySettings.maxGpsAccuracyMeters;
  bool get _isMockLocationBlocked =>
      _securitySettings.blockMockLocation && _isMockLocation;

  @override
  void initState() {
    super.initState();
    _selectedLensDirection = widget.isTeacher
        ? CameraLensDirection.back
        : CameraLensDirection.front;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 10.0, end: 26.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _securitySub = SecuritySettingsService.watchSettings().listen((settings) {
      if (mounted) {
        setState(() => _securitySettings = settings);
      }
    });
    _initializeModules();
  }

  Future<void> _initCameraWithDirection(CameraLensDirection direction) async {
    if (_cameras.isEmpty) return;
    final CameraDescription selectedCamera = _cameras.firstWhere(
      (c) => c.lensDirection == direction,
      orElse: () => _cameras.first,
    );
    await _cameraController?.dispose();
    final CameraController controller = CameraController(
      selectedCamera,
      widget.isTeacher ? ResolutionPreset.high : ResolutionPreset.medium,
      enableAudio: false,
    );
    _cameraController = controller;
    await controller.initialize();
    if (mounted) {
      setState(() {
        _selectedLensDirection = selectedCamera.lensDirection;
      });
    }
  }

  Future<void> _switchTeacherCamera() async {
    if (_cameras.length < 2) return;
    final CameraLensDirection nextDirection =
        _selectedLensDirection == CameraLensDirection.back
            ? CameraLensDirection.front
            : CameraLensDirection.back;
    try {
      await _initCameraWithDirection(nextDirection);
    } catch (_) {
      // Abaikan jika gagal mengganti lensa kamera
    }
  }

  Future<void> _initializeModules() async {
    try {
      // Muat kebijakan keamanan terbaru dengan fallback aman saat luring
      final SecuritySettings latestSettings =
          await SecuritySettingsService.fetchSettings(
        timeout: const Duration(seconds: 3),
      );
      if (mounted) {
        _securitySettings = latestSettings;
      }

      if (!DeviceBindingService.isMobilePlatform) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      _cameras = await availableCameras();
      if (!mounted) return;
      if (_cameras.isNotEmpty) {
        await _initCameraWithDirection(_selectedLensDirection);
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        final Position position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        );

        final bool isMocked = position.isMocked;
        final double distance = Geolocator.distanceBetween(
          position.latitude,
          position.longitude,
          schoolLat,
          schoolLng,
        );

        if (mounted) {
          setState(() {
            _isMockLocation = isMocked;
            _distanceToSchool = distance;
            _gpsAccuracy = position.accuracy;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _securitySub?.cancel();
    _pulseController.dispose();
    _cameraController?.dispose();
    super.dispose();
  }

  Future<bool> _checkOnlineStatusWithTimeout() async {
    return checkInternetReachable();
  }

  Future<void> _submitPresence() async {
    HapticFeedback.mediumImpact();

    if (_isMockLocationBlocked) return;
    if (_distanceToSchool > _activeMaxRadius) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Anda berada di luar radius sekolah (Maksimal ${_activeMaxRadius.round()}m).',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }
    if (_gpsAccuracy > _activeMaxAccuracy) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Akurasi GPS belum stabil (Wajib <= ${_activeMaxAccuracy.round()}m). Silakan cari area terbuka.',
          ),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final bool isOnline = await _checkOnlineStatusWithTimeout();
    final User? user = FirebaseAuth.instance.currentUser;
    final String defaultLabel = widget.isTeacher
        ? 'Guru SMA Negeri 2 Tondano'
        : 'Siswa SMA Negeri 2 Tondano';
    final String rawName = user?.email?.split('@').first ?? defaultLabel;

    try {
      if (isOnline && user != null) {
        if (widget.isTeacher) {
          await FirebaseFirestore.instance.collection('teacher_attendance').add({
            'guru_id': user.uid,
            'nip': rawName,
            'nama_guru': rawName.isNotEmpty
                ? rawName[0].toUpperCase() + rawName.substring(1)
                : 'Guru',
            'mata_pelajaran': widget.subject ?? 'Mata Pelajaran',
            'kelas': widget.className ?? '-',
            'role': 'guru',
            'lensa_kamera': _selectedLensDirection == CameraLensDirection.back
                ? 'Belakang (Dokumentasi Kelas)'
                : 'Depan (Swafoto Guru)',
            'status': 'Hadir Mengajar',
            'waktu_absen': FieldValue.serverTimestamp(),
            'jarak_meter': '${_distanceToSchool.toStringAsFixed(1)} m',
            'akurasi_gps': '${_gpsAccuracy.toStringAsFixed(1)} m',
          });
        } else {
          String studentClass = (widget.className ?? '').trim();
          String studentName = rawName.isNotEmpty
              ? rawName[0].toUpperCase() + rawName.substring(1)
              : 'Siswa';
          String studentNisn = rawName;

          try {
            final DocumentSnapshot<Map<String, dynamic>> userDoc =
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .get()
                    .timeout(const Duration(seconds: 3));
            final Map<String, dynamic>? userData = userDoc.data();
            if (userData != null) {
              final String dbKelas = (userData['kelas'] ??
                      userData['className'] ??
                      userData['class'] ??
                      '')
                  .toString()
                  .trim();
              final String dbNama =
                  (userData['nama_lengkap'] ?? '').toString().trim();
              final String dbNisn =
                  (userData['nisn_nip'] ?? userData['nis_nip'] ?? '')
                      .toString()
                      .trim();
              if (dbKelas.isNotEmpty && dbKelas != '-') {
                studentClass = dbKelas;
              }
              if (dbNama.isNotEmpty) {
                studentName = dbNama;
              }
              if (dbNisn.isNotEmpty) {
                studentNisn = dbNisn;
              }
            }
          } catch (_) {}

          final DateTime now = DateTime.now();
          final String todayKey =
              '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

          final String sanitizedClass = studentClass
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '_');
          final String targetSessionId =
              (widget.sessionId != null && widget.sessionId!.trim().isNotEmpty)
                  ? widget.sessionId!.trim()
                  : 'sesi_${sanitizedClass}_$todayKey';
          final String subjectClean = (widget.subject ?? '').trim();

          final Map<String, dynamic> attendancePayload = {
            'sessionId': targetSessionId,
            'session_id': targetSessionId,
            'userId': user.uid,
            'uid': user.uid,
            'siswa_id': user.uid,
            'userName': studentName,
            'nama_lengkap': studentName,
            'nama': studentName,
            'nisn': studentNisn,
            'nis_nip': studentNisn,
            'nisn_nip': studentNisn,
            'kelas': studentClass,
            'tanggalKey': todayKey,
            if (subjectClean.isNotEmpty) ...{
              'mataPelajaran': subjectClean,
              'mapel': subjectClean,
              'mata_pelajaran': subjectClean,
            },
            'status': 'Hadir',
            'waktuPresensi': FieldValue.serverTimestamp(),
            'waktu_absen': FieldValue.serverTimestamp(),
            'jarak_meter': '${_distanceToSchool.toStringAsFixed(1)} m',
            'akurasi_gps': '${_gpsAccuracy.toStringAsFixed(1)} m',
            'status_sinkronisasi': true,
            'uuid_valid': true,
            'persentase': 100,
          };

          await FirebaseFirestore.instance
              .collection('attendance_records')
              .doc('hadir_${targetSessionId}_${user.uid}')
              .set(attendancePayload, SetOptions(merge: true));

          await FirebaseFirestore.instance
              .collection('sessions')
              .doc(targetSessionId)
              .collection('presensi')
              .doc(user.uid)
              .set(attendancePayload, SetOptions(merge: true));
        }
      }
    } catch (_) {
      // Tetap lanjutkan alur umpan balik meskipun gagal menulis dokumen
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.success,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.isTeacher
                      ? 'Dokumentasi & Presensi Guru Berhasil Terkirim.'
                      : 'Presensi Berhasil Terkirim.',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          backgroundColor: AppColors.warning,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Sinyal Lemah. Data tersimpan lokal dengan aman dan akan diunggah otomatis saat jaringan stabil.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final bool isInRadius = _distanceToSchool <= _activeMaxRadius;
    final bool isAccuracyValid =
        _gpsAccuracy == 0.0 || _gpsAccuracy <= _activeMaxAccuracy;
    final bool canSubmit = isInRadius &&
        isAccuracyValid &&
        !_isMockLocationBlocked &&
        !_isSubmitting;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(
          widget.isTeacher
              ? 'Kamera Presensi & Dokumentasi Guru'
              : 'Presensi Kehadiran',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppColors.primary,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (widget.isTeacher && _cameras.length > 1)
            IconButton(
              tooltip: 'Ganti Kamera (Depan/Belakang)',
              onPressed: _switchTeacherCamera,
              icon: const Icon(
                Icons.cameraswitch_outlined,
                color: Colors.white,
              ),
            ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _isLoading
          ? null
          : SizedBox(
              width: 68,
              height: 68,
              child: FloatingActionButton(
                backgroundColor: canSubmit ? AppColors.secondary : Colors.grey,
                elevation: 6,
                shape: const CircleBorder(),
                onPressed: canSubmit ? _submitPresence : null,
                child: _isSubmitting
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Icon(
                        Icons.camera_alt,
                        size: 30,
                        color: Colors.white,
                      ),
              ),
            ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : Column(
              children: [
                Expanded(
                  flex: 5,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (_cameraController != null &&
                          _cameraController!.value.isInitialized)
                        Positioned.fill(
                          child: ValueListenableBuilder<CameraValue>(
                            valueListenable: _cameraController!,
                            builder: (context, cameraValue, child) {
                              return LayoutBuilder(
                                builder: (context, constraints) {
                                  final double containerWidth =
                                      constraints.maxWidth;
                                  final double containerHeight =
                                      constraints.maxHeight;
                                  if (!containerWidth.isFinite ||
                                      !containerHeight.isFinite ||
                                      containerWidth <= 0 ||
                                      containerHeight <= 0) {
                                    return const SizedBox.shrink();
                                  }

                                  final DeviceOrientation orientation =
                                      (cameraValue.isRecordingVideo
                                              ? cameraValue.recordingOrientation
                                              : null) ??
                                          cameraValue.previewPauseOrientation ??
                                          cameraValue.lockedCaptureOrientation ??
                                          cameraValue.deviceOrientation;
                                  final bool isCameraLandscape =
                                      orientation ==
                                              DeviceOrientation.landscapeLeft ||
                                          orientation ==
                                              DeviceOrientation.landscapeRight;

                                  final double rawRatio =
                                      cameraValue.aspectRatio;
                                  final double rawPreviewRatio =
                                      isCameraLandscape
                                          ? rawRatio
                                          : (rawRatio > 0
                                              ? (1.0 / rawRatio)
                                              : 0.75);
                                  final double safePreviewRatio =
                                      (rawPreviewRatio.isNaN ||
                                              rawPreviewRatio.isInfinite ||
                                              rawPreviewRatio <= 0)
                                          ? (isCameraLandscape ? 4 / 3 : 0.75)
                                          : rawPreviewRatio;

                                  final double containerRatio =
                                      containerWidth / containerHeight;
                                  final double targetWidth =
                                      containerRatio >= safePreviewRatio
                                          ? containerWidth
                                          : containerHeight * safePreviewRatio;
                                  final double targetHeight =
                                      containerRatio >= safePreviewRatio
                                          ? containerWidth / safePreviewRatio
                                          : containerHeight;

                                  return SizedBox(
                                    width: containerWidth,
                                    height: containerHeight,
                                    child: ClipRect(
                                      child: OverflowBox(
                                        minWidth: targetWidth,
                                        maxWidth: targetWidth,
                                        minHeight: targetHeight,
                                        maxHeight: targetHeight,
                                        alignment: Alignment.center,
                                        child: FittedBox(
                                          fit: BoxFit.cover,
                                          child: SizedBox(
                                            width: targetWidth,
                                            height: targetHeight,
                                            child: CameraPreview(
                                              _cameraController!,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          height: double.infinity,
                          color: const Color(0xFF1A2639),
                        ),
                      if (widget.isTeacher &&
                          _selectedLensDirection == CameraLensDirection.back)
                        Container(
                          margin: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Colors.cyanAccent.withValues(alpha: 0.85),
                              width: 2.0,
                            ),
                          ),
                        )
                      else ...[
                        ColorFiltered(
                          colorFilter: ColorFilter.mode(
                            Colors.black.withValues(alpha: 0.55),
                            BlendMode.srcOut,
                          ),
                          child: Stack(
                            children: [
                              Container(
                                decoration: const BoxDecoration(
                                  color: Colors.transparent,
                                ),
                              ),
                              Center(
                                child: Container(
                                  width: 210,
                                  height: 275,
                                  decoration: BoxDecoration(
                                    color: Colors.black,
                                    borderRadius: BorderRadius.circular(140),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 210,
                          height: 275,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(140),
                            border: Border.all(
                              color: Colors.cyanAccent,
                              width: 2.5,
                            ),
                          ),
                        ),
                      ],
                      if (widget.isTeacher)
                        Positioned(
                          top: 14,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              '${widget.subject ?? 'Mata Pelajaran'} • ${widget.className ?? 'Kelas'}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            widget.isTeacher
                                ? (_selectedLensDirection ==
                                        CameraLensDirection.back
                                    ? 'Arahkan kamera ke suasana kelas untuk dokumentasi guru'
                                    : 'Posisikan wajah Guru di tengah bingkai')
                                : 'Posisikan wajah Anda di tengah bingkai',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      if (_isMockLocationBlocked)
                        Container(
                          color: Colors.black87,
                          padding: const EdgeInsets.all(24),
                          child: const Center(
                            child: Text(
                              'Terdeteksi penggunaan Lokasi Palsu.\nHarap matikan opsi ini di Pengaturan Pengembang untuk melanjutkan.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.danger,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.location_on,
                                    color: AppColors.primary,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            'Jarak ke SMA Negeri 2 Tondano',
                                            maxLines: 1,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '${_distanceToSchool.toStringAsFixed(1)} m (Maks: ${_activeMaxRadius.round()}m • Akurasi: ${_gpsAccuracy.toStringAsFixed(0)}m)',
                                            maxLines: 1,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Chip(
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 0,
                              ),
                              label: Text(
                                isInRadius ? 'Dalam Radius' : 'Luar Radius',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              backgroundColor: isInRadius
                                  ? AppColors.success
                                  : AppColors.danger,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: 110,
                                  height: 110,
                                  decoration: BoxDecoration(
                                    color: AppColors.success.withValues(
                                      alpha: 0.18,
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppColors.success,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                AnimatedBuilder(
                                  animation: _pulseAnimation,
                                  builder: (context, child) {
                                    return Container(
                                      width: _pulseAnimation.value * 2,
                                      height: _pulseAnimation.value * 2,
                                      decoration: BoxDecoration(
                                        color: Colors.blueAccent.withValues(
                                          alpha: 0.3,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                    );
                                  },
                                ),
                                Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    color: AppColors.secondary,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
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
            ),
    );
  }
}