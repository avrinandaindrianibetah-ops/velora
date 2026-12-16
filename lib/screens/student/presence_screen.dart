import 'dart:async';
import 'dart:convert' show base64Encode;
import 'dart:math' show Random, max;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart'
    show TargetPlatform, WriteBuffer, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/platform_io_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/face_profile_service.dart';
import '../../services/local_queue_service.dart';
import 'student_qr_presence_screen.dart';

enum _LivenessChallenge { blink, smile }

class PresenceScreen extends StatefulWidget {
  final bool isTeacher;
  final String? subject;
  final String? subjectName;
  final String? className;
  final String? sessionId;
  final String? scheduleId;
  final String? room;
  final String? teacherName;
  final String? sessionTime;
  final String? scheduleTime;

  const PresenceScreen({
    super.key,
    this.isTeacher = false,
    this.subject,
    this.subjectName,
    this.className,
    this.sessionId,
    this.scheduleId,
    this.room,
    this.teacherName,
    this.sessionTime,
    this.scheduleTime,
  });

  /// Menghitung rasio aspek natural kamera dan mode `BoxFit` adaptif agar
  /// pratinjau kamera pada HP maupun Laptop tidak nge-zoom terlalu dekat.
  ///
  /// - Pada Web (`camera_web`), `cameraValue.aspectRatio` sudah sesuai orientasi
  ///   tampil aktual `<video>` (`videoWidth / videoHeight`) sehingga tidak boleh dibalik.
  /// - Pada Android/iOS native, sensor melapor rasio landscape sehingga perlu dibalik
  ///   ketika layar dalam orientasi portrait.
  static ({double naturalAspectRatio, BoxFit fit}) resolveCameraFraming({
    required double rawAspectRatio,
    required double containerWidth,
    required double containerHeight,
    required bool isWeb,
    required bool isLandscapeOrientation,
    double maxCoverCropFactor = 1.22,
  }) {
    final double safeRaw = (rawAspectRatio.isNaN ||
            rawAspectRatio.isInfinite ||
            rawAspectRatio <= 0)
        ? (isLandscapeOrientation ? 4 / 3 : 3 / 4)
        : rawAspectRatio;

    final double naturalRatio = isWeb
        ? safeRaw
        : (isLandscapeOrientation
            ? (safeRaw < 1.0 ? 1.0 / safeRaw : safeRaw)
            : (safeRaw > 1.0 ? 1.0 / safeRaw : safeRaw));

    final double containerRatio = (containerWidth > 0 && containerHeight > 0)
        ? containerWidth / containerHeight
        : naturalRatio;

    final double cropFactor = max(
      containerRatio / naturalRatio,
      naturalRatio / containerRatio,
    );
    final BoxFit fit =
        cropFactor <= maxCoverCropFactor ? BoxFit.cover : BoxFit.contain;

    return (naturalAspectRatio: naturalRatio, fit: fit);
  }

  /// Widget pratinjau kamera proporsional lintas platform (Chrome HP, Chrome Laptop, & APK).
  static Widget buildAdaptiveCameraPreview(
    CameraController controller, {
    Color backgroundColor = const Color(0xFF090E1A),
    double maxCoverCropFactor = 1.22,
  }) {
    return ValueListenableBuilder<CameraValue>(
      valueListenable: controller,
      builder: (BuildContext context, CameraValue cameraValue, Widget? _) {
        if (!cameraValue.isInitialized) {
          return ColoredBox(color: backgroundColor);
        }
        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double containerWidth = constraints.maxWidth;
            final double containerHeight = constraints.maxHeight;
            if (!containerWidth.isFinite ||
                !containerHeight.isFinite ||
                containerWidth <= 0 ||
                containerHeight <= 0) {
              return ColoredBox(color: backgroundColor);
            }

            final DeviceOrientation orientation = (cameraValue.isRecordingVideo
                    ? cameraValue.recordingOrientation
                    : null) ??
                cameraValue.previewPauseOrientation ??
                cameraValue.lockedCaptureOrientation ??
                cameraValue.deviceOrientation;
            final bool isLandscapeOrientation =
                orientation == DeviceOrientation.landscapeLeft ||
                    orientation == DeviceOrientation.landscapeRight;

            double rawRatio = cameraValue.aspectRatio;
            if ((rawRatio.isNaN || rawRatio.isInfinite || rawRatio <= 0) &&
                cameraValue.previewSize != null &&
                cameraValue.previewSize!.height > 0) {
              rawRatio =
                  cameraValue.previewSize!.width / cameraValue.previewSize!.height;
            }

            final ({double naturalAspectRatio, BoxFit fit}) framing =
                resolveCameraFraming(
              rawAspectRatio: rawRatio,
              containerWidth: containerWidth,
              containerHeight: containerHeight,
              isWeb: kIsWeb,
              isLandscapeOrientation: isLandscapeOrientation,
              maxCoverCropFactor: maxCoverCropFactor,
            );

            const double baseHeight = 1000.0;
            final double baseWidth = baseHeight * framing.naturalAspectRatio;

            // Di Web, panggil `controller.buildPreview()` langsung agar tidak terkena
            // bug `CameraPreview` yang membalik `1 / aspectRatio` pada `<video>`
            // (penyebab utama gambar tampak sangat dekat/ter-zoom 3x–5x di Chrome HP & Laptop).
            final Widget rawPreviewWidget = kIsWeb
                ? controller.buildPreview()
                : CameraPreview(controller);

            return ColoredBox(
              color: backgroundColor,
              child: ClipRect(
                child: SizedBox.expand(
                  child: FittedBox(
                    fit: framing.fit,
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: baseWidth,
                      height: baseHeight,
                      child: rawPreviewWidget,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  State<PresenceScreen> createState() => _PresenceScreenState();
}

class _PresenceScreenState extends State<PresenceScreen>
    with WidgetsBindingObserver {
  static const Color _viewfinderBg = Color(0xFF090E1A);
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _tealValid = Color(0xFF14B8A6);
  static const Color _tealDark = Color(0xFF0F766E);
  static const Color _dangerRed = Color(0xFFDC2626);
  static const Color _amberWarn = Color(0xFFD97706);

  // Koordinat GPS dinamis (disinkronkan real-time dari SecuritySettingsService / Firestore)
  double get _activeSchoolLat => _securitySettings.schoolLat;
  double get _activeSchoolLng => _securitySettings.schoolLng;

  // Jam Live WITA (UTC+8) diperbarui setiap 1 detik
  Timer? _clockTimer;
  DateTime _nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));

  // State Kamera Langsung (Front Camera default untuk Siswa)
  CameraController? _cameraController;
  List<CameraDescription> _cameras = const <CameraDescription>[];
  CameraLensDirection _selectedLensDirection = CameraLensDirection.front;
  bool _isInitializingCamera = true;
  bool _cameraPermissionDenied = false;
  bool _cameraUnavailable = false;
  String? _cameraErrorText;
  bool _isCapturingPhoto = false;

  // State Hasil Foto (Alur 2-Langkah: Jepret -> Pratinjau Watermark -> Kirim)
  Uint8List? _capturedPhotoBytes;
  String _capturedPhotoPath = '';
  String _capturedTimeWita = '';
  double _capturedDistanceMeters = 0.0;
  bool _isFaceVerifiedByAi = false;

  // State Active Liveness Detection (Anti-Spoofing Kedip / Senyum)
  _LivenessChallenge _livenessChallenge = _LivenessChallenge.smile;
  bool _isLivenessPassed = false;
  bool _isStreamingLiveness = false;
  bool _isProcessingLivenessFrame = false;
  bool _hasProcessedLiveLivenessFrame = false;
  bool _sawEyesOpen = false;
  bool _sawEyesClosed = false;
  DateTime _lastLivenessFrameAt = DateTime.fromMillisecondsSinceEpoch(0);
  FaceDetector? _liveFaceDetector;
  CameraDescription? _activeCameraDescription;

  // State Lokasi GPS Real-Time
  StreamSubscription<Position>? _gpsStreamSub;
  Position? _lastPosition;
  bool _gpsReady = false;
  bool _gpsServiceDisabled = false;
  bool _gpsPermissionDenied = false;
  bool _isMockLocation = false;
  double _distanceToSchool = 0.0;
  double _gpsAccuracy = 0.0;
  bool _isRefreshingGps = false;

  // State Sesi Presensi & Kehadiran Real-Time (Role Siswa)
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _specificSessionSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sessionsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _attendanceSub;
  DocumentSnapshot<Map<String, dynamic>>? _latestSpecificSessionDoc;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestSessionDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestAttendanceDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  bool _hasReceivedSessionsSnapshot = false;
  bool _wasExplicitSessionClosed = false;

  String _studentClass = '';
  String _studentName = '';
  String _studentNisn = '';

  bool _hasActiveSession = false;
  bool _alreadyCheckedInActiveSession = false;
  String _liveSessionId = '';
  String _liveSubject = '';
  String _liveTeacher = '';
  String _liveRoom = '';
  String _liveTime = '';
  int _livePertemuanKe = 1;

  bool _isSubmitting = false;

  SecuritySettings _securitySettings = SecuritySettingsService.cached;
  StreamSubscription<SecuritySettings>? _securitySub;

  double get _activeMaxRadius => _securitySettings.schoolRadiusMeters;
  double get _activeMaxAccuracy => _securitySettings.maxGpsAccuracyMeters;
  bool get _isBlockedMockLocation =>
      _securitySettings.blockMockLocation && _isMockLocation;
  bool get _isInRadius => _gpsReady && _distanceToSchool <= _activeMaxRadius;
  bool get _isAccuracyValid => _gpsReady && _gpsAccuracy <= _activeMaxAccuracy;
  bool get _isLocationFullyValid =>
      _gpsReady &&
      !_gpsServiceDisabled &&
      !_gpsPermissionDenied &&
      !_isBlockedMockLocation &&
      _isInRadius &&
      _isAccuracyValid;
  bool get _isCameraReady =>
      _cameraController != null &&
      _cameraController!.value.isInitialized &&
      !_isInitializingCamera &&
      !_cameraUnavailable &&
      !_cameraPermissionDenied;

  bool get _isAllRequirementsMet {
    if (!_isLocationFullyValid) return false;
    if (!widget.isTeacher) {
      if (!_hasActiveSession || _alreadyCheckedInActiveSession) return false;
    }
    return _isCameraReady;
  }

  bool get _isHardLocationError =>
      _isBlockedMockLocation || (_gpsReady && !_isInRadius);

  String get _displayClass {
    final String c = _studentClass.trim();
    if (c.isEmpty || c == '-') return 'SMA Negeri 2 Tondano';
    return c.toLowerCase().startsWith('kelas ') ? c : 'Kelas $c';
  }

  String get _displayStudentName {
    if (_studentName.trim().isNotEmpty) return _studentName.trim();
    final String emailPrefix =
        FirebaseAuth.instance.currentUser?.email?.split('@').first.trim() ?? '';
    if (emailPrefix.isNotEmpty) {
      return emailPrefix[0].toUpperCase() + emailPrefix.substring(1);
    }
    return widget.isTeacher ? 'Guru Pengampu' : 'Siswa';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _selectedLensDirection =
        widget.isTeacher ? CameraLensDirection.back : CameraLensDirection.front;

    _studentClass = (widget.className ?? '').trim();
    _liveSessionId = (widget.sessionId ?? '').trim();
    _liveSubject = (widget.subjectName ?? widget.subject ?? '').trim();
    _liveTeacher = (widget.teacherName ?? '').trim();
    _liveRoom = (widget.room ?? '').trim();
    _liveTime = (widget.scheduleTime ?? widget.sessionTime ?? '').trim();
    _hasActiveSession = widget.isTeacher || _liveSessionId.isNotEmpty;

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));
      });
    });

