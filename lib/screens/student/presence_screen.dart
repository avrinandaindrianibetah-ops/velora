import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/platform_io_helper.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/device_binding_service.dart';
import '../../services/local_queue_service.dart';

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
  static const Color _softRed = Color(0xFFF87171);
  static const Color _dangerRed = Color(0xFFDC2626);
  static const Color _amberWarn = Color(0xFFD97706);

  // Koordinat GPS SMA Negeri 2 Tondano
  static const double schoolLat = 1.3094;
  static const double schoolLng = 124.9069;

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
  bool get _isInRadius => _gpsReady && _distanceToSchool <= _activeMaxRadius;
  bool get _isAccuracyValid =>
      _gpsReady && _gpsAccuracy <= _activeMaxAccuracy;
  bool get _isLocationFullyValid =>
      _gpsReady &&
      !_gpsServiceDisabled &&
      !_gpsPermissionDenied &&
      !_isMockLocation &&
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
      _isMockLocation || (_gpsReady && !_isInRadius);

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

    _selectedLensDirection = widget.isTeacher
        ? CameraLensDirection.back
        : CameraLensDirection.front;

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
      setState(() => _securitySettings = settings);
    });

    _initializeCamera();
    _startGpsMonitoring();
    if (!widget.isTeacher) {
      _startStudentFirestoreListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!DeviceBindingService.isMobilePlatform) return;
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

  Future<void> _disposeCameraController() async {
    final CameraController? old = _cameraController;
    _cameraController = null;
    if (old != null) {
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  Future<void> _initializeCamera({CameraLensDirection? forceDirection}) async {
    if (!DeviceBindingService.isMobilePlatform) {
      if (mounted) {
        setState(() {
          _isInitializingCamera = false;
          _cameraUnavailable = true;
          _cameraPermissionDenied = false;
          _cameraErrorText =
              'Kamera verifikasi hanya tersedia pada perangkat seluler (Android/iOS).';
        });
      }
      return;
    }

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
          _cameraErrorText = 'Tidak ditemukan kamera pada perangkat ini.';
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
      );

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _cameraController = controller;
        _selectedLensDirection = selectedCamera.lensDirection;
        _isInitializingCamera = false;
        _cameraUnavailable = false;
        _cameraPermissionDenied = false;
        _cameraErrorText = null;
      });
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
            ? 'Izin kamera belum diberikan. Aktifkan izin kamera pada pengaturan perangkat lalu coba lagi.'
            : 'Gagal membuka kamera depan. Pastikan tidak sedang dipakai aplikasi lain.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _cameraUnavailable = true;
        _cameraErrorText =
            'Kamera belum dapat diakses. Periksa izin perangkat lalu coba lagi.';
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
      schoolLat,
      schoolLng,
    );
    if (!mounted) return;
    setState(() {
      _lastPosition = position;
      _gpsReady = true;
      _gpsServiceDisabled = false;
      _gpsPermissionDenied = false;
      _isMockLocation = position.isMocked;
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
    if (!DeviceBindingService.isMobilePlatform) return;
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

      if (!DeviceBindingService.isMobilePlatform) {
        if (mounted) {
          setState(() {
            _gpsReady = false;
            _isRefreshingGps = false;
          });
        }
        return;
      }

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
    final String start = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            '')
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
      _specificSessionSub = db
          .collection('sessions')
          .doc(explicitSessionId)
          .snapshots()
          .listen(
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
        .limit(50)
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
          final String rawRoom = (data['ruang'] ??
                  data['ruangan'] ??
                  _liveRoom)
              .toString()
              .trim();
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
        final String status =
            (rec['status'] ?? rec['jenis'] ?? '').toString().trim().toLowerCase();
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
      final XFile photo = await _cameraController!.takePicture();
      final Uint8List bytes = await photo.readAsBytes();
      if (!mounted) return;

      final DateTime captureTimeWita =
          DateTime.now().toUtc().add(const Duration(hours: 8));
      setState(() {
        _capturedPhotoBytes = bytes;
        _capturedPhotoPath = photo.path;
        _capturedTimeWita = _formatWitaClock(captureTimeWita);
        _capturedDistanceMeters = _distanceToSchool;
        _isCapturingPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isCapturingPhoto = false);
      _showToast('Gagal mengambil foto. Silakan coba kembali.');
    }
  }

  void _retakePhoto() {
    if (_isSubmitting) return;
    HapticFeedback.selectionClick();
    setState(() {
      _capturedPhotoBytes = null;
      _capturedPhotoPath = '';
      _capturedTimeWita = '';
    });
    if (!_isCameraReady) {
      _initializeCamera();
    }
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
        schoolLat,
        schoolLng,
      );

      if (freshPosition.isMocked) {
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
          if (widget.isTeacher) {
            await FirebaseFirestore.instance
                .collection('teacher_attendance')
                .add(<String, dynamic>{
              'guru_id': user.uid,
              'nip': rawEmailName,
              'nama_guru': _displayStudentName,
              'mata_pelajaran':
                  _liveSubject.isNotEmpty ? _liveSubject : 'Mata Pelajaran',
              'kelas': _studentClass.isNotEmpty ? _studentClass : '-',
              'role': 'guru',
              'lensa_kamera':
                  _selectedLensDirection == CameraLensDirection.back
                      ? 'Belakang (Dokumentasi Kelas)'
                      : 'Depan (Verifikasi Guru)',
              'status': 'Hadir Mengajar',
              'waktu_absen': FieldValue.serverTimestamp(),
              'jarak_meter': '${freshDistance.toStringAsFixed(1)} m',
              'akurasi_gps': '${freshPosition.accuracy.toStringAsFixed(1)} m',
            });
          } else {
            final DateTime now = DateTime.now();
            final String todayKey = _formatDateKey(now);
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

            final Map<String, dynamic> attendancePayload = <String, dynamic>{
              'sessionId': targetSessionId,
              'session_id': targetSessionId,
              if (resolvedScheduleId.isNotEmpty) ...{
                'scheduleId': resolvedScheduleId,
                'schedule_id': resolvedScheduleId,
              },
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
              'waktuPresensi': FieldValue.serverTimestamp(),
              'waktu_absen': FieldValue.serverTimestamp(),
              'jarak_meter': '${freshDistance.toStringAsFixed(1)} m',
              'akurasi_gps': '${freshPosition.accuracy.toStringAsFixed(1)} m',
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
          syncedOnline = true;
        } catch (_) {
          syncedOnline = false;
        }
      }

      if (!syncedOnline) {
        final String fallbackSessionId = targetSessionId.isNotEmpty
            ? targetSessionId
            : 'sesi_${ClassService.normalizeClassName(_studentClass)}_${_formatDateKey(DateTime.now())}';
        await LocalQueueService.saveOfflineAttendance(<String, dynamic>{
          'session_id': fallbackSessionId,
          'latitude': freshPosition.latitude,
          'longitude': freshPosition.longitude,
          'timestamp': DateTime.now().toIso8601String(),
          'image_path': _capturedPhotoPath,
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

  // ==================== ZONA ATAS: IMMERSIVE VIEWFINDER ====================

  Color _resolveOvalStrokeColor() {
    if (_isAllRequirementsMet) return _tealValid;
    if (_isHardLocationError) return _softRed;
    return Colors.white70;
  }

  Widget _buildBackgroundMediaLayer() {
    if (_capturedPhotoBytes != null) {
      return Image.memory(_capturedPhotoBytes!, fit: BoxFit.cover);
    }
    if (_isCameraReady) {
      return _buildCoverCameraPreview();
    }
    return const ColoredBox(color: _viewfinderBg);
  }

  Widget _buildImmersiveViewfinderOverlay() {
    final bool isPreviewMode = _capturedPhotoBytes != null;
    final Color ovalColor = _resolveOvalStrokeColor();

    return SizedBox(
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          // 1. Placeholder loading / izin kamera ditolak (hanya bila kamera belum siap & belum ada foto)
          if (!isPreviewMode && !_isCameraReady) _buildCameraStatePlaceholder(),

          // 2. Face Guide Oval dengan Scrim CustomPainter (hanya pada mode live)
          if (!isPreviewMode && _isCameraReady)
            IgnorePointer(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double topSafe = MediaQuery.paddingOf(context).top;
                  final double hudReserve = topSafe + 64;
                  final double availableHeight =
                      math.max(160, constraints.maxHeight - hudReserve - 44);
                  final double ovalWidth = math.min(
                    constraints.maxWidth * 0.6,
                    math.min(232, availableHeight * 0.72),
                  );
                  final double ovalHeight = ovalWidth * 1.28;
                  final Offset ovalCenter = Offset(
                    constraints.maxWidth / 2,
                    hudReserve + (availableHeight / 2) - 4,
                  );
                  final Rect ovalRect = Rect.fromCenter(
                    center: ovalCenter,
                    width: ovalWidth,
                    height: ovalHeight,
                  );
                  final double guideTextTop = math.min(
                    ovalRect.bottom + 14,
                    constraints.maxHeight - 30,
                  );

                  return Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      CustomPaint(
                        painter: _FaceOvalScrimPainter(
                          ovalRect: ovalRect,
                          borderColor: ovalColor,
                          isReady: _isAllRequirementsMet,
                        ),
                      ),
                      Positioned(
                        top: guideTextTop,
                        left: 24,
                        right: 24,
                        child: Text(
                          widget.isTeacher &&
                                  _selectedLensDirection ==
                                      CameraLensDirection.back
                              ? 'Arahkan kamera ke area ruang kelas'
                              : 'Arahkan wajah ke dalam bingkai',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.92),
                            height: 1.3,
                          ).copyWith(
                            shadows: const <Shadow>[
                              Shadow(
                                color: Color(0x99000000),
                                blurRadius: 8,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

          // 3. Watermark Strip Transparan saat Mode Pratinjau Hasil Foto
          if (isPreviewMode)
            Positioned(
              left: 0,
              right: 0,
              bottom: -28,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 28, 18, 42),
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
                      style: AppTypography.tabularNumStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.86),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 4. Top Floating HUD (Transparan di atas gradien tipis, dalam SafeArea)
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
                    Color(0xC2090E1A),
                    Color(0x55090E1A),
                    Colors.transparent,
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Material(
                        color: Colors.white.withValues(alpha: 0.14),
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
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              _displayClass,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.78),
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
                          color: Colors.white.withValues(alpha: 0.14),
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
                      // Pil Jam Live WITA (tabular figures, 1 detik interval)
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
          ),
        ],
      ),
    );
  }

  Widget _buildCoverCameraPreview() {
    return ValueListenableBuilder<CameraValue>(
      valueListenable: _cameraController!,
      builder: (BuildContext context, CameraValue cameraValue, Widget? child) {
        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double containerWidth = constraints.maxWidth;
            final double containerHeight = constraints.maxHeight;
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
            final bool isLandscape =
                orientation == DeviceOrientation.landscapeLeft ||
                    orientation == DeviceOrientation.landscapeRight;

            final double rawRatio = cameraValue.aspectRatio;
            final double previewRatio = isLandscape
                ? rawRatio
                : (rawRatio > 0 ? (1.0 / rawRatio) : 0.75);
            final double safeRatio = (previewRatio.isNaN ||
                    previewRatio.isInfinite ||
                    previewRatio <= 0)
                ? (isLandscape ? 4 / 3 : 0.75)
                : previewRatio;

            final double containerRatio = containerWidth / containerHeight;
            final double targetWidth = containerRatio >= safeRatio
                ? containerWidth
                : containerHeight * safeRatio;
            final double targetHeight = containerRatio >= safeRatio
                ? containerWidth / safeRatio
                : containerHeight;

            return ClipRect(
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
                    child: CameraPreview(_cameraController!),
                  ),
                ),
              ),
            );
          },
        );
      },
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
            if (DeviceBindingService.isMobilePlatform) ...[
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

    if (_isMockLocation) {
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
      text = 'Izin lokasi belum diberikan';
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
    // LANGKAH 2: Konfirmasi Hasil Foto (Foto Ulang | Kirim Kehadiran)
    if (_capturedPhotoBytes != null) {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _navyPrimary,
                  side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _isSubmitting ? null : _retakePhoto,
                icon: const Icon(Icons.replay_rounded, size: 18),
                label: const Text(
                  'Foto Ulang',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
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
                onPressed: _isSubmitting ? null : _submitCapturedAttendance,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      )
                    : const Icon(Icons.check_rounded, size: 19),
                label: Text(
                  _isSubmitting ? 'Memverifikasi...' : 'Kirim Kehadiran',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ],
      );
    }

    // LANGKAH 1A: Semua Syarat Valid -> Shutter Kamera Profesional
    if (_isAllRequirementsMet) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: _isCapturingPhoto ? null : _capturePhotoForReview,
            child: Container(
              width: 72,
              height: 72,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _navyPrimary,
                  width: 3,
                ),
              ),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[_accentBlue, _navyPrimary],
                  ),
                ),
                child: Center(
                  child: _isCapturingPhoto
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.4,
                          ),
                        )
                      : const Icon(
                          Icons.camera_alt_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ketuk untuk catat kehadiran',
            style: AppTypography.bodyStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTypography.inkSecondary,
              height: 1.3,
            ),
          ),
        ],
      );
    }

    // LANGKAH 1B: Syarat Belum Terpenuhi -> Aksi Fungsional / Catatan Tenang (Tanpa Tombol Abu-Abu Kaku)
    final bool isClosedExplicit = !widget.isTeacher && _wasExplicitSessionClosed;
    final bool needsLocationAction = !isClosedExplicit && !_isLocationFullyValid;
    if (needsLocationAction) {
      final String helperNote;
      if (_isMockLocation) {
        helperNote =
            'Nonaktifkan fitur lokasi palsu pada pengaturan perangkat lalu perbarui lokasi.';
      } else if (_gpsServiceDisabled) {
        helperNote =
            'Aktifkan layanan lokasi (GPS) pada perangkat Anda untuk melanjutkan.';
      } else if (_gpsPermissionDenied) {
        helperNote =
            'Berikan izin akses lokasi untuk memverifikasi keberadaan di area sekolah.';
      } else if (!_gpsReady) {
        helperNote =
            'Sedang memverifikasi koordinat GPS terhadap area SMA Negeri 2 Tondano.';
      } else if (!_isInRadius) {
        helperNote =
            'Masuk ke area sekolah (maks ${_formatDistance(_activeMaxRadius)}) untuk mengaktifkan tombol presensi.';
      } else {
        helperNote =
            'Pindah ke area terbuka hingga akurasi GPS ≤ ${_activeMaxAccuracy.round()} m lalu perbarui lokasi.';
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _navyPrimary,
                backgroundColor: const Color(0xFFF4F7FB),
                side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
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
                  : const Icon(Icons.my_location_rounded, size: 18),
              label: Text(
                _isRefreshingGps
                    ? 'Memperbarui Lokasi GPS...'
                    : 'Perbarui Lokasi GPS',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            helperNote,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.tabularNumStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: _isHardLocationError
                  ? const Color(0xFFB91C1C)
                  : AppTypography.inkMuted,
              height: 1.35,
            ),
          ),
        ],
      );
    }

    // Lokasi valid, tetapi menunggu sesi guru / sesi ditutup / sudah presensi / kamera belum siap
    final String calmNote;
    if (!widget.isTeacher && _alreadyCheckedInActiveSession) {
      calmNote = 'Anda tidak perlu melakukan verifikasi ulang untuk sesi ini.';
    } else if (!widget.isTeacher && _wasExplicitSessionClosed) {
      calmNote = 'Sesi presensi telah ditutup oleh Guru';
    } else if (!widget.isTeacher && !_hasActiveSession) {
      calmNote = 'Presensi dapat dilakukan setelah guru membuka sesi.';
    } else if (_cameraPermissionDenied || _cameraUnavailable) {
      calmNote = 'Aktifkan akses kamera perangkat untuk mengambil bukti hadir.';
    } else {
      calmNote = 'Menyiapkan kamera verifikasi...';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: 0.35,
          child: Container(
            width: 68,
            height: 68,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: _navyPrimary,
                width: 2.5,
              ),
            ),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _navyPrimary,
              ),
              child: Center(
                child: Icon(
                  Icons.camera_alt_rounded,
                  color: Colors.white,
                  size: 26,
                ),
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
          style: AppTypography.bodyStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppTypography.inkMuted,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _buildVerificationDock() {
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
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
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

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _viewfinderBg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Kamera live / hasil jepretan mengalir mulus hingga di balik sudut lengkung dock
            Positioned.fill(child: _buildBackgroundMediaLayer()),
            Column(
              children: [
                Expanded(child: _buildImmersiveViewfinderOverlay()),
                _buildVerificationDock(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// CustomPainter profesional bergaya e-KYC yang menggelapkan area di luar oval
/// dengan scrim transparan dan memotong bersih bingkai oval wajah.
class _FaceOvalScrimPainter extends CustomPainter {
  final Rect ovalRect;
  final Color borderColor;
  final bool isReady;

  const _FaceOvalScrimPainter({
    required this.ovalRect,
    required this.borderColor,
    required this.isReady,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Perluas 32px ke bawah agar sudut lengkung dock bawah tetap menyatu dengan scrim
    final Path scrimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height + 32))
      ..addOval(ovalRect);

    final Paint scrimPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.52)
      ..style = PaintingStyle.fill;
    canvas.drawPath(scrimPath, scrimPaint);

    if (isReady) {
      final Paint glowPaint = Paint()
        ..color = borderColor.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7;
      canvas.drawOval(ovalRect, glowPaint);
    }

    final Paint borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = isReady ? 2.8 : 2.2;
    canvas.drawOval(ovalRect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _FaceOvalScrimPainter oldDelegate) {
    return oldDelegate.ovalRect != ovalRect ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.isReady != isReady;
  }
}