    _securitySub = SecuritySettingsService.watchSettings().listen((settings) {
      if (!mounted) return;
      final bool coordsChanged = settings.schoolLat != _securitySettings.schoolLat ||
          settings.schoolLng != _securitySettings.schoolLng;
      setState(() => _securitySettings = settings);
      if (coordsChanged && _lastPosition != null) {
        _applyPositionUpdate(_lastPosition!);
      }
    });

    // Default tantangan senyum agar tetap lancar pada perangkat yang tidak mendukung stream kamera YUV
    _livenessChallenge = _LivenessChallenge.smile;

    _initializeCamera();
    _startGpsMonitoring();
    if (!widget.isTeacher) {
      _startStudentFirestoreListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disposeCameraController();
    } else if (state == AppLifecycleState.resumed) {
      if (!_isSubmitting && _capturedPhotoBytes == null) {
        _initializeCamera();
      }
      _refreshGpsLocation(silent: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _securitySub?.cancel();
    _gpsStreamSub?.cancel();
    _userSub?.cancel();
    _specificSessionSub?.cancel();
    _sessionsSub?.cancel();
    _attendanceSub?.cancel();
    final FaceDetector? liveDetector = _liveFaceDetector;
    _liveFaceDetector = null;
    liveDetector?.close();
    final CameraController? controller = _cameraController;
    _cameraController = null;
    controller?.dispose();
    super.dispose();
  }

  // ==================== FORMATTER ANGKA & WAKTU ====================

  String _formatWitaClock(DateTime wita) {
    final String hh = wita.hour.toString().padLeft(2, '0');
    final String mm = wita.minute.toString().padLeft(2, '0');
    final String ss = wita.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss WITA';
  }

  /// Memformat jarak: `< 1000 m` menjadi `42 m`; `>= 1000 m` menjadi `km`
  /// dengan pemisah ribuan titik dan 1 desimal koma (mis. `1,4 km`, `11.938,5 km`).
  String _formatDistance(double meters) {
    if (meters.isNaN || meters.isInfinite || meters < 0) return '-';
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    final double km = meters / 1000.0;
    final List<String> parts = km.toStringAsFixed(1).split('.');
    final String intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );
    final String decPart = parts.length > 1 ? parts[1] : '0';
    return '$intPart,$decPart km';
  }

  String _formatDateKey(DateTime dt) {
    return '${dt.year.toString().padLeft(4, '0')}-'
        '${dt.month.toString().padLeft(2, '0')}-'
        '${dt.day.toString().padLeft(2, '0')}';
  }

  bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  // ==================== MANAJEMEN KAMERA ====================

  Future<void> _stopLivenessStream() async {
    final CameraController? ctrl = _cameraController;
    if (ctrl != null && _isStreamingLiveness) {
      _isStreamingLiveness = false;
      try {
        if (ctrl.value.isStreamingImages) {
          await ctrl.stopImageStream();
        }
      } catch (_) {}
    } else {
      _isStreamingLiveness = false;
    }
  }

  void _resetLivenessChallenge({bool toggleMode = false}) {
    if (!mounted) return;
    setState(() {
      if (toggleMode) {
        _livenessChallenge = _livenessChallenge == _LivenessChallenge.smile
            ? _LivenessChallenge.blink
            : _LivenessChallenge.smile;
      } else {
        _livenessChallenge = Random().nextBool()
            ? _LivenessChallenge.smile
            : _LivenessChallenge.blink;
      }
      _isLivenessPassed = false;
      _sawEyesOpen = false;
      _sawEyesClosed = false;
    });
    if (_activeCameraDescription != null &&
        _cameraController != null &&
        _cameraController!.value.isInitialized) {
      _startLivenessStream(_activeCameraDescription!);
    }
  }

  InputImage? _buildInputImageFromCameraImage(
    CameraImage image,
    CameraDescription camera,
  ) {
    final InputImageRotation? rotation =
        InputImageRotationValue.fromRawValue(camera.sensorOrientation);
    if (rotation == null) return null;

    final InputImageFormat? format =
        InputImageFormatValue.fromRawValue(image.format.raw as int);
    if (format == null) return null;

    final Uint8List bytes;
    if (image.planes.length == 1) {
      bytes = image.planes.first.bytes;
    } else {
      final WriteBuffer allBytes = WriteBuffer();
      for (final Plane plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      bytes = allBytes.done().buffer.asUint8List();
    }

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  Future<void> _startLivenessStream(CameraDescription camera) async {
    if (kIsWeb ||
        widget.isTeacher ||
        !_securitySettings.requireLivenessCheck ||
        _isLivenessPassed ||
        _isStreamingLiveness ||
        _capturedPhotoBytes != null) {
      return;
    }
    final CameraController? ctrl = _cameraController;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    _liveFaceDetector ??= FaceDetector(
      options: FaceDetectorOptions(
        enableContours: false,
        enableClassification: true,
        minFaceSize: 0.15,
        performanceMode: FaceDetectorMode.fast,
      ),
    );

    try {
      _isStreamingLiveness = true;
      await ctrl.startImageStream((CameraImage image) async {
        if (!mounted ||
            !_isStreamingLiveness ||
            _isLivenessPassed ||
            _isProcessingLivenessFrame) {
          return;
        }
        final DateTime now = DateTime.now();
        if (now.difference(_lastLivenessFrameAt).inMilliseconds < 320) return;
        _lastLivenessFrameAt = now;
        _isProcessingLivenessFrame = true;

        try {
          final InputImage? inputImage =
              _buildInputImageFromCameraImage(image, camera);
          if (inputImage == null || _liveFaceDetector == null) return;

          final List<Face> faces =
              await _liveFaceDetector!.processImage(inputImage);
          _hasProcessedLiveLivenessFrame = true;
          if (!mounted || faces.length != 1) return;

          final Face face = faces.first;
          final double yaw = face.headEulerAngleY?.abs() ?? 0.0;
          final double roll = face.headEulerAngleZ?.abs() ?? 0.0;
          if (yaw > 42.0 || roll > 40.0) return;

          bool passed = false;
          if (_livenessChallenge == _LivenessChallenge.smile) {
            final double smileProb = face.smilingProbability ?? 0.0;
            if (smileProb >= 0.40) {
              passed = true;
            }
          } else {
            final double? leftEye = face.leftEyeOpenProbability;
            final double? rightEye = face.rightEyeOpenProbability;
            if (leftEye != null && rightEye != null) {
              if (!_sawEyesOpen && leftEye >= 0.55 && rightEye >= 0.55) {
                _sawEyesOpen = true;
              } else if (_sawEyesOpen &&
                  !_sawEyesClosed &&
                  leftEye <= 0.30 &&
                  rightEye <= 0.30) {
                _sawEyesClosed = true;
              } else if (_sawEyesClosed &&
                  leftEye >= 0.50 &&
                  rightEye >= 0.50) {
                passed = true;
              }
            }
          }

          if (passed && mounted) {
            HapticFeedback.lightImpact();
            setState(() => _isLivenessPassed = true);
            await _stopLivenessStream();
          }
        } catch (_) {
          // Abaikan frame yang gagal diproses tanpa mengganggu preview
        } finally {
          _isProcessingLivenessFrame = false;
        }
      });
    } catch (_) {
      // Jika perangkat tidak mendukung image stream, validasi liveness tetap berjalan saat jepret
      _isStreamingLiveness = false;
    }
  }

  Future<void> _disposeCameraController() async {
    await _stopLivenessStream();
    final CameraController? old = _cameraController;
    _cameraController = null;
    if (old != null) {
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  Future<void> _initializeCamera({CameraLensDirection? forceDirection}) async {
    // Pada platform web, kamera juga didukung, sehingga tidak perlu kita blokir di sini.
    // Dulu diblokir dengan DeviceBindingService.isMobilePlatform, sekarang dibuka untuk web.

    if (mounted) {
      setState(() {
        _isInitializingCamera = true;
        _cameraUnavailable = false;
        _cameraPermissionDenied = false;
        _cameraErrorText = null;
      });
    }

    try {
      final CameraLensDirection targetDirection =
          forceDirection ?? _selectedLensDirection;
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (!mounted) return;
      if (_cameras.isEmpty) {
        setState(() {
          _isInitializingCamera = false;
          _cameraUnavailable = true;
          _cameraErrorText = kIsWeb
              ? 'Webcam tidak terdeteksi pada peramban. Pastikan perangkat memiliki kamera dan izin kamera Chrome diaktifkan.'
              : 'Tidak ditemukan kamera pada perangkat ini.';
        });
        return;
      }

      final CameraDescription selectedCamera = _cameras.firstWhere(
        (CameraDescription c) => c.lensDirection == targetDirection,
        orElse: () => _cameras.first,
      );

      await _disposeCameraController();
      if (!mounted) return;

      final CameraController controller = CameraController(
        selectedCamera,
        widget.isTeacher ? ResolutionPreset.high : ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: kIsWeb
            ? null
            : (defaultTargetPlatform == TargetPlatform.iOS
                ? ImageFormatGroup.bgra8888
                : ImageFormatGroup.nv21),
      );

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      // Pastikan tingkat zoom kamera native selalu direset ke sudut pandang alami (1.0x / terlebar)
      if (!kIsWeb) {
        try {
          final double minZoom = await controller.getMinZoomLevel();
          final double maxZoom = await controller.getMaxZoomLevel();
          final double naturalZoom =
              1.0.clamp(minZoom, maxZoom < minZoom ? minZoom : maxZoom);
          await controller.setZoomLevel(naturalZoom);
        } catch (_) {}
      }

      setState(() {
        _cameraController = controller;
        _activeCameraDescription = selectedCamera;
        _selectedLensDirection = selectedCamera.lensDirection;
        _isInitializingCamera = false;
        _cameraUnavailable = false;
        _cameraPermissionDenied = false;
        _cameraErrorText = null;
      });

      if (!kIsWeb && !widget.isTeacher && _securitySettings.requireLivenessCheck) {
        _startLivenessStream(selectedCamera);
      }
    } on CameraException catch (e) {
      if (!mounted) return;
      final String codeLower = e.code.toLowerCase();
      final bool isDenied = codeLower.contains('access') ||
          codeLower.contains('denied') ||
          codeLower.contains('permission');
      setState(() {
        _isInitializingCamera = false;
        _cameraPermissionDenied = isDenied;
        _cameraUnavailable = !isDenied;
        _cameraErrorText = isDenied
            ? (kIsWeb
                ? 'Izin kamera Chrome ditolak. Klik ikon gembok/kamera pada bilah alamat peramban untuk mengizinkan kamera lalu coba lagi.'
                : 'Izin kamera belum diberikan. Aktifkan izin kamera pada pengaturan perangkat lalu coba lagi.')
            : (kIsWeb
                ? 'Webcam gagal dibuka. Pastikan kamera tidak sedang digunakan tab atau aplikasi lain.'
                : 'Gagal membuka kamera depan. Pastikan tidak sedang dipakai aplikasi lain.');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _cameraUnavailable = true;
        _cameraErrorText = kIsWeb
            ? 'Kamera peramban belum dapat diakses. Aktifkan izin kamera pada bilah alamat Chrome lalu muat ulang.'
            : 'Kamera belum dapat diakses. Periksa izin perangkat lalu coba lagi.';
      });
    }
  }

  Future<void> _switchTeacherCamera() async {
    if (!widget.isTeacher ||
        _cameras.length < 2 ||
        _isSubmitting ||
        _isCapturingPhoto) {
      return;
    }
    final CameraLensDirection nextDirection =
        _selectedLensDirection == CameraLensDirection.back
            ? CameraLensDirection.front
            : CameraLensDirection.back;
    setState(() {
      _capturedPhotoBytes = null;
      _capturedPhotoPath = '';
    });
    await _initializeCamera(forceDirection: nextDirection);
  }

  // ==================== PEMANTAUAN GPS REAL-TIME ====================

  void _applyPositionUpdate(Position position) {
    final double distance = Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      _activeSchoolLat,
      _activeSchoolLng,
    );
    bool mocked = false;
    if (!kIsWeb) {
      try {
        mocked = position.isMocked;
      } catch (_) {
        mocked = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _lastPosition = position;
      _gpsReady = true;
      _gpsServiceDisabled = false;
      _gpsPermissionDenied = false;
      _isMockLocation = mocked;
      _distanceToSchool = distance;
      _gpsAccuracy = position.accuracy;
      _isRefreshingGps = false;
    });
  }

  Future<void> _startGpsMonitoring() async {
    await _refreshGpsLocation(silent: false);
    await _attachGpsStreamIfAllowed();
  }

  Future<void> _attachGpsStreamIfAllowed() async {
    // Di Web tetap izinkan GPS, sehingga pembatasan isMobilePlatform dihapus
    if (_gpsServiceDisabled || _gpsPermissionDenied) return;

    await _gpsStreamSub?.cancel();
    _gpsStreamSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 2,
      ),
    ).listen(
      _applyPositionUpdate,
      onError: (_) {},
    );
  }

  Future<void> _refreshGpsLocation({bool silent = false}) async {
    if (_isRefreshingGps) return;
    if (!silent && mounted) {
      setState(() => _isRefreshingGps = true);
    }

    try {
      try {
        final SecuritySettings latestSettings =
            await SecuritySettingsService.fetchSettings(
          timeout: const Duration(seconds: 3),
        );
        if (mounted) _securitySettings = latestSettings;
      } catch (_) {}

      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        await _gpsStreamSub?.cancel();
        _gpsStreamSub = null;
        if (mounted) {
          setState(() {
            _gpsReady = false;
            _gpsServiceDisabled = true;
            _gpsPermissionDenied = false;
            _isMockLocation = false;
            _isRefreshingGps = false;
          });
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        await _gpsStreamSub?.cancel();
        _gpsStreamSub = null;
        if (mounted) {
          setState(() {
            _gpsReady = false;
            _gpsServiceDisabled = false;
            _gpsPermissionDenied = true;
            _isMockLocation = false;
            _isRefreshingGps = false;
          });
        }
        return;
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(const Duration(seconds: 12));

      _applyPositionUpdate(position);
      if (_gpsStreamSub == null) {
        await _attachGpsStreamIfAllowed();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isRefreshingGps = false);
      }
    }
  }

  // ==================== PEMANTAUAN SESI AKTIF REAL-TIME ====================

  bool _isSessionDocFromToday(Map<String, dynamic> data) {
    final DateTime now = DateTime.now();
    final String todayKey = _formatDateKey(now);
    final String docKey = (data['tanggalKey'] ?? '').toString().trim();
    if (docKey.isNotEmpty) return docKey == todayKey;

    final dynamic ts = data['openedAt'] ??
        data['waktu_buka'] ??
        data['created_at'] ??
        data['closedAt'] ??
        data['closed_at'];
    if (ts is Timestamp) return _isSameCalendarDay(ts.toDate(), now);
    if (ts is DateTime) return _isSameCalendarDay(ts, now);
    return _isSessionDocLive(data);
  }

  bool _isSessionDocLive(Map<String, dynamic> data) {
    if (data['isActive'] == true) return true;
    if (data['isActive'] == false) return false;
    final String sesiSt =
        (data['status_sesi'] ?? '').toString().toLowerCase().trim();
    final String st = (data['status'] ?? '').toString().toLowerCase().trim();
    return sesiSt == 'aktif' || st == 'aktif' || st == 'dibuka';
  }

  String _formatSessionTimeRange(Map<String, dynamic> data) {
    final String start =
        (data['jamMulai'] ?? data['jam_mulai'] ?? data['waktu_mulai'] ?? '')
            .toString()
            .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
            .trim();
    final String end = (data['jamSelesai'] ??
            data['jam_selesai'] ??
            data['waktu_tutup'] ??
            data['jam_tutup'] ??
            data['waktu_selesai'] ??
            '')
        .toString()
        .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
        .trim();
    if (start.isNotEmpty && end.isNotEmpty) {
      return '$start–$end WITA';
    }
    return (data['waktu'] ?? '').toString().trim();
  }

  void _startStudentFirestoreListeners() {
    final User? user = FirebaseAuth.instance.currentUser;
    final String uid = user?.uid ?? '';
    if (uid.isEmpty) return;

    final FirebaseFirestore db = FirebaseFirestore.instance;

    _userSub = db.collection('users').doc(uid).snapshots().listen(
      (DocumentSnapshot<Map<String, dynamic>> snap) {
        final Map<String, dynamic>? data = snap.data();
        if (data == null || !mounted) return;
        final String dbKelas =
            (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                .toString()
                .trim();
        final String dbNama =
            (data['nama_lengkap'] ?? data['nama'] ?? '').toString().trim();
        final String dbNisn =
            (data['nisn_nip'] ?? data['nis_nip'] ?? data['nisn'] ?? '')
                .toString()
                .trim();
        if (dbKelas.isNotEmpty && dbKelas != '-') _studentClass = dbKelas;
        if (dbNama.isNotEmpty) _studentName = dbNama;
        if (dbNisn.isNotEmpty) _studentNisn = dbNisn;
        _recomputeLiveSessionState();
      },
      onError: (_) {},
    );

    final String explicitSessionId = (widget.sessionId ?? '').trim();
    if (explicitSessionId.isNotEmpty) {
      // Pantau langsung dokumen sesi spesifik secara real-time tanpa menebak sesi lain
      _specificSessionSub =
          db.collection('sessions').doc(explicitSessionId).snapshots().listen(
        (DocumentSnapshot<Map<String, dynamic>> snap) {
          _latestSpecificSessionDoc = snap;
          _hasReceivedSessionsSnapshot = true;
          _recomputeLiveSessionState();
        },
        onError: (_) {},
      );
    } else {
      // Fallback pencarian sesi aktif kelas (mis. saat dibuka dari notifikasi FCM)
      _sessionsSub = db.collection('sessions').snapshots().listen(
        (QuerySnapshot<Map<String, dynamic>> snap) {
          _latestSessionDocs = snap.docs;
          _hasReceivedSessionsSnapshot = true;
          _recomputeLiveSessionState();
        },
        onError: (_) {},
      );
    }

    _attendanceSub = db
        .collection('attendance_records')
        .where('siswa_id', isEqualTo: uid)
        .snapshots()
        .listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        _latestAttendanceDocs = snap.docs;
        _recomputeLiveSessionState();
      },
      onError: (_) {},
    );
  }

  void _recomputeLiveSessionState() {
    if (!mounted || widget.isTeacher) return;

    final String normStudentClass = ClassService.normalizeClassName(
      _studentClass,
    );
    final String explicitSessionId = (widget.sessionId ?? '').trim();

    bool nextHasActive = _hasActiveSession;
    bool nextExplicitClosed = _wasExplicitSessionClosed;
    String nextSessionId = _liveSessionId;
    String nextSubject = _liveSubject;
    String nextTeacher = _liveTeacher;
    String nextRoom = _liveRoom;
    String nextTime = _liveTime;
    int nextPertemuan = _livePertemuanKe;

    if (explicitSessionId.isNotEmpty) {
      if (_hasReceivedSessionsSnapshot) {
        final Map<String, dynamic>? data = _latestSpecificSessionDoc?.data();
        final bool isStillLive = _latestSpecificSessionDoc != null &&
            _latestSpecificSessionDoc!.exists &&
            data != null &&
            _isSessionDocFromToday(data) &&
            _isSessionDocLive(data);

        if (isStillLive) {
          nextHasActive = true;
          nextExplicitClosed = false;
          nextSessionId = explicitSessionId;
          nextSubject = (data['mataPelajaran'] ??
                  data['mapel'] ??
                  data['mata_pelajaran'] ??
                  _liveSubject)
              .toString()
              .trim();
          nextTeacher = (data['guruName'] ??
                  data['nama_guru'] ??
                  data['guru'] ??
                  data['guru_nama'] ??
                  _liveTeacher)
              .toString()
              .trim();
          final String rawRoom =
              (data['ruang'] ?? data['ruangan'] ?? _liveRoom).toString().trim();
          nextRoom = rawRoom.isNotEmpty
              ? ScheduleFormatHelper.formatCleanRoomName(
                  rawRoom,
                  fallbackKelas: _studentClass,
                )
              : _liveRoom;
          final String formattedRange = _formatSessionTimeRange(data);
          if (formattedRange.isNotEmpty) {
            nextTime = formattedRange;
          }
          nextPertemuan = int.tryParse(
                (data['pertemuanKe'] ?? data['pertemuan_ke'] ?? '').toString(),
              ) ??
              1;
        } else {
          // Sesi spesifik yang dipilih siswa sudah ditutup oleh Guru
          nextHasActive = false;
          nextExplicitClosed = true;
          nextSessionId = explicitSessionId;
        }
      }
    } else {
      QueryDocumentSnapshot<Map<String, dynamic>>? matchedDoc;
      if (_hasReceivedSessionsSnapshot) {
        for (final doc in _latestSessionDocs) {
          final Map<String, dynamic> data = doc.data();
          if (!_isSessionDocFromToday(data) || !_isSessionDocLive(data)) {
            continue;
          }
          final String docClassNorm = ClassService.normalizeClassName(
            (data['kelas'] ?? '').toString(),
          );
          final bool matchesClass =
              normStudentClass.isNotEmpty && docClassNorm == normStudentClass;
          if (matchesClass) {
            matchedDoc = doc;
            break;
          }
        }
      }

      if (matchedDoc != null) {
        final Map<String, dynamic> data = matchedDoc.data();
        nextHasActive = true;
        nextExplicitClosed = false;
        nextSessionId = matchedDoc.id;
        nextSubject = (data['mataPelajaran'] ??
                data['mapel'] ??
                data['mata_pelajaran'] ??
                _liveSubject)
            .toString()
            .trim();
        nextTeacher = (data['guruName'] ??
                data['nama_guru'] ??
                data['guru'] ??
                data['guru_nama'] ??
                _liveTeacher)
            .toString()
            .trim();
        final String rawRoom =
            (data['ruang'] ?? data['ruangan'] ?? data['kelas'] ?? _studentClass)
                .toString()
                .trim();
        nextRoom = ScheduleFormatHelper.formatCleanRoomName(
          rawRoom,
          fallbackKelas: _studentClass,
        );
        nextTime = _formatSessionTimeRange(data);
        nextPertemuan = int.tryParse(
              (data['pertemuanKe'] ?? data['pertemuan_ke'] ?? '').toString(),
            ) ??
            1;
      } else if (_hasReceivedSessionsSnapshot) {
        nextHasActive = false;
        nextExplicitClosed = false;
        nextSessionId = '';
        nextRoom = '';
      }
    }

    bool alreadyCheckedIn = false;
    if (nextSessionId.isNotEmpty) {
      final DateTime now = DateTime.now();
      final String todayKey = _formatDateKey(now);
      for (final doc in _latestAttendanceDocs) {
        final Map<String, dynamic> rec = doc.data();
        final String status = (rec['status'] ?? rec['jenis'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        if (status != 'hadir') continue;

        final String recSessionId =
            (rec['sessionId'] ?? rec['session_id'] ?? '').toString().trim();
        if (recSessionId == nextSessionId) {
          alreadyCheckedIn = true;
          break;
        }

        // Jika sesi eksplisit dipilih dan catatan memiliki sessionId berbeda, jangan cocokkan
        if (explicitSessionId.isNotEmpty && recSessionId.isNotEmpty) {
          continue;
        }

        final String recDateKey = (rec['tanggalKey'] ?? '').toString().trim();
        final dynamic rawTime =
            rec['waktu_absen'] ?? rec['createdAt'] ?? rec['created_at'];
        final bool isTodayRec = recDateKey == todayKey ||
            (rawTime is Timestamp && _isSameCalendarDay(rawTime.toDate(), now));
        final String recMapel = (rec['mataPelajaran'] ??
                rec['mapel'] ??
                rec['mata_pelajaran'] ??
                '')
            .toString()
            .trim()
            .toLowerCase();
        if (isTodayRec &&
            nextSubject.isNotEmpty &&
            recMapel == nextSubject.toLowerCase()) {
          alreadyCheckedIn = true;
          break;
        }
      }
    }

    setState(() {
      _hasActiveSession = nextHasActive;
      _wasExplicitSessionClosed = nextExplicitClosed;
      _alreadyCheckedInActiveSession = alreadyCheckedIn;
      _liveSessionId = nextSessionId;
      _liveSubject = nextSubject;
      _liveTeacher = nextTeacher;
      _liveRoom = nextRoom;
      _liveTime = nextTime;
      _livePertemuanKe = nextPertemuan;
    });
  }

  // ==================== LANGKAH 1: JEPRET FOTO ====================

  Future<void> _capturePhotoForReview() async {
    if (!_isAllRequirementsMet || _isCapturingPhoto || _isSubmitting) return;
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isCapturingPhoto = true);

    try {
      // Hentikan live liveness stream terlebih dahulu dan beri jeda singkat agar takePicture() stabil di semua HP Android
      final bool wasStreaming =
          _isStreamingLiveness || _cameraController!.value.isStreamingImages;
      await _stopLivenessStream();
      if (wasStreaming) {
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }
      if (!mounted ||
          _cameraController == null ||
          !_cameraController!.value.isInitialized) {
        if (mounted) setState(() => _isCapturingPhoto = false);
        return;
      }

      XFile photo;
      try {
        photo = await _cameraController!.takePicture();
      } catch (_) {
        await _stopLivenessStream();
        await Future<void>.delayed(const Duration(milliseconds: 220));
        if (!mounted ||
            _cameraController == null ||
            !_cameraController!.value.isInitialized) {
          if (mounted) setState(() => _isCapturingPhoto = false);
          return;
        }
        photo = await _cameraController!.takePicture();
      }

      final Uint8List bytes = await photo.readAsBytes();
      if (!mounted) return;

      // DETEKSI WAJAH & ACTIVE LIVENESS VERIFICATION (AI ML KIT — dengan fallback aman bila model ML Kit offline/tidak tersedia)
      final bool shouldVerifyFace = !kIsWeb && !widget.isTeacher;
      bool faceVerifiedByAi = false;
      bool livenessConfirmed = _isLivenessPassed;
      if (shouldVerifyFace) {
        List<Face>? detectedFaces;
        try {
          final InputImage inputImage = InputImage.fromFilePath(photo.path);
          final FaceDetector faceDetector = FaceDetector(
            options: FaceDetectorOptions(
              enableContours: false,
              enableClassification: true,
              minFaceSize: 0.12,
              performanceMode: FaceDetectorMode.accurate,
            ),
          );
          try {
            detectedFaces = await faceDetector.processImage(inputImage);
          } finally {
            await faceDetector.close();
          }
        } catch (_) {
          // Jika ML Kit belum siap (mis. perangkat tanpa Play Services/model belum terunduh),
          // tetap lanjutkan ke pratinjau agar tombol Kirim Presensi tetap dapat digunakan.
          detectedFaces = null;
        }

        if (!mounted) return;
        if (detectedFaces != null) {
          if (detectedFaces.isEmpty) {
            setState(() => _isCapturingPhoto = false);
            _showToast(
              'Wajah tidak terdeteksi. Pastikan pencahayaan cukup dan wajah menghadap kamera.',
            );
            if (_activeCameraDescription != null) {
              _startLivenessStream(_activeCameraDescription!);
            }
            return;
          }

          if (detectedFaces.length > 1) {
            setState(() => _isCapturingPhoto = false);
            _showToast(
              'Terdeteksi lebih dari satu wajah. Pastikan hanya wajah Anda yang terlihat.',
            );
            if (_activeCameraDescription != null) {
              _startLivenessStream(_activeCameraDescription!);
            }
            return;
          }

          final Face primaryFace = detectedFaces.first;
          final double yaw = primaryFace.headEulerAngleY?.abs() ?? 0.0;
          final double roll = primaryFace.headEulerAngleZ?.abs() ?? 0.0;
          if (yaw > 42.0 || roll > 40.0) {
            setState(() => _isCapturingPhoto = false);
            _showToast(
              'Posisi wajah terlalu miring. Hadapkan wajah lurus ke arah kamera.',
            );
            if (_activeCameraDescription != null) {
              _startLivenessStream(_activeCameraDescription!);
            }
            return;
          }

          faceVerifiedByAi = true;

          // Validasi Active Liveness (Kedip / Senyum) bila diaktifkan oleh Admin
          if (_securitySettings.requireLivenessCheck && !livenessConfirmed) {
            final double smileProb = primaryFace.smilingProbability ?? 0.0;
            final double leftEye = primaryFace.leftEyeOpenProbability ?? 0.6;
            final double rightEye = primaryFace.rightEyeOpenProbability ?? 0.6;
            if (_livenessChallenge == _LivenessChallenge.smile &&
                smileProb >= 0.35) {
              livenessConfirmed = true;
            } else if (_livenessChallenge == _LivenessChallenge.blink &&
                !_hasProcessedLiveLivenessFrame &&
                (smileProb >= 0.35 || (leftEye >= 0.45 && rightEye >= 0.45))) {
              // Fallback aman bila perangkat tidak mendukung image stream YUV untuk deteksi kedip live
              livenessConfirmed = true;
            } else {
              setState(() => _isCapturingPhoto = false);
              _showToast(
                _livenessChallenge == _LivenessChallenge.smile
                    ? 'Tantangan Liveness: Silakan tersenyum sedikit ke arah kamera lalu tekan Ambil Foto lagi.'
                    : 'Tantangan Liveness: Kedipkan mata 1x hingga indikator hijau aktif, atau ganti ke tantangan senyum.',
                bgColor: _amberWarn,
              );
              if (_activeCameraDescription != null) {
                _startLivenessStream(_activeCameraDescription!);
              }
              return;
            }
          }
        }
      }

      final DateTime captureTimeWita =
          DateTime.now().toUtc().add(const Duration(hours: 8));
      setState(() {
        _capturedPhotoBytes = bytes;
        _capturedPhotoPath = photo.path;
        _capturedTimeWita = _formatWitaClock(captureTimeWita);
        _capturedDistanceMeters = _distanceToSchool;
        _isFaceVerifiedByAi = faceVerifiedByAi;
        _isLivenessPassed = livenessConfirmed;
        _isCapturingPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isCapturingPhoto = false);
      _showToast('Gagal mengambil foto. Silakan coba kembali.');
      if (_activeCameraDescription != null &&
          !kIsWeb &&
          !widget.isTeacher &&
          _securitySettings.requireLivenessCheck) {
        _startLivenessStream(_activeCameraDescription!);
      }
    }
  }

  void _retakePhoto() {
    if (_isSubmitting) return;
    HapticFeedback.selectionClick();
    setState(() {
      _capturedPhotoBytes = null;
      _capturedPhotoPath = '';
      _capturedTimeWita = '';
      _isFaceVerifiedByAi = false;
      _isLivenessPassed = false;
      _sawEyesOpen = false;
      _sawEyesClosed = false;
    });
    if (!_isCameraReady) {
      _initializeCamera();
    } else if (_activeCameraDescription != null &&
        !kIsWeb &&
        !widget.isTeacher &&
        _securitySettings.requireLivenessCheck) {
      _startLivenessStream(_activeCameraDescription!);
    }
  }

  Future<void> _openEmergencyQrFallback() async {
    if (widget.isTeacher) return;
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null || !mounted) return;

    // Lepaskan kamera selfie terlebih dahulu agar MobileScanner tidak bentrok
    // mengakses perangkat keras kamera (terutama di Android & Chrome Web).
    await _disposeCameraController();
    if (!mounted) return;

    final bool? recorded = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => StudentQrPresenceScreen(
          studentUid: user.uid,
          studentName: _displayStudentName,
          studentNisn: _studentNisn,
          studentClass: _displayClass,
        ),
      ),
    );
    if (!mounted) return;
    if (recorded == true) {
      Navigator.of(context).pop(true);
      return;
    }
    await _initializeCamera();
  }

  // ==================== LANGKAH 2: DEFENSE-IN-DEPTH & KIRIM ====================

  void _showToast(String message, {Color bgColor = _dangerRed}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: bgColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  /// Mengompresi bukti foto selfie menjadi base64 ringkas agar aman disimpan di
  /// Firestore (batas 1 MiB/dokumen) dan selalu tampil di Detail Riwayat Guru/Admin.
  Future<String?> _encodeCompactSelfieBase64(Uint8List rawBytes) async {
    if (rawBytes.isEmpty) return null;
    // Foto JPEG standar kamera (<= 240 KB) langsung aman disimpan tanpa konversi ke PNG
    if (rawBytes.length <= 240 * 1024) {
      return base64Encode(rawBytes);
    }
    try {
      for (final int width in const <int>[360, 280, 200, 160]) {
        final ui.Codec codec = await ui.instantiateImageCodec(
          rawBytes,
          targetWidth: width,
        );
        final ui.FrameInfo frame = await codec.getNextFrame();
        final ByteData? pngData = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        frame.image.dispose();
        codec.dispose();
        if (pngData != null && pngData.lengthInBytes <= 260 * 1024) {
          return base64Encode(pngData.buffer.asUint8List());
        }
      }
    } catch (_) {}
    // Fallback aman bila kompresi gagal tetapi berkas mentah masih aman di bawah batas Firestore
    if (rawBytes.length <= 450 * 1024) {
      return base64Encode(rawBytes);
    }
    return null;
  }

  Future<void> _submitCapturedAttendance() async {
    if (_isSubmitting || _capturedPhotoBytes == null) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);

    try {
      // 1. DEFENSE-IN-DEPTH: Validasi ulang konfigurasi & koordinat GPS terbaru
      try {
        final SecuritySettings latestSec =
            await SecuritySettingsService.fetchSettings(
          timeout: const Duration(seconds: 3),
        );
        if (mounted) _securitySettings = latestSec;
      } catch (_) {}

      Position freshPosition;
      try {
        freshPosition = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        ).timeout(const Duration(seconds: 10));
      } catch (_) {
        if (_lastPosition == null) {
          if (mounted) setState(() => _isSubmitting = false);
          _showToast(
            'Koordinat GPS terbaru belum terbaca. Perbarui lokasi lalu kirim ulang.',
          );
          return;
        }
        freshPosition = _lastPosition!;
      }

      _applyPositionUpdate(freshPosition);

      final double freshDistance = Geolocator.distanceBetween(
        freshPosition.latitude,
        freshPosition.longitude,
        _activeSchoolLat,
        _activeSchoolLng,
      );

      // Pada web, lewati pengecekan isMocked secara eksplisit agar kompatibel di Chrome Web
      bool isMocked = false;
      if (!kIsWeb) {
        try {
          isMocked = freshPosition.isMocked;
        } catch (_) {
          isMocked = false;
        }
      }

      if (_securitySettings.blockMockLocation && isMocked) {
        if (mounted) setState(() => _isSubmitting = false);
        _showToast('Lokasi palsu (Fake GPS) terdeteksi. Pengiriman diblokir.');
        return;
      }
      if (freshDistance > _activeMaxRadius) {
        if (mounted) setState(() => _isSubmitting = false);
        _showToast(
          'Di luar area sekolah (${_formatDistance(freshDistance)} • Maks ${_formatDistance(_activeMaxRadius)}).',
        );
        return;
      }
      if (freshPosition.accuracy > _activeMaxAccuracy) {
        if (mounted) setState(() => _isSubmitting = false);
        _showToast(
          'Akurasi GPS belum memenuhi syarat (${freshPosition.accuracy.round()} m • Maks ${_activeMaxAccuracy.round()} m).',
          bgColor: _amberWarn,
        );
        return;
      }

      final bool isOnline = await checkInternetReachable();
      final User? user = FirebaseAuth.instance.currentUser;
      final String targetSessionId = _liveSessionId.trim();

      // 2. DEFENSE-IN-DEPTH: Pastikan sesi guru masih aktif & belum presensi ganda
      Map<String, dynamic>? liveSessionSnapshotData;
      if (!widget.isTeacher) {
        if (!_hasActiveSession || targetSessionId.isEmpty) {
          if (mounted) setState(() => _isSubmitting = false);
          _showToast(
            _wasExplicitSessionClosed
                ? 'Sesi presensi telah ditutup oleh Guru.'
                : 'Belum ada sesi presensi aktif dari Guru.',
          );
          return;
        }
        if (isOnline && user != null) {
          try {
            final DocumentSnapshot<Map<String, dynamic>> liveSessionDoc =
                await FirebaseFirestore.instance
                    .collection('sessions')
                    .doc(targetSessionId)
                    .get()
                    .timeout(const Duration(seconds: 5));
            final Map<String, dynamic>? liveData = liveSessionDoc.data();
            liveSessionSnapshotData = liveData;
            final bool stillOpen = liveData != null &&
                _isSessionDocFromToday(liveData) &&
                _isSessionDocLive(liveData);
            if (!stillOpen) {
              if (mounted) {
                setState(() {
                  _hasActiveSession = false;
                  _wasExplicitSessionClosed = true;
                  _isSubmitting = false;
                });
              }
              _showToast('Sesi presensi telah ditutup oleh Guru.');
              return;
            }

            final DocumentSnapshot<Map<String, dynamic>> existingRecord =
                await FirebaseFirestore.instance
                    .collection('attendance_records')
                    .doc('hadir_${targetSessionId}_${user.uid}')
                    .get()
                    .timeout(const Duration(seconds: 5));
            if (existingRecord.exists) {
              if (mounted) {
                setState(() {
                  _alreadyCheckedInActiveSession = true;
                  _isSubmitting = false;
                });
              }
              _showToast('Kehadiran Anda sudah tercatat pada sesi ini.');
              return;
            }
          } catch (_) {
            // Lanjutkan fallback offline bila jaringan terputus di tengah pengecekan
          }
        }
      }

      // 3. Simpan ke Firestore atau antrean lokal (LocalQueueService)
      final String rawEmailName =
          user?.email?.split('@').first ?? _displayStudentName;
      bool syncedOnline = false;

      if (isOnline && user != null) {
        try {
          if (!widget.isTeacher) {
            final DateTime nowWita =
                DateTime.now().toUtc().add(const Duration(hours: 8));
            final String todayKey = _formatDateKey(nowWita);
            final String resolvedClass =
                _studentClass.isNotEmpty ? _studentClass : '-';
            final String resolvedNisn =
                _studentNisn.isNotEmpty ? _studentNisn : rawEmailName;
            final String resolvedScheduleId =
                (widget.scheduleId ?? '').trim().isNotEmpty
                    ? widget.scheduleId!.trim()
                    : (_latestSpecificSessionDoc?.data()?['scheduleId'] ??
                            _latestSpecificSessionDoc?.data()?['schedule_id'] ??
                            '')
                        .toString()
                        .trim();

            // Siapkan thumbnail bukti foto selfie terkompresi (maks ~180 KB agar aman dari batas 1 MiB Firestore)
            String? selfieBase64;
            if (_capturedPhotoBytes != null &&
                _capturedPhotoBytes!.isNotEmpty) {
              selfieBase64 = await _encodeCompactSelfieBase64(
                _capturedPhotoBytes!,
              );
            }

            // Verifikasi Profil Wajah 1-ke-1 ringan (tidak memblokir KBM darurat,
            // namun menandai `needs_teacher_review: true` bila skor kecocokan < 70%)
            double? faceMatchScore;
            String? faceMatchLabel;
            bool needsTeacherReview = false;
            try {
              final FaceProfileData? refProfile =
                  await FaceProfileService.fetchFaceProfile(user.uid);
              if (refProfile != null &&
                  refProfile.hasValidSignature &&
                  _capturedPhotoBytes != null) {
                final List<double> liveSig =
                    FaceProfileService.extractLightweightSignature(
                  _capturedPhotoBytes!,
                );
                final double score =
                    FaceProfileService.computeCosineSimilarityPercent(
                  refProfile.signature,
                  liveSig,
                );
                final FaceMatchEvaluation eval =
                    FaceProfileService.evaluateFaceMatch(score);
                faceMatchScore = eval.scorePercent;
                faceMatchLabel = eval.label;
                needsTeacherReview = eval.needsTeacherReview;
              }
            } catch (_) {
              // Tetap izinkan pengiriman presensi apabila pembacaan profil wajah gagal sesaat
            }

            final Map<String, dynamic> attendancePayload = <String, dynamic>{
              'sessionId': targetSessionId,
              'session_id': targetSessionId,
              if (resolvedScheduleId.isNotEmpty) ...{
                'scheduleId': resolvedScheduleId,
                'schedule_id': resolvedScheduleId,
              },
              if (selfieBase64 != null) ...{
                'selfie_base64': selfieBase64,
                'photoBase64': selfieBase64,
              },
              if (faceMatchScore != null) 'face_match_score': faceMatchScore,
              if (faceMatchLabel != null) 'face_match_label': faceMatchLabel,
              'needs_teacher_review': needsTeacherReview,
              'userId': user.uid,
              'uid': user.uid,
              'siswa_id': user.uid,
              'userName': _displayStudentName,
              'nama_lengkap': _displayStudentName,
              'nama': _displayStudentName,
              'nisn': resolvedNisn,
              'nis_nip': resolvedNisn,
              'nisn_nip': resolvedNisn,
              'kelas': resolvedClass,
              'tanggalKey': todayKey,
              'pertemuanKe': _livePertemuanKe,
              'pertemuan_ke': _livePertemuanKe,
              if (_liveSubject.isNotEmpty) ...{
                'mataPelajaran': _liveSubject,
                'mapel': _liveSubject,
                'mata_pelajaran': _liveSubject,
              },
              'status': 'Hadir',
              ...() {
                final DateTime? sessionStart =
                    SecuritySettings.resolveSessionStartTime(
                  sessionData: liveSessionSnapshotData,
                  scheduleTimeRange: _liveTime,
                );
                final ({bool isLate, int lateMinutes}) lateEval =
                    SecuritySettings.evaluateLateness(
                  checkInTime: DateTime.now(),
                  sessionStartedAt: sessionStart,
                  toleranceMinutes: _securitySettings.lateToleranceMinutes,
                  enabled: _securitySettings.enableLateTracking,
                );
                return <String, dynamic>{
                  'is_late': lateEval.isLate,
                  'terlambat': lateEval.isLate,
                  'terlambat_menit': lateEval.lateMinutes,
                  'keterangan_waktu': lateEval.isLate
                      ? 'Terlambat ${lateEval.lateMinutes} menit'
                      : 'Tepat Waktu',
                };
              }(),
              'waktuPresensi': FieldValue.serverTimestamp(),
              'waktu_absen': FieldValue.serverTimestamp(),
              'jarak_meter': '${freshDistance.toStringAsFixed(1)} m',
              'akurasi_gps': '${freshPosition.accuracy.toStringAsFixed(1)} m',
              'status_sinkronisasi': true,
              'uuid_valid': true,
              'face_verified': _isFaceVerifiedByAi,
              'liveness_verified': _isLivenessPassed,
              'liveness_challenge': _livenessChallenge.name,
              'face_verification_method': _isLivenessPassed
                  ? 'mlkit_active_liveness'
                  : (_isFaceVerifiedByAi
                      ? 'mlkit_face_detection'
                      : (kIsWeb ? 'web_camera' : 'camera_capture')),
              'metode_presensi': _isLivenessPassed
                  ? 'selfie_liveness_ai'
                  : (_isFaceVerifiedByAi ? 'selfie_face_ai' : 'selfie_gps'),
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
          syncedOnline = true;
        } catch (_) {
          syncedOnline = false;
        }
      }

      if (!syncedOnline) {
        final String fallbackSessionId = targetSessionId.isNotEmpty
            ? targetSessionId
            : 'sesi_${ClassService.normalizeClassName(_studentClass)}_${_formatDateKey(DateTime.now())}';
        final DateTime nowLocal = DateTime.now();
        final DateTime? sessionStart = SecuritySettings.resolveSessionStartTime(
          sessionData: liveSessionSnapshotData,
          scheduleTimeRange: _liveTime,
          referenceNow: nowLocal,
        );
        final ({bool isLate, int lateMinutes}) lateEval =
            SecuritySettings.evaluateLateness(
          checkInTime: nowLocal,
          sessionStartedAt: sessionStart,
          toleranceMinutes: _securitySettings.lateToleranceMinutes,
          enabled: _securitySettings.enableLateTracking,
        );
        await LocalQueueService.saveOfflineAttendance(<String, dynamic>{
          'session_id': fallbackSessionId,
          'latitude': freshPosition.latitude,
          'longitude': freshPosition.longitude,
          'timestamp': nowLocal.toIso8601String(),
          'image_path': _capturedPhotoPath,
          'student_uid': user?.uid ?? '',
          'student_name': _displayStudentName,
          'student_nisn': _studentNisn,
          'kelas': _displayClass,
          'mata_pelajaran': _liveSubject,
          'schedule_id': (widget.scheduleId ?? '').trim(),
          'pertemuan_ke': _livePertemuanKe,
          'jarak_meter': '${freshDistance.toStringAsFixed(1)} m',
          'akurasi_gps': '${freshPosition.accuracy.toStringAsFixed(1)} m',
          'is_late': lateEval.isLate ? 1 : 0,
          'late_minutes': lateEval.lateMinutes,
          'face_verified': _isFaceVerifiedByAi ? 1 : 0,
          'liveness_verified': _isLivenessPassed ? 1 : 0,
        });
      }

      if (!mounted) return;
      final String recordedTime = _formatWitaClock(
        DateTime.now().toUtc().add(const Duration(hours: 8)),
      );
      setState(() => _isSubmitting = false);

      await _showSuccessConfirmationDialog(
        syncedOnline: syncedOnline,
        recordedTime: recordedTime,
        subjectName:
            _liveSubject.isNotEmpty ? _liveSubject : 'Sesi Pembelajaran',
        distanceLabel: _formatDistance(freshDistance),
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _showToast('Gagal menyimpan kehadiran. Periksa koneksi lalu coba lagi.');
    }
  }

  Future<void> _showSuccessConfirmationDialog({
    required bool syncedOnline,
    required String recordedTime,
    required String subjectName,
    required String distanceLabel,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: (syncedOnline ? _tealValid : _amberWarn)
                          .withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      syncedOnline
                          ? Icons.check_rounded
                          : Icons.cloud_upload_outlined,
                      size: 34,
                      color: syncedOnline ? _tealDark : _amberWarn,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    syncedOnline
                        ? 'Kehadiran Tercatat'
                        : 'Tersimpan di Antrean Lokal',
                    textAlign: TextAlign.center,
                    style: AppTypography.headingStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _navyPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    syncedOnline
                        ? 'Verifikasi kehadiran Anda berhasil dikirim ke sistem sekolah.'
                        : 'Sinyal lemah. Bukti kehadiran akan disinkronkan otomatis saat jaringan stabil.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyStyle(
                      fontSize: 12.5,
                      color: AppTypography.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        _buildReceiptRow('Mata Pelajaran', subjectName),
                        const SizedBox(height: 6),
                        _buildReceiptRow(
                          'Waktu Tercatat',
                          recordedTime,
                          tabular: true,
                        ),
                        const SizedBox(height: 6),
                        _buildReceiptRow(
                          'Jarak Lokasi',
                          distanceLabel,
                          tabular: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _navyPrimary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text(
                        'Kembali ke Beranda',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildReceiptRow(
    String label,
    String value, {
    bool tabular = false,
  }) {
    return Row(
      children: [
        Text(
          label,
          style: AppTypography.bodyStyle(
            fontSize: 12,
            color: AppTypography.inkMuted,
            height: 1.3,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tabular
                ? AppTypography.tabularNumStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _navyPrimary,
                  )
                : AppTypography.bodyStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _navyPrimary,
                    height: 1.3,
                  ),
          ),
        ),
      ],
    );
  }

  // ==================== ZONA ATAS: FULL-BLEED CAMERA VIEWFINDER ====================

  Widget _buildBackgroundMediaLayer() {
    if (_capturedPhotoBytes != null) {
      return ColoredBox(
        color: _viewfinderBg,
        child: Center(
          child: Image.memory(
            _capturedPhotoBytes!,
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
          ),
        ),
      );
    }
    if (_isCameraReady) {
      return _buildCoverCameraPreview();
    }
    return const ColoredBox(color: _viewfinderBg);
  }

  Widget _buildImmersiveViewfinderOverlay() {
    final bool isPreviewMode = _capturedPhotoBytes != null;
    final double topSafeInset = MediaQuery.paddingOf(context).top;

    return SizedBox(
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          // 1. Placeholder loading / izin kamera ditolak (hanya bila kamera belum siap & belum ada foto)
          if (!isPreviewMode && !_isCameraReady) _buildCameraStatePlaceholder(),

          // 1b. Petunjuk jarak wajah yang nyaman pada mode kamera aktif
          if (!isPreviewMode && _isCameraReady)
            Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.48),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Text(
                      'Posisikan wajah di tengah bingkai (±40–60 cm)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // 2. Watermark Strip Transparan saat Mode Pratinjau Hasil Foto
          if (isPreviewMode)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 26, 18, 16),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Colors.transparent,
                      Color(0xD9090E1A),
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: _tealValid,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _displayStudentName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.headingStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$_displayClass • $_capturedTimeWita • ${_formatDistance(_capturedDistanceMeters)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.subtitle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.86),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 3. Top Gradient Scrim Halus (khusus keterbacaan header di atas kamera penuh)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: topSafeInset + 120,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Colors.black.withValues(alpha: 0.50),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 4. Top Floating HUD (tombol kembali, judul, kelas, dan kapsul jam WITA)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Material(
                      color: Colors.black.withValues(alpha: 0.28),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _isSubmitting
                            ? null
                            : () => Navigator.maybePop(context),
                        child: const SizedBox(
                          width: 38,
                          height: 38,
                          child: Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.isTeacher
                                ? 'Verifikasi Mengajar'
                                : 'Verifikasi Kehadiran',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.headingStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            _displayClass,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.subtitle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.85),
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (widget.isTeacher &&
                        !isPreviewMode &&
                        _isCameraReady &&
                        _cameras.length > 1) ...[
                      Material(
                        color: Colors.black.withValues(alpha: 0.28),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _switchTeacherCamera,
                          child: const SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.cameraswitch_outlined,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    // Pil Jam Live WITA
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.36),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: _tealValid,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _formatWitaClock(_nowWita),
                            style: AppTypography.clockStatus(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Pil Panduan Active Liveness Check (Anti-Spoofing Kedip/Senyum) — tanpa bingkai/masker kamera
          if (!kIsWeb &&
              !widget.isTeacher &&
              !isPreviewMode &&
              _isCameraReady &&
              _securitySettings.requireLivenessCheck)
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _isLivenessPassed
                        ? _tealDark.withValues(alpha: 0.92)
                        : Colors.black.withValues(alpha: 0.56),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _isLivenessPassed
                          ? const Color(0xFF5EEAD4)
                          : Colors.white.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isLivenessPassed
                            ? Icons.verified_user_rounded
                            : (_livenessChallenge == _LivenessChallenge.smile
                                ? Icons.sentiment_satisfied_alt_rounded
                                : Icons.visibility_rounded),
                        size: 16,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _isLivenessPassed
                              ? 'Liveness Terverifikasi • Siap Jepret'
                              : (_livenessChallenge == _LivenessChallenge.smile
                                  ? 'Liveness: Tersenyum ke kamera'
                                  : 'Liveness: Kedipkan mata 1x'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.subtitle(
                            fontSize: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (!_isLivenessPassed) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _resetLivenessChallenge(toggleMode: true),
                          borderRadius: BorderRadius.circular(999),
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.swap_horiz_rounded,
                              size: 16,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCoverCameraPreview() {
    final CameraController? controller = _cameraController;
    if (controller == null) return const ColoredBox(color: _viewfinderBg);
    return PresenceScreen.buildAdaptiveCameraPreview(
      controller,
      backgroundColor: _viewfinderBg,
    );
  }

  Widget _buildCameraStatePlaceholder() {
    if (_isInitializingCamera) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2.4,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Menyiapkan tampilan kamera...',
              style: AppTypography.bodyStyle(
                fontSize: 12.5,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 72, 28, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _cameraPermissionDenied
                    ? Icons.no_photography_outlined
                    : Icons.videocam_off_outlined,
                color: Colors.white70,
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _cameraPermissionDenied
                  ? 'Akses Kamera Diperlukan'
                  : 'Kamera Tidak Tersedia',
              textAlign: TextAlign.center,
              style: AppTypography.headingStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _cameraErrorText ??
                  'Berikan izin kamera perangkat untuk melanjutkan verifikasi kehadiran.',
              textAlign: TextAlign.center,
              style: AppTypography.bodyStyle(
                fontSize: 12,
                color: Colors.white70,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: () => _initializeCamera(),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Aktifkan Kamera'),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== ZONA BAWAH: CLEAN WHITE VERIFICATION DOCK ====================

  Widget _buildSessionSummaryStrip() {
    if (widget.isTeacher) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDFA),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF99F6E4)),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: _tealValid,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _liveSubject.isNotEmpty
                    ? '$_liveSubject • $_displayClass'
                    : 'Sesi Mengajar • $_displayClass',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.headingStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _navyPrimary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_hasActiveSession && _alreadyCheckedInActiveSession) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: _tealDark,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Kehadiran Anda sudah tercatat pada sesi ini',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _tealDark,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_hasActiveSession) {
      final List<String> metaParts = <String>[
        if (_liveRoom.isNotEmpty && _liveRoom != '-') _liveRoom,
        if (_liveTime.isNotEmpty) _liveTime,
      ];
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDFA),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF99F6E4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: _tealValid,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _liveSubject.isNotEmpty
                        ? _liveSubject
                        : 'Sesi Presensi Aktif',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.headingStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _navyPrimary,
                    ),
                  ),
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      metaParts.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.clockStatus(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTypography.inkSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: _wasExplicitSessionClosed
            ? const Color(0xFFFEF2F2)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _wasExplicitSessionClosed
              ? const Color(0xFFFECACA)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: _wasExplicitSessionClosed
                  ? _dangerRed
                  : const Color(0xFF94A3B8),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _wasExplicitSessionClosed
                  ? 'Sesi presensi telah ditutup oleh Guru'
                  : 'Menunggu guru membuka sesi presensi untuk $_displayClass',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: _wasExplicitSessionClosed
                    ? const Color(0xFFB91C1C)
                    : AppTypography.inkSecondary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationTelemetryRow() {
    final IconData icon;
    final Color accent;
    final String text;

    if (_isBlockedMockLocation) {
      icon = Icons.gpp_bad_rounded;
      accent = _dangerRed;
      text = 'Lokasi palsu (Fake GPS) terdeteksi';
    } else if (_gpsServiceDisabled) {
      icon = Icons.location_disabled_rounded;
      accent = _amberWarn;
      text = 'Layanan GPS perangkat belum aktif';
    } else if (_gpsPermissionDenied) {
      icon = Icons.location_off_outlined;
      accent = _amberWarn;
      text = kIsWeb
          ? 'Izin lokasi Chrome ditolak — aktifkan izin lokasi di bilah alamat peramban'
          : 'Izin lokasi belum diberikan';
    } else if (!_gpsReady) {
      icon = Icons.gps_fixed_rounded;
      accent = _accentBlue;
      text = 'Mengukur koordinat lokasi sekolah...';
    } else if (!_isInRadius) {
      icon = Icons.location_searching_rounded;
      accent = _dangerRed;
      text =
          'Di luar area sekolah • ${_formatDistance(_distanceToSchool)} (Maks ${_formatDistance(_activeMaxRadius)})';
    } else if (!_isAccuracyValid) {
      icon = Icons.gps_not_fixed_rounded;
      accent = _amberWarn;
      text =
          'Akurasi ${_gpsAccuracy.round()} m (Maks ${_activeMaxAccuracy.round()} m) • Cari area terbuka';
    } else {
      icon = Icons.verified_user_outlined;
      accent = _tealDark;
      text =
          'Dalam area sekolah • ${_formatDistance(_distanceToSchool)} (Akurasi ${_gpsAccuracy.round()} m)';
    }

    return Row(
      children: [
        Icon(icon, size: 17, color: accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.clockStatus(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent == _dangerRed
                  ? const Color(0xFFB91C1C)
                  : accent == _tealDark
                      ? _tealDark
                      : AppTypography.inkSecondary,
              height: 1.35,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: const Color(0xFFF1F5F9),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: (_isRefreshingGps || _isSubmitting)
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    _refreshGpsLocation();
                  },
            child: Tooltip(
              message: 'Perbarui Lokasi',
              child: SizedBox(
                width: 36,
                height: 36,
                child: Center(
                  child: _isRefreshingGps
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _navyPrimary,
                          ),
                        )
                      : const Icon(
                          Icons.my_location_rounded,
                          size: 18,
                          color: _navyPrimary,
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPrimaryActionArea() {
    // LANGKAH 2: Konfirmasi Hasil Foto (Foto Ulang | Kirim Presensi)
    if (_capturedPhotoBytes != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: _tealDark,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isFaceVerifiedByAi
                        ? 'Foto & wajah terverifikasi • Ketuk Kirim Presensi'
                        : 'Foto bukti siap • Ketuk Kirim Presensi untuk mengirim',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.subtitle(
                      fontSize: 12,
                      color: _tealDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _navyPrimary,
                      side: const BorderSide(
                        color: Color(0xFFCBD5E1),
                        width: 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _isSubmitting ? null : _retakePhoto,
                    icon: const Icon(Icons.replay_rounded, size: 18),
                    label: Text(
                      'Foto Ulang',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.button(
                        fontSize: 13.5,
                        color: _navyPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _navyPrimary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed:
                        _isSubmitting ? null : _submitCapturedAttendance,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.2,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      _isSubmitting ? 'Mengirim...' : 'Kirim Presensi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.button(
                        fontSize: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    // LANGKAH 1A: Semua Syarat Valid -> Tombol Ambil Foto Presensi yang Jelas & Tegas
    if (_isAllRequirementsMet) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _navyPrimary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _isCapturingPhoto ? null : _capturePhotoForReview,
              icon: _isCapturingPhoto
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.2,
                      ),
                    )
                  : const Icon(Icons.camera_alt_rounded, size: 21),
              label: Text(
                _isCapturingPhoto
                    ? 'Memproses Foto...'
                    : 'Ambil Foto Presensi',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.button(
                  fontSize: 14.5,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Langkah 1 dari 2 • Ambil foto selfie, lalu ketuk Kirim Presensi',
            textAlign: TextAlign.center,
            style: AppTypography.supporting(
              fontSize: 12,
              color: AppTypography.inkSecondary,
              height: 1.3,
            ),
          ),
        ],
      );
    }

    // LANGKAH 1B: Syarat Lokasi Belum Terpenuhi -> Tombol Kirim Terkunci + Perbarui GPS + QR Darurat
    final bool isClosedExplicit =
        !widget.isTeacher && _wasExplicitSessionClosed;
    final bool needsLocationAction =
        !isClosedExplicit && !_isLocationFullyValid;
    if (needsLocationAction) {
      final String helperNote;
      if (_isBlockedMockLocation) {
        helperNote =
            'Nonaktifkan fitur lokasi palsu pada pengaturan perangkat lalu perbarui lokasi.';
      } else if (_gpsServiceDisabled) {
        helperNote =
            'Aktifkan layanan lokasi (GPS) pada perangkat Anda untuk melanjutkan.';
      } else if (_gpsPermissionDenied) {
        helperNote = kIsWeb
            ? 'Klik ikon gembok di bilah alamat Chrome, izinkan akses Lokasi (Location), lalu tekan Perbarui Lokasi.'
            : 'Berikan izin akses lokasi untuk memverifikasi keberadaan di area sekolah.';
      } else if (!_gpsReady) {
        helperNote =
            'Sedang memverifikasi koordinat GPS terhadap area SMA Negeri 2 Tondano.';
      } else if (!_isInRadius) {
        helperNote =
            'Masuk ke area sekolah (maks ${_formatDistance(_activeMaxRadius)}) untuk mengaktifkan tombol Kirim Presensi.';
      } else {
        helperNote =
            'Pindah ke area terbuka hingga akurasi GPS ≤ ${_activeMaxAccuracy.round()} m lalu perbarui lokasi.';
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _navyPrimary,
                      backgroundColor: const Color(0xFFF4F7FB),
                      side: const BorderSide(
                        color: Color(0xFFCBD5E1),
                        width: 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _isRefreshingGps
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            _refreshGpsLocation();
                          },
                    icon: _isRefreshingGps
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _navyPrimary,
                            ),
                          )
                        : const Icon(Icons.my_location_rounded, size: 17),
                    label: Text(
                      _isRefreshingGps ? 'Cek GPS...' : 'Perbarui GPS',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.button(
                        fontSize: 13,
                        color: _navyPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE2E8F0),
                      foregroundColor: const Color(0xFF475569),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => _showToast(
                      helperNote,
                      bgColor:
                          _isHardLocationError ? _dangerRed : _amberWarn,
                    ),
                    icon: const Icon(Icons.lock_outline_rounded, size: 17),
                    label: Text(
                      'Kirim Presensi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.button(
                        fontSize: 13.5,
                        color: const Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            helperNote,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.supporting(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: _isHardLocationError
                  ? const Color(0xFFB91C1C)
                  : AppTypography.inkMuted,
              height: 1.35,
            ),
          ),
          if (!widget.isTeacher) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _openEmergencyQrFallback,
              icon: const Icon(
                Icons.qr_code_scanner_rounded,
                size: 17,
                color: _navyPrimary,
              ),
              label: Text(
                'Gunakan QR Darurat (Offline / GPS Lemah)',
                style: AppTypography.button(
                  fontSize: 12.5,
                  color: _navyPrimary,
                ),
              ),
            ),
          ],
        ],
      );
    }

    // Lokasi valid, tetapi menunggu sesi guru / sesi ditutup / sudah presensi / kamera belum siap
    final String buttonLabel;
    final IconData buttonIcon;
    final String calmNote;
    if (!widget.isTeacher && _alreadyCheckedInActiveSession) {
      buttonLabel = 'Presensi Sudah Terkirim';
      buttonIcon = Icons.check_circle_outline_rounded;
      calmNote = 'Anda tidak perlu melakukan verifikasi ulang untuk sesi ini.';
    } else if (!widget.isTeacher && _wasExplicitSessionClosed) {
      buttonLabel = 'Sesi Presensi Ditutup';
      buttonIcon = Icons.lock_clock_rounded;
      calmNote = 'Sesi presensi telah ditutup oleh Guru.';
    } else if (!widget.isTeacher && !_hasActiveSession) {
      buttonLabel = 'Menunggu Sesi Dibuka';
      buttonIcon = Icons.schedule_rounded;
      calmNote = 'Tombol presensi aktif otomatis setelah guru membuka sesi.';
    } else if (_cameraPermissionDenied || _cameraUnavailable) {
      buttonLabel = 'Kamera Belum Aktif';
      buttonIcon = Icons.videocam_off_outlined;
      calmNote = 'Aktifkan akses kamera perangkat untuk mengambil bukti hadir.';
    } else {
      buttonLabel = 'Menyiapkan Kamera...';
      buttonIcon = Icons.camera_alt_outlined;
      calmNote = 'Mohon tunggu sebentar hingga pratinjau kamera siap.';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE2E8F0),
              foregroundColor: const Color(0xFF475569),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => _showToast(calmNote, bgColor: _navyPrimary),
            icon: Icon(buttonIcon, size: 18),
            label: Text(
              buttonLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.button(
                fontSize: 14,
                color: const Color(0xFF475569),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          calmNote,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.supporting(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppTypography.inkMuted,
            height: 1.35,
          ),
        ),
        if (!widget.isTeacher &&
            !_alreadyCheckedInActiveSession &&
            !_wasExplicitSessionClosed &&
            (!_hasActiveSession ||
                _cameraPermissionDenied ||
                _cameraUnavailable)) ...[
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: _openEmergencyQrFallback,
            icon: const Icon(
              Icons.qr_code_scanner_rounded,
              size: 17,
              color: _navyPrimary,
            ),
            label: Text(
              'Gunakan QR Darurat (Offline / Kamera Terkendala)',
              style: AppTypography.button(
                fontSize: 12.5,
                color: _navyPrimary,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildVerificationDock() {
    final double maxDockHeight = MediaQuery.sizeOf(context).height * 0.50;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: maxDockHeight > 220 ? maxDockHeight : 280,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildSessionSummaryStrip(),
                  const SizedBox(height: 12),
                  _buildLocationTelemetryRow(),
                  const SizedBox(height: 16),
                  _buildPrimaryActionArea(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopSplitPresenceLayout(BuildContext context) {
    final bool isPreviewMode = _capturedPhotoBytes != null;
    final String screenTitle =
        widget.isTeacher ? 'Verifikasi Mengajar' : 'Verifikasi Kehadiran';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Column(
          children: [
            // Top Bar Desktop Bersih (64 px)
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 28),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
                ),
              ),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.maybePop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _navyPrimary,
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 17),
                    label: Text(
                      'Kembali',
                      style: AppTypography.subtitle(
                        fontSize: 12.5,
                        color: _navyPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      '$screenTitle • $_displayClass',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.pageTitle(
                        fontSize: 18,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: _tealValid,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          _formatWitaClock(_nowWita),
                          style: AppTypography.clockStatus(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Area Kerja Split 2-Kolom Terpusat (maxWidth: 1120 px)
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 28,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Kiri (flex: 6): Pratinjau Kamera Full-Bleed Tanpa Bingkai Oval
                        Expanded(
                          flex: 6,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              color: _viewfinderBg,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Positioned.fill(
                                    child: _buildBackgroundMediaLayer(),
                                  ),
                                  if (!isPreviewMode && !_isCameraReady)
                                    _buildCameraStatePlaceholder(),
                                  // Top Scrim Halus untuk Judul & Jam Live
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    right: 0,
                                    child: IgnorePointer(
                                      child: Container(
                                        height: 92,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: <Color>[
                                              Colors.black.withValues(
                                                alpha: 0.52,
                                              ),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 16,
                                    left: 18,
                                    right: 18,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                screenTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    AppTypography.headingStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              Text(
                                                isPreviewMode
                                                    ? 'Pratinjau bukti foto presensi'
                                                    : 'Kamera aktif — pastikan wajah terlihat jelas',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.subtitle(
                                                  fontSize: 12,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.85),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (widget.isTeacher &&
                                            !isPreviewMode &&
                                            _isCameraReady &&
                                            _cameras.length > 1)
                                          Material(
                                            color: Colors.black.withValues(
                                              alpha: 0.34,
                                            ),
                                            shape: const CircleBorder(),
                                            child: InkWell(
                                              customBorder:
                                                  const CircleBorder(),
                                              onTap: _switchTeacherCamera,
                                              child: const SizedBox(
                                                width: 36,
                                                height: 36,
                                                child: Icon(
                                                  Icons.cameraswitch_outlined,
                                                  color: Colors.white,
                                                  size: 18,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (isPreviewMode)
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        padding: const EdgeInsets.fromLTRB(
                                          18,
                                          24,
                                          18,
                                          16,
                                        ),
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: <Color>[
                                              Colors.transparent,
                                              Color(0xD9090E1A),
                                            ],
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _displayStudentName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.headingStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '$_displayClass • $_capturedTimeWita • ${_formatDistance(_capturedDistanceMeters)}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.subtitle(
                                                fontSize: 12,
                                                color: Colors.white.withValues(
                                                  alpha: 0.86,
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
                        ),
                        const SizedBox(width: 24),
                        // Kanan (flex: 4): Kartu Informasi Sesi, Lokasi GPS, & Tombol Presensi
                        Expanded(
                          flex: 4,
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: SingleChildScrollView(
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Informasi Sesi & Lokasi',
                                      style: AppTypography.sectionTitle(
                                        fontSize: 15.5,
                                        color: AppTypography.inkHeading,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Pastikan sesi aktif dan koordinat lokasi berada di area sekolah sebelum mengambil foto.',
                                      style: AppTypography.supporting(
                                        fontSize: 12.5,
                                        color: AppTypography.inkMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    _buildSessionSummaryStrip(),
                                    const SizedBox(height: 14),
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: _buildLocationTelemetryRow(),
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 16,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        color: Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    _buildPrimaryActionArea(),
                                  ],
                                ),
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

  @override
  Widget build(BuildContext context) {
    if (ResponsiveLayout.isDesktop(context)) {
      return _buildDesktopSplitPresenceLayout(context);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _viewfinderBg,
        body: Column(
          children: [
            // Kamera live / hasil jepretan berada tepat di area atas dock agar
            // wajah tidak terpotong dock bawah dan tidak ter-zoom berlebihan di HP.
            Expanded(
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildBackgroundMediaLayer(),
                    _buildImmersiveViewfinderOverlay(),
                  ],
                ),
              ),
            ),
            _buildVerificationDock(),
          ],
        ),
      ),
    );
  }
}
