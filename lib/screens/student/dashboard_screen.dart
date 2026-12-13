import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/gate_attendance_service.dart';
import '../../services/local_queue_service.dart';
import '../../services/notification_service.dart';
import '../../services/positive_recognition_service.dart';
import '../../services/schedule_reminder_service.dart';
import '../../widgets/common/academic_calendar_banner.dart';
import '../../widgets/common/positive_recognition_card.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_academic_card.dart';
import '../../widgets/common/velora_command_palette.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_motion.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import '../../widgets/common/velora_responsive_shell.dart';
import '../../widgets/pickers/subject_picker_sheet.dart';
import 'face_enrollment_screen.dart';
import 'gate_attendance_screen.dart';
import 'notifications_screen.dart';
import 'presence_screen.dart';
import 'profile_screen.dart';
import 'report_issue_screen.dart';
import 'schedule_session_detail_screen.dart';
import 'student_id_card_screen.dart';
import 'student_qr_presence_screen.dart';
import '../shared/attendance_dispute_screen.dart';
import '../shared/discipline_points_screen.dart';
import '../shared/gate_pass_screen.dart';
import '../shared/settings_menu_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;

  // Palet Warna Utama VELORA (Selaras Panel Guru & Panel Admin)
  static const Color navyDark = Color(0xFF0B1F4B);
  static const Color brightBlue = Color(0xFF1E5AA8);
  static const Color tealAccent = Color(0xFF1B8A9E);
  static const Color bgSoft = Color(0xFFF8FAFC);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color orangeWarning = Color(0xFFF59E0B);
  static const Color redDanger = Color(0xFFDC2626);

  // Koordinat SMA Negeri 2 Tondano dinamis (disinkronkan dari SecuritySettingsService)
  double get schoolLat => _securitySettings.schoolLat;
  double get schoolLng => _securitySettings.schoolLng;

  SecuritySettings _securitySettings = SecuritySettingsService.cached;
  StreamSubscription<SecuritySettings>? _securitySub;

  double get _activeMaxRadius => _securitySettings.schoolRadiusMeters;
  double get _activeMaxAccuracy => _securitySettings.maxGpsAccuracyMeters;
  bool get _isMockLocationBlocked =>
      _securitySettings.blockMockLocation && _isMockLocation;

  // Batas maksimal ketidakhadiran (25% dari 16 pertemuan = 4 pertemuan)
  static const int maxAlphaPerSemester = 4;

  static const List<String> _daftarHari = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
  ];

  static const String _allMapelFilter = 'Semua Mapel';
  static const String _allSubjectsLeaveOption = 'Seharian (Semua Mapel)';
  static const String _legacyAllSubjectsLeaveOption =
      'Semua Mata Pelajaran (Seharian)';

  late String _selectedHari;
  String? _selectedDesktopHari;
  String _jadwalDesktopQuery = '';
  bool _userManuallyPickedHari = false;
  String _selectedRiwayatFilter = 'Semua';
  String _selectedRiwayatMapel = _allMapelFilter;
  String _lastNotificationListenKey = '';

  // Controller & state auto-collapse Material 3 Extended FAB di tab Riwayat
  final ScrollController _riwayatScrollController = ScrollController();
  bool _isRiwayatFabExtended = true;

  // Status Validasi GPS Real-Time untuk Strip Lokasi Beranda
  bool _isCheckingGps = true;
  bool _gpsReady = false;
  bool _isMockLocation = false;
  bool _gpsPermissionDenied = false;
  double _distanceToSchool = 0.0;
  double _gpsAccuracy = 0.0;

  // Catatan presensi lokal yang belum tersinkron ke Firestore (LocalQueueService)
  List<Map<String, dynamic>> _pendingOfflineRecords =
      const <Map<String, dynamic>>[];
  bool _isSyncingOfflineQueue = false;
  bool _reminderEnabled = true;
  int _reminderLeadMinutes = 15;
  String _lastEvaluatedReminderKey = '';

  DateTime _nowWita() => DateTime.now().toUtc().add(const Duration(hours: 8));
  DateTime _toWita(DateTime dt) => dt.toUtc().add(const Duration(hours: 8));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedHari = _getTodayDayNameForFilter();
    _riwayatScrollController.addListener(_handleRiwayatScroll);
    _securitySub = SecuritySettingsService.watchSettings().listen((settings) {
      if (mounted) {
        setState(() => _securitySettings = settings);
      }
    });
    _refreshGpsStatus();
    _loadPendingOfflineQueue();
    _loadReminderPreferences();
  }

  Future<void> _loadReminderPreferences() async {
    final bool enabled = await ScheduleReminderService.isReminderEnabled();
    final int lead = await ScheduleReminderService.getLeadMinutes();
    if (!mounted) return;
    if (enabled != _reminderEnabled || lead != _reminderLeadMinutes) {
      setState(() {
        _reminderEnabled = enabled;
        _reminderLeadMinutes = lead;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadPendingOfflineQueue();
      _loadReminderPreferences();
    }
  }

  Future<void> _manualSyncOfflineQueue() async {
    if (_isSyncingOfflineQueue) return;
    setState(() => _isSyncingOfflineQueue = true);
    try {
      final OfflineSyncResult res = await LocalQueueService.syncAllPending();
      await _loadPendingOfflineQueue(runSyncFirst: false);
      if (!mounted) return;
      final String msg = !res.hadInternet
          ? 'Koneksi internet belum tersedia. Data tetap aman di perangkat.'
          : (res.totalSynced > 0
              ? 'Berhasil menyinkronkan ${res.totalSynced} presensi offline ke server.'
              : (res.remaining > 0
                  ? 'Sebagian data masih menunggu koneksi stabil (${res.remaining} tertunda).'
                  : 'Seluruh presensi sudah tersinkron.'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: res.totalSynced > 0 ? greenSuccess : navyDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            msg,
            style: AppTypography.subtitle(color: Colors.white),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSyncingOfflineQueue = false);
    }
  }

  Future<void> _loadPendingOfflineQueue({bool runSyncFirst = true}) async {
    try {
      // Otomatis sinkronkan seluruh antrean presensi offline (Selfie GPS + QR Darurat) bila online
      if (runSyncFirst) {
        await LocalQueueService.syncAllPending();
      }

      final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final List<Map<String, dynamic>> rows =
          await LocalQueueService.getPendingData();
      final List<Map<String, dynamic>> normalized = <Map<String, dynamic>>[];
      for (final Map<String, dynamic> row in rows) {
        final String rowUid = (row['student_uid'] ?? '').toString().trim();
        if (currentUid.isNotEmpty &&
            rowUid.isNotEmpty &&
            rowUid != currentUid) {
          continue;
        }
        final String sid = (row['session_id'] ?? '').toString().trim();
        final String tsRaw = (row['timestamp'] ?? '').toString().trim();
        final DateTime parsed = DateTime.tryParse(tsRaw) ?? DateTime.now();
        final DateTime wita = _toWita(parsed);
        final double? lat = row['latitude'] is num
            ? (row['latitude'] as num).toDouble()
            : double.tryParse((row['latitude'] ?? '').toString());
        final double? lng = row['longitude'] is num
            ? (row['longitude'] as num).toDouble()
            : double.tryParse((row['longitude'] ?? '').toString());
        String distLabel = '';
        if (lat != null && lng != null) {
          final double distMeters = Geolocator.distanceBetween(
            lat,
            lng,
            schoolLat,
            schoolLng,
          );
          distLabel = _formatDistanceIndonesian(distMeters);
        }
        normalized.add(<String, dynamic>{
          'sessionId': sid,
          'scheduleId': '',
          'tanggalKey': _formatDateKey(wita),
          'status': 'Hadir',
          'sortTime': parsed,
          'gpsDistanceLabel': distLabel,
          'gpsAccuracyLabel': '',
          'localPhotoPath': (row['image_path'] ?? '').toString().trim(),
          'photoUrl': '',
          'photoBase64': '',
          'attachmentName': '',
          'verificationStatus': '',
          'catatan': '',
          'isDailyLeave': false,
          'isLeaveRequest': false,
          'isPendingSync': true,
        });
      }

      // Gabungkan juga antrean QR Darurat offline yang masih menunggu koneksi
      final List<Map<String, dynamic>> pendingQrRows =
          await LocalQueueService.getPendingQrAttendances();
      for (final Map<String, dynamic> row in pendingQrRows) {
        final String rowUid = (row['student_uid'] ?? '').toString().trim();
        if (currentUid.isNotEmpty &&
            rowUid.isNotEmpty &&
            rowUid != currentUid) {
          continue;
        }
        final String sid = (row['session_id'] ?? '').toString().trim();
        final String tsRaw = (row['recorded_at'] ?? '').toString().trim();
        final DateTime parsed = DateTime.tryParse(tsRaw) ?? DateTime.now();
        final DateTime wita = _toWita(parsed);
        normalized.add(<String, dynamic>{
          'sessionId': sid,
          'scheduleId': '',
          'tanggalKey': (row['tanggal_key'] ?? _formatDateKey(wita)).toString(),
          'status': 'Hadir',
          'sortTime': parsed,
          'gpsDistanceLabel': 'QR Darurat (Offline)',
          'gpsAccuracyLabel': '',
          'localPhotoPath': '',
          'photoUrl': '',
          'photoBase64': '',
          'attachmentName': '',
          'verificationStatus': '',
          'catatan': 'Presensi QR Darurat menunggu sinkronisasi internet',
          'isDailyLeave': false,
          'isLeaveRequest': false,
          'isPendingSync': true,
        });
      }

      if (!mounted) return;
      setState(() => _pendingOfflineRecords = normalized);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.stopListening();
    _riwayatScrollController
      ..removeListener(_handleRiwayatScroll)
      ..dispose();
    _securitySub?.cancel();
    super.dispose();
  }

  void _handleRiwayatScroll() {
    if (!_riwayatScrollController.hasClients) return;
    final ScrollPosition position = _riwayatScrollController.position;
    final ScrollDirection direction = position.userScrollDirection;
    final double offset = position.pixels;

    if (offset <= 16 || direction == ScrollDirection.forward) {
      if (!_isRiwayatFabExtended && mounted) {
        setState(() => _isRiwayatFabExtended = true);
      }
    } else if (direction == ScrollDirection.reverse && offset > 24) {
      if (_isRiwayatFabExtended && mounted) {
        setState(() => _isRiwayatFabExtended = false);
      }
    }
  }

  bool _isGenericSubjectPlaceholder(String raw) {
    final String lower = raw.trim().toLowerCase();
    return lower.isEmpty ||
        lower == '-' ||
        lower == 'mata pelajaran' ||
        lower == 'izin harian' ||
        lower == 'sakit harian' ||
        lower == _allSubjectsLeaveOption.toLowerCase() ||
        lower == _legacyAllSubjectsLeaveOption.toLowerCase();
  }

  /// Mengambil daftar mata pelajaran secara dinamis HANYA dari jadwal aktif
  /// milik kelas siswa tersebut (unik case-insensitive, terurut alfabetis A–Z).
  List<String> _collectStudentClassSubjects({
    required List<Map<String, dynamic>> allSchedules,
  }) {
    final Map<String, String> byLower = <String, String>{};
    for (final Map<String, dynamic> sched in allSchedules) {
      final String clean = (sched['mapel'] ?? '').toString().trim();
      if (!_isGenericSubjectPlaceholder(clean)) {
        byLower.putIfAbsent(clean.toLowerCase(), () => clean);
      }
    }
    final List<String> result = byLower.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return result;
  }

  Set<int> _collectScheduledWeekdays(List<Map<String, dynamic>> allSchedules) {
    final Set<int> weekdays = <int>{};
    for (final Map<String, dynamic> sched in allSchedules) {
      final String day = (sched['hari'] ?? '').toString().trim().toLowerCase();
      switch (day) {
        case 'senin':
          weekdays.add(DateTime.monday);
          break;
        case 'selasa':
          weekdays.add(DateTime.tuesday);
          break;
        case 'rabu':
          weekdays.add(DateTime.wednesday);
          break;
        case 'kamis':
          weekdays.add(DateTime.thursday);
          break;
        case 'jumat':
        case "jum'at":
          weekdays.add(DateTime.friday);
          break;
      }
    }
    return weekdays;
  }

  String _getTodayDayNameForFilter() {
    final int weekday = _nowWita().weekday;
    if (weekday >= 1 && weekday <= 5) {
      return _daftarHari[weekday - 1];
    }
    return 'Senin';
  }

  String _dayNameFromDate(DateTime date) {
    const List<String> days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    return days[date.weekday - 1];
  }

  Future<void> _refreshGpsStatus() async {
    if (mounted) {
      setState(() {
        _isCheckingGps = true;
      });
    }

    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _isCheckingGps = false;
          _gpsReady = false;
          _gpsPermissionDenied = true;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _isCheckingGps = false;
          _gpsReady = false;
          _gpsPermissionDenied = true;
        });
        return;
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(const Duration(seconds: 8));

      final double distance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        schoolLat,
        schoolLng,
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
        _isCheckingGps = false;
        _gpsReady = true;
        _gpsPermissionDenied = false;
        _isMockLocation = mocked;
        _distanceToSchool = distance;
        _gpsAccuracy = position.accuracy;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingGps = false;
        _gpsReady = false;
      });
    }
  }

  String _formatCleanStudentName(String rawName, String email) {
    String source = rawName.trim();
    if (source.isEmpty || source.contains('@')) {
      source = email.isNotEmpty ? email.split('@').first : 'Siswa';
    }
    final String spaced = source.replaceAll('.', ' ').replaceAll('_', ' ');
    final String formatted = spaced
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1).toLowerCase())
        .join(' ');
    return formatted.isNotEmpty ? formatted : 'Siswa';
  }

  String _formatKelasDisplay(String rawKelas) {
    final String cleaned = rawKelas.trim();
    if (cleaned.isEmpty || cleaned == '-') return 'Kelas Belum Diatur';
    if (cleaned.toLowerCase().startsWith('kelas ')) {
      return cleaned;
    }
    return 'Kelas $cleaned';
  }

  String _normalizeClassName(String rawKelas) {
    return rawKelas
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  double _safePercentage(int part, int total) {
    if (total <= 0) return 0.0;
    final double val = (part / total) * 100.0;
    if (val.isNaN || val.isInfinite) return 0.0;
    return val.clamp(0.0, 100.0);
  }

  double _safeProgress(double percentage) {
    if (percentage.isNaN || percentage.isInfinite) return 0.0;
    return (percentage / 100.0).clamp(0.0, 1.0);
  }

  String _formatDateTimeHistory(dynamic timestampValue) {
    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    DateTime? dt;
    if (timestampValue is Timestamp) {
      dt = timestampValue.toDate();
    } else if (timestampValue is DateTime) {
      dt = timestampValue;
    }
    if (dt == null) {
      return 'Waktu tidak tercatat';
    }
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = months[dt.month - 1];
    final String hour = dt.hour.toString().padLeft(2, '0');
    final String minute = dt.minute.toString().padLeft(2, '0');
    return '$day $month ${dt.year} • $hour:$minute WITA';
  }

  DateTime _extractSortTime(dynamic timestampValue) {
    if (timestampValue is Timestamp) return timestampValue.toDate();
    if (timestampValue is DateTime) return timestampValue;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  IconData _subjectIcon(String subjectName) {
    final String lower = subjectName.toLowerCase();
    if (lower.contains('matematika')) return Icons.calculate_rounded;
    if (lower.contains('fisika')) return Icons.science_outlined;
    if (lower.contains('kimia')) return Icons.biotech_rounded;
    if (lower.contains('biologi')) return Icons.eco_rounded;
    if (lower.contains('informatika') || lower.contains('komputer')) {
      return Icons.computer_rounded;
    }
    if (lower.contains('inggris') || lower.contains('indonesia')) {
      return Icons.menu_book_rounded;
    }
    if (lower.contains('sejarah') || lower.contains('pkn')) {
      return Icons.account_balance_rounded;
    }
    if (lower.contains('olahraga') || lower.contains('pjok')) {
      return Icons.sports_soccer_rounded;
    }
    return Icons.menu_book_rounded;
  }

  Color _subjectIconColor(String subjectName) {
    final String lower = subjectName.toLowerCase();
    if (lower.contains('biologi')) return greenSuccess;
    if (lower.contains('kimia')) return const Color(0xFF0284C7);
    if (lower.contains('fisika')) return brightBlue;
    return brightBlue;
  }

  int? _parseHourMinuteToMinutes(String timeStr) {
    final RegExpMatch? match =
        RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(timeStr);
    if (match == null) return null;
    final int? h = int.tryParse(match.group(1) ?? '');
    final int? m = int.tryParse(match.group(2) ?? '');
    if (h == null || m == null) return null;
    return (h * 60) + m;
  }

  bool _isSameCalendarDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _isSessionDocFromToday(Map<String, dynamic> data) {
    final DateTime nowWita = _nowWita();
    final String todayKey = _formatDateKey(nowWita);
    final String docKey = (data['tanggalKey'] ?? '').toString().trim();
    if (docKey.isNotEmpty) {
      return docKey == todayKey;
    }
    final dynamic ts = data['openedAt'] ??
        data['waktu_buka'] ??
        data['created_at'] ??
        data['closedAt'] ??
        data['closed_at'];
    if (ts is Timestamp) {
      return _isSameCalendarDay(_toWita(ts.toDate()), nowWita);
    }
    if (ts is DateTime) {
      return _isSameCalendarDay(_toWita(ts), nowWita);
    }
    if (data['isActive'] == true) return true;
    final String sesiSt =
        (data['status_sesi'] ?? '').toString().toLowerCase().trim();
    final String st = (data['status'] ?? '').toString().toLowerCase().trim();
    return sesiSt == 'aktif' || st == 'aktif' || st == 'dibuka';
  }

  bool _isSessionDocLive(Map<String, dynamic> data) {
    if (data['isActive'] == true) return true;
    if (data['isActive'] == false) return false;
    final String sesiSt =
        (data['status_sesi'] ?? '').toString().toLowerCase().trim();
    final String st = (data['status'] ?? '').toString().toLowerCase().trim();
    return sesiSt == 'aktif' || st == 'aktif' || st == 'dibuka';
  }

  bool _isSessionDocClosed(Map<String, dynamic> data) {
    if (data['isActive'] == false) return true;
    final String sesiSt =
        (data['status_sesi'] ?? '').toString().toLowerCase().trim();
    final String st = (data['status'] ?? '').toString().toLowerCase().trim();
    return sesiSt == 'ditutup' || st == 'ditutup' || st == 'selesai';
  }

  String _formatScheduleTimeRange({
    required String rawWaktu,
    required String startRaw,
    required String endRaw,
  }) {
    final String startClean = startRaw
        .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
        .trim();
    final String endClean =
        endRaw.replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '').trim();
    if (startClean.isNotEmpty && endClean.isNotEmpty) {
      return '$startClean - $endClean WITA';
    }
    if (rawWaktu.trim().isNotEmpty) {
      return rawWaktu.trim();
    }
    if (startClean.isNotEmpty) {
      return '$startClean WITA';
    }
    return '-';
  }

  void _openTab(int index) {
    setState(() {
      if (index == 1 && _currentIndex != 1) {
        _selectedHari = _getTodayDayNameForFilter();
      }
      if (index == 2 && _currentIndex != 2) {
        _isRiwayatFabExtended = true;
      }
      _currentIndex = index;
    });
  }

  void _bukaHalamanPresensi({
    String? subject,
    String? className,
    String? sessionId,
    String? scheduleId,
    String? room,
    String? teacherName,
    String? sessionTime,
  }) {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PresenceScreen(
          isTeacher: false,
          subject: subject,
          subjectName: subject,
          className: className,
          sessionId: sessionId,
          scheduleId: scheduleId,
          room: room,
          teacherName: teacherName,
          sessionTime: sessionTime,
          scheduleTime: sessionTime,
        ),
      ),
    ).then((dynamic result) {
      _refreshGpsStatus();
      _loadPendingOfflineQueue();
      if (result == true && mounted) {
        setState(() {});
      }
    });
  }

  void _openReportIssueScreen({
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
  }) {
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportIssueScreen(
          role: 'siswa',
          uid: uid,
          nama: namaLengkap,
          idNumber: nisnSiswa,
          extraInfo: kelasSiswa,
        ),
      ),
    );
  }

  String _formatDateKey(DateTime date) {
    final String y = date.year.toString().padLeft(4, '0');
    final String m = date.month.toString().padLeft(2, '0');
    final String d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatFullIndonesianDate(DateTime date) {
    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final String dayName = _dayNameFromDate(date);
    final String dayNum = date.day.toString().padLeft(2, '0');
    final String month = months[date.month - 1];
    return '$dayName, $dayNum $month ${date.year}';
  }

  String _normalizeAttendanceStatusDisplay(String rawStatus) {
    final String lower = rawStatus.trim().toLowerCase();
    if (lower == 'hadir') return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpha' || lower == 'alpa') return 'Alpa';
    return rawStatus.trim().isNotEmpty ? rawStatus.trim() : 'Hadir';
  }

  Future<void> _showAjukanIzinSheet({
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
    required List<String> availableSubjects,
    required Set<int> scheduledWeekdays,
    String? initialSubject,
  }) async {
    String resolvedKelas = kelasSiswa.trim();
    if ((resolvedKelas.isEmpty || resolvedKelas == '-') && uid.isNotEmpty) {
      try {
        final DocumentSnapshot<Map<String, dynamic>> userDoc =
            await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get()
                .timeout(const Duration(seconds: 4));
        final Map<String, dynamic>? uData = userDoc.data();
        if (uData != null) {
          final String fetched =
              (uData['kelas'] ?? uData['className'] ?? uData['class'] ?? '')
                  .toString()
                  .trim();
          if (fetched.isNotEmpty && fetched != '-') {
            resolvedKelas = fetched;
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;

    final ({String status, String jenis, String mapel, DateTime date})? result =
        await Navigator.of(context, rootNavigator: true)
            .push<({String status, String jenis, String mapel, DateTime date})>(
      MaterialPageRoute<
          ({String status, String jenis, String mapel, DateTime date})>(
        builder: (_) => _StudentLeaveRequestPage(
          uid: uid,
          namaLengkap: namaLengkap,
          nisnSiswa: nisnSiswa,
          resolvedKelas: resolvedKelas,
          availableSubjects: availableSubjects,
          scheduledWeekdays: scheduledWeekdays,
          initialSubject: initialSubject,
          formatKelasDisplay: _formatKelasDisplay,
          formatFullIndonesianDate: _formatFullIndonesianDate,
          formatDateKey: _formatDateKey,
          normalizeClassName: _normalizeClassName,
          isSessionDocFromToday: _isSessionDocFromToday,
        ),
      ),
    );

    if (!mounted || result == null) return;
    if (result.status == 'duplicate') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: orangeWarning,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Anda sudah mengajukan Izin/Sakit untuk tanggal dan mata pelajaran tersebut.',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } else if (result.status == 'submitted') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Pengajuan ${result.jenis} (${result.mapel}) untuk ${_formatFullIndonesianDate(result.date)} berhasil dikirim dan tercatat.',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
  }

  String _extractVerificationStatus(
    Map<String, dynamic> raw,
    String normalizedStatus,
  ) {
    if (normalizedStatus != 'Izin' && normalizedStatus != 'Sakit') return '';
    final String rawSt = (raw['status_verifikasi'] ??
            raw['statusVerifikasi'] ??
            raw['status_pengajuan'] ??
            raw['statusPengajuan'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();
    if (rawSt == 'disetujui' ||
        rawSt == 'approved' ||
        rawSt == 'diterima' ||
        rawSt == 'terverifikasi') {
      return 'Disetujui';
    }
    if (rawSt == 'ditolak' || rawSt == 'rejected') {
      return 'Ditolak';
    }
    return 'Menunggu';
  }

  String _extractPhotoOrAttachmentUrl(Map<String, dynamic> raw) {
    const List<String> urlKeys = <String>[
      'foto_url',
      'photoUrl',
      'photo_url',
      'selfie_url',
      'selfieUrl',
      'image_url',
      'imageUrl',
      'lampiran_url',
      'lampiranUrl',
      'attachment_url',
      'attachmentUrl',
      'bukti_url',
      'buktiUrl',
    ];
    for (final String key in urlKeys) {
      final String val = (raw[key] ?? '').toString().trim();
      if (val.startsWith('http://') || val.startsWith('https://')) {
        return val;
      }
    }
    return '';
  }

  String _extractImageBase64(Map<String, dynamic> raw) {
    const List<String> b64Keys = <String>[
      'foto_base64',
      'photoBase64',
      'selfie_base64',
      'lampiran_base64',
      'attachment_base64',
      'bukti_base64',
    ];
    for (final String key in b64Keys) {
      final String val = (raw[key] ?? '').toString().trim();
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  String _normalizeHHmmKey(String raw) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (m == null) return '';
    final String h = (m.group(1) ?? '00').padLeft(2, '0');
    final String min = (m.group(2) ?? '00').padLeft(2, '0');
    return '$h:$min';
  }

  DateTime? _extractOptionalDateTime(dynamic timestampValue) {
    if (timestampValue is Timestamp) return timestampValue.toDate();
    if (timestampValue is DateTime &&
        timestampValue.millisecondsSinceEpoch > 0) {
      return timestampValue;
    }
    return null;
  }

  String _extractCloseDeadlineLabel(Map<String, dynamic> data) {
    final dynamic rawDeadline = data['batasWaktu'] ??
        data['batas_waktu'] ??
        data['expireAt'] ??
        data['expire_at'];
    if (rawDeadline is Timestamp) {
      final DateTime wita = _toWita(rawDeadline.toDate());
      return '${wita.hour.toString().padLeft(2, '0')}:${wita.minute.toString().padLeft(2, '0')}';
    }
    if (rawDeadline is DateTime) {
      final DateTime wita = _toWita(rawDeadline);
      return '${wita.hour.toString().padLeft(2, '0')}:${wita.minute.toString().padLeft(2, '0')}';
    }
    final String textDeadline = (rawDeadline ??
            data['waktu_tutup'] ??
            data['jamSelesai'] ??
            data['jam_selesai'] ??
            '')
        .toString()
        .trim();
    return _normalizeHHmmKey(textDeadline);
  }

  String _formatClockHHmmWita(DateTime? dt) {
    if (dt == null || dt.millisecondsSinceEpoch <= 0) return '';
    final DateTime wita = _toWita(dt);
    final String h = wita.hour.toString().padLeft(2, '0');
    final String m = wita.minute.toString().padLeft(2, '0');
    return '$h:$m WITA';
  }

  bool _isRecordFromToday(
      Map<String, dynamic> rec, String todayKey, DateTime nowWita) {
    final String recKey = (rec['tanggalKey'] ?? '').toString().trim();
    if (recKey.isNotEmpty) return recKey == todayKey;
    final DateTime? recDt =
        rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
    return recDt != null &&
        recDt.millisecondsSinceEpoch > 0 &&
        _isSameCalendarDay(_toWita(recDt), nowWita);
  }

  /// Mencari catatan kehadiran/izin siswa untuk 1 sesi spesifik hari ini
  /// dengan prioritas `sessionId` -> antrean offline -> `scheduleId` ->
  /// izin harian -> fallback `mapel + jamMulai` (anti-tertukar untuk mapel ganda).
  Map<String, dynamic>? _findMatchingTodayAttendanceRecord({
    required List<Map<String, dynamic>> todayFirestoreRecords,
    required List<Map<String, dynamic>> todayOfflineRecords,
    required String sessionId,
    required String scheduleId,
    required String subjectName,
    required String startTime,
    required String endTime,
    required bool hasDuplicateSubjectToday,
  }) {
    final String cleanSid = sessionId.trim();
    final String cleanSchedId = scheduleId.trim();
    final String mapelLower = subjectName.trim().toLowerCase();
    final String normStart = _normalizeHHmmKey(startTime);

    // 1. Prioritas utama: catatan Firestore dengan `sessionId` persis sama
    if (cleanSid.isNotEmpty) {
      for (final Map<String, dynamic> rec in todayFirestoreRecords) {
        if ((rec['sessionId'] ?? '').toString().trim() == cleanSid) {
          return rec;
        }
      }
      // 1b. Cek antrean lokal offline (LocalQueueService) dengan `sessionId` sama
      for (final Map<String, dynamic> off in todayOfflineRecords) {
        if ((off['sessionId'] ?? '').toString().trim() == cleanSid) {
          return off;
        }
      }
    }

    // 2. Prioritas kedua: catatan Firestore dengan `scheduleId` persis sama
    if (cleanSchedId.isNotEmpty) {
      for (final Map<String, dynamic> rec in todayFirestoreRecords) {
        if ((rec['scheduleId'] ?? '').toString().trim() == cleanSchedId) {
          return rec;
        }
      }
    }

    // 3. Izin / Sakit harian (satu hari penuh) berlaku untuk seluruh sesi hari ini
    for (final Map<String, dynamic> rec in todayFirestoreRecords) {
      final String st = (rec['status'] ?? '').toString().trim();
      if (rec['isDailyLeave'] == true && (st == 'Izin' || st == 'Sakit')) {
        return rec;
      }
    }

    // 4. Fallback dokumen lama tanpa `sessionId`/`scheduleId`:
    //    cocokkan `mapel + jamMulai` dulu, atau pengajuan izin khusus mapel.
    final int? slotStartMin = _parseHourMinuteToMinutes(startTime);
    final int? slotEndMin = _parseHourMinuteToMinutes(endTime);

    Map<String, dynamic>? subjectLeaveFallback;
    Map<String, dynamic>? legacySubjectFallback;

    for (final Map<String, dynamic> rec in todayFirestoreRecords) {
      final String recSid = (rec['sessionId'] ?? '').toString().trim();
      final String recSchedId = (rec['scheduleId'] ?? '').toString().trim();
      // Jangan pernah mengambil catatan yang sudah terikat ke sesi/jadwal berbeda
      if (recSid.isNotEmpty && cleanSid.isNotEmpty && recSid != cleanSid) {
        continue;
      }
      if (recSchedId.isNotEmpty &&
          cleanSchedId.isNotEmpty &&
          recSchedId != cleanSchedId) {
        continue;
      }

      final String recMapelLower =
          (rec['mapel'] ?? '').toString().trim().toLowerCase();
      if (recMapelLower != mapelLower) continue;

      final String recStart =
          _normalizeHHmmKey((rec['waktuMulai'] ?? '').toString());
      if (normStart.isNotEmpty &&
          recStart.isNotEmpty &&
          recStart == normStart) {
        return rec;
      }

      if (rec['isLeaveRequest'] == true &&
          recSid.isEmpty &&
          recSchedId.isEmpty) {
        subjectLeaveFallback ??= rec;
        continue;
      }

      // Jika hanya ada 1 slot mapel tersebut hari ini, atau waktu absen jatuh di rentang slot ini
      if (recSid.isEmpty && recSchedId.isEmpty) {
        if (!hasDuplicateSubjectToday) {
          legacySubjectFallback ??= rec;
        } else if (slotStartMin != null && slotEndMin != null) {
          final DateTime? recDt =
              rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
          if (recDt != null && recDt.millisecondsSinceEpoch > 0) {
            final DateTime recWita = _toWita(recDt);
            final int recMin = (recWita.hour * 60) + recWita.minute;
            if (recMin >= slotStartMin - 15 && recMin <= slotEndMin + 15) {
              legacySubjectFallback ??= rec;
            }
          }
        }
      }
    }

    return subjectLeaveFallback ?? legacySubjectFallback;
  }

  /// Membangun seluruh jadwal kelas siswa + status sesi hari ini + bukti
  /// kehadiran secara terpadu dengan pencocokan `scheduleId` terlebih dahulu
  /// (anti-tertukar untuk 2 sesi mapel sama di hari yang sama).
  ({
    List<Map<String, dynamic>> rawSchedules,
    List<StudentScheduleSessionDetail> scheduleDetails,
    List<StudentScheduleSessionDetail> activeSessionDetails,
  }) _resolveUnifiedStudentScheduleData({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> sessionDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> scheduleDocs,
    required String kelasSiswa,
    required String kelasDisplay,
    required List<Map<String, dynamic>> attendanceList,
  }) {
    final String normalizedStudentClass = _normalizeClassName(kelasSiswa);
    final DateTime nowWita = _nowWita();
    final String todayKey = _formatDateKey(nowWita);
    final String actualTodayName = _dayNameFromDate(nowWita);

    bool matchesStudentClass(String rawDocClass) {
      if (normalizedStudentClass.isEmpty || normalizedStudentClass == '-') {
        return false;
      }
      final String normDoc = _normalizeClassName(rawDocClass);
      if (normDoc.isEmpty || normDoc == '-') return false;
      return normDoc == normalizedStudentClass;
    }

    final List<Map<String, dynamic>> todayFirestoreRecords = attendanceList
        .where((rec) => _isRecordFromToday(rec, todayKey, nowWita))
        .toList();
    final List<Map<String, dynamic>> todayOfflineRecords =
        _pendingOfflineRecords
            .where((rec) => _isRecordFromToday(rec, todayKey, nowWita))
            .toList();

    // 1. Kumpulkan seluruh sesi hari ini (AKTIF & DITUTUP) milik kelas siswa
    final List<Map<String, dynamic>> todaySessions = <Map<String, dynamic>>[];
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in sessionDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass = (data['kelas'] ?? '').toString().trim();
      if (!matchesStudentClass(docClass)) continue;
      if (!_isSessionDocFromToday(data)) continue;

      final String mapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              'Mata Pelajaran')
          .toString()
          .trim();
      if (mapel.isEmpty) continue;

      final bool isActive = _isSessionDocLive(data);
      final bool isClosed = !isActive && _isSessionDocClosed(data);
      final String guru = (data['guru_nama'] ??
              data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              '')
          .toString()
          .trim();
      final String rawRuang = (data['ruang'] ??
              data['ruangan'] ??
              (docClass.isNotEmpty ? docClass : kelasSiswa))
          .toString()
          .trim();
      final String cleanRoom = ScheduleFormatHelper.formatCleanRoomName(
        rawRuang,
        fallbackKelas: kelasSiswa,
      );
      final String waktuMulai =
          (data['jamMulai'] ?? data['waktu_mulai'] ?? data['jam_mulai'] ?? '')
              .toString()
              .trim();
      final String waktuSelesai = (data['jamSelesai'] ??
              data['waktu_tutup'] ??
              data['jam_selesai'] ??
              data['jam_tutup'] ??
              data['waktu_selesai'] ??
              '')
          .toString()
          .trim();
      final String waktuLabel = _formatScheduleTimeRange(
        rawWaktu: (data['waktu'] ?? '').toString(),
        startRaw: waktuMulai,
        endRaw: waktuSelesai,
      );
      final int pertemuanKe = int.tryParse(
            (data['pertemuanKe'] ?? data['pertemuan_ke'] ?? '').toString(),
          ) ??
          1;
      final DateTime? openedAt = _extractOptionalDateTime(
        data['openedAt'] ?? data['waktu_buka'] ?? data['created_at'],
      );
      final DateTime? closedAt = _extractOptionalDateTime(
        data['closedAt'] ?? data['closed_at'],
      );
      final String kategoriJadwal =
          (data['kategori_jadwal'] ?? data['kategoriJadwal'] ?? '')
              .toString()
              .trim();

      todaySessions.add(<String, dynamic>{
        'sessionId': doc.id,
        'scheduleId':
            (data['scheduleId'] ?? data['schedule_id'] ?? '').toString().trim(),
        'mapel': mapel,
        'guru': guru,
        'rawRuang': rawRuang,
        'cleanRoom': cleanRoom,
        'kategoriJadwal': kategoriJadwal,
        'waktu': waktuLabel,
        'waktuMulai': waktuMulai,
        'waktuSelesai': waktuSelesai,
        'pertemuanKe': pertemuanKe,
        'isActive': isActive,
        'isClosed': isClosed,
        'openedAt': openedAt,
        'closedAt': closedAt,
        'closeDeadlineLabel': _extractCloseDeadlineLabel(data),
      });
    }

    // Prioritaskan sesi aktif terlebih dahulu, lalu yang paling baru dibuka
    todaySessions.sort((a, b) {
      final bool aAct = a['isActive'] == true;
      final bool bAct = b['isActive'] == true;
      if (aAct != bAct) return aAct ? -1 : 1;
      final DateTime dtA = a['openedAt'] is DateTime
          ? a['openedAt'] as DateTime
          : DateTime.fromMillisecondsSinceEpoch(0);
      final DateTime dtB = b['openedAt'] is DateTime
          ? b['openedAt'] as DateTime
          : DateTime.fromMillisecondsSinceEpoch(0);
      return dtB.compareTo(dtA);
    });

    // 2. Kumpulkan seluruh jadwal terstruktur kelas siswa dari `schedules` / `jadwal`
    final List<Map<String, dynamic>> rawSchedules = <Map<String, dynamic>>[];
    final Set<String> seenScheduleKeys = <String>{};

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in scheduleDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass = (data['kelas'] ?? '').toString().trim();
      if (!matchesStudentClass(docClass)) continue;

      final String mapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              data['nama_mapel'] ??
              '')
          .toString()
          .trim();
      if (mapel.isEmpty) continue;

      final String rawHari = (data['hari'] ?? '').toString().trim();
      if (rawHari.isEmpty) continue;
      final String hari = _daftarHari.firstWhere(
        (h) => h.toLowerCase() == rawHari.toLowerCase(),
        orElse: () => rawHari,
      );

      final String guru = (data['guru_nama'] ??
              data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              '')
          .toString()
          .trim();
      final String kategoriJadwal =
          (data['kategori_jadwal'] ?? data['kategoriJadwal'] ?? '')
              .toString()
              .trim();
      final String ruang = (data['ruangan'] ??
              data['ruang'] ??
              (docClass.isNotEmpty ? docClass : kelasSiswa))
          .toString()
          .trim();
      final String waktuMulai =
          (data['jamMulai'] ?? data['jam_mulai'] ?? data['waktu_mulai'] ?? '')
              .toString()
              .trim();
      final String waktuSelesai = (data['jamSelesai'] ??
              data['jam_selesai'] ??
              data['waktu_tutup'] ??
              data['jam_tutup'] ??
              data['waktu_selesai'] ??
              '')
          .toString()
          .trim();
      final String waktuLabel = _formatScheduleTimeRange(
        rawWaktu: (data['waktu'] ?? '').toString(),
        startRaw: waktuMulai,
        endRaw: waktuSelesai,
      );

      final String dedupKey =
          '${hari.toLowerCase()}|${mapel.toLowerCase()}|${_normalizeHHmmKey(waktuMulai)}|${ruang.toLowerCase()}';
      if (seenScheduleKeys.contains(dedupKey)) continue;
      seenScheduleKeys.add(dedupKey);

      rawSchedules.add(<String, dynamic>{
        'scheduleDocId': doc.id,
        'mapel': mapel,
        'guru': guru,
        'kategoriJadwal': kategoriJadwal,
        'ruang': ruang.isNotEmpty ? ruang : kelasSiswa,
        'hari': hari,
        'waktu': waktuLabel,
        'waktuMulai': waktuMulai,
        'waktuSelesai': waktuSelesai,
      });
    }

    // Urutkan seluruh jadwal kronologis dari pagi ke siang
    rawSchedules.sort((a, b) {
      final int aMin = _parseHourMinuteToMinutes(
            (a['waktuMulai'] ?? a['waktu'] ?? '').toString(),
          ) ??
          9999;
      final int bMin = _parseHourMinuteToMinutes(
            (b['waktuMulai'] ?? b['waktu'] ?? '').toString(),
          ) ??
          9999;
      final int cmp = aMin.compareTo(bMin);
      if (cmp != 0) return cmp;
      final int roomCmp = ScheduleFormatHelper.roomSortOrder(
        (a['ruang'] ?? '').toString(),
      ).compareTo(
        ScheduleFormatHelper.roomSortOrder((b['ruang'] ?? '').toString()),
      );
      if (roomCmp != 0) return roomCmp;
      return (a['mapel'] ?? '')
          .toString()
          .toLowerCase()
          .compareTo((b['mapel'] ?? '').toString().toLowerCase());
    });

    // Hitung frekuensi mapel hari ini agar deteksi mapel ganda akurat
    final Map<String, int> todaySubjectCounts = <String, int>{};
    final List<int> todayIndices = <int>[];
    for (int i = 0; i < rawSchedules.length; i++) {
      final String hari = (rawSchedules[i]['hari'] ?? '').toString();
      if (hari.toLowerCase() == actualTodayName.toLowerCase()) {
        todayIndices.add(i);
        final String mKey =
            (rawSchedules[i]['mapel'] ?? '').toString().trim().toLowerCase();
        todaySubjectCounts[mKey] = (todaySubjectCounts[mKey] ?? 0) + 1;
      }
    }

    // 3. Pencocokan 1-ke-1 Anti-Tertukar antara jadwal hari ini & sesi guru hari ini
    final Map<int, Map<String, dynamic>> matchedSessionByScheduleIdx =
        <int, Map<String, dynamic>>{};
    final Set<String> usedSessionIds = <String>{};

    // Pass 1: Cocokkan persis berdasarkan `scheduleId`
    for (final int idx in todayIndices) {
      final String schedDocId =
          (rawSchedules[idx]['scheduleDocId'] ?? '').toString().trim();
      if (schedDocId.isEmpty) continue;
      for (final Map<String, dynamic> sesi in todaySessions) {
        final String sid = (sesi['sessionId'] ?? '').toString().trim();
        if (sid.isEmpty || usedSessionIds.contains(sid)) continue;
        final String sSchedId = (sesi['scheduleId'] ?? '').toString().trim();
        if (sSchedId.isNotEmpty && sSchedId == schedDocId) {
          matchedSessionByScheduleIdx[idx] = sesi;
          usedSessionIds.add(sid);
          break;
        }
      }
    }

    // Pass 2: Fallback dokumen lama tanpa `scheduleId` -> cocokkan `subjectName + startTime`
    for (final int idx in todayIndices) {
      if (matchedSessionByScheduleIdx.containsKey(idx)) continue;
      final String mapelLower =
          (rawSchedules[idx]['mapel'] ?? '').toString().trim().toLowerCase();
      final String slotStart = _normalizeHHmmKey(
        (rawSchedules[idx]['waktuMulai'] ?? '').toString(),
      );
      if (mapelLower.isEmpty || slotStart.isEmpty) continue;

      for (final Map<String, dynamic> sesi in todaySessions) {
        final String sid = (sesi['sessionId'] ?? '').toString().trim();
        if (sid.isEmpty || usedSessionIds.contains(sid)) continue;
        final String sSchedId = (sesi['scheduleId'] ?? '').toString().trim();
        if (sSchedId.isNotEmpty) continue;
        final String sMapelLower =
            (sesi['mapel'] ?? '').toString().trim().toLowerCase();
        if (sMapelLower != mapelLower) continue;
        final String sStart =
            _normalizeHHmmKey((sesi['waktuMulai'] ?? '').toString());
        if (sStart.isNotEmpty && sStart == slotStart) {
          matchedSessionByScheduleIdx[idx] = sesi;
          usedSessionIds.add(sid);
          break;
        }
      }
    }

    // Pass 3: Fallback aman untuk sesi lama tanpa `scheduleId` & tanpa `jamMulai` cocok ->
    // cocokkan ke slot mapel sama yang rentang jamnya paling dekat dengan `openedAt`
    for (final Map<String, dynamic> sesi in todaySessions) {
      final String sid = (sesi['sessionId'] ?? '').toString().trim();
      if (sid.isEmpty || usedSessionIds.contains(sid)) continue;
      final String sSchedId = (sesi['scheduleId'] ?? '').toString().trim();
      if (sSchedId.isNotEmpty) continue;
      final String sMapelLower =
          (sesi['mapel'] ?? '').toString().trim().toLowerCase();

      int? bestSlotIdx;
      int bestDistance = 1 << 30;
      final DateTime? openedAt =
          sesi['openedAt'] is DateTime ? sesi['openedAt'] as DateTime : null;
      final int? openedMin = openedAt != null
          ? (_toWita(openedAt).hour * 60) + _toWita(openedAt).minute
          : null;

      for (final int idx in todayIndices) {
        if (matchedSessionByScheduleIdx.containsKey(idx)) continue;
        final String slotMapelLower =
            (rawSchedules[idx]['mapel'] ?? '').toString().trim().toLowerCase();
        if (slotMapelLower != sMapelLower) continue;

        if (openedMin == null) {
          bestSlotIdx = idx;
          break;
        }
        final int? startMin = _parseHourMinuteToMinutes(
          (rawSchedules[idx]['waktuMulai'] ?? '').toString(),
        );
        final int? endMin = _parseHourMinuteToMinutes(
          (rawSchedules[idx]['waktuSelesai'] ?? '').toString(),
        );
        if (startMin != null &&
            endMin != null &&
            openedMin >= startMin - 15 &&
            openedMin <= endMin + 15) {
          bestSlotIdx = idx;
          break;
        }
        final int dist = startMin != null ? (openedMin - startMin).abs() : 9999;
        if (dist < bestDistance) {
          bestDistance = dist;
          bestSlotIdx = idx;
        }
      }

      if (bestSlotIdx != null) {
        matchedSessionByScheduleIdx[bestSlotIdx] = sesi;
        usedSessionIds.add(sid);
      }
    }

    StudentScheduleSessionDetail buildDetail({
      required String scheduleId,
      required String mapel,
      required String rawGuru,
      required String kategoriJadwal,
      required String rawRuang,
      required String hari,
      required String waktuMulai,
      required String waktuSelesai,
      required String waktuLabel,
      required bool isToday,
      bool hasDuplicateSubjectToday = false,
      Map<String, dynamic>? matchedSession,
      Map<String, dynamic>? matchedRecord,
    }) {
      final String effectiveRawGuru = rawGuru.trim().isNotEmpty
          ? rawGuru.trim()
          : (matchedSession?['guru'] ?? '').toString().trim();
      final ScheduleTeacherDisplay teacherInfo =
          ScheduleFormatHelper.formatTeacherInfo(effectiveRawGuru);
      final String categoryLabel = ScheduleFormatHelper.resolveCategoryLabel(
        kategoriJadwal: kategoriJadwal,
        ruangan: rawRuang,
      );
      final String cleanRoom = ScheduleFormatHelper.formatCleanRoomName(
        rawRuang,
        fallbackKelas: kelasSiswa,
      );

      final String attStatus =
          isToday ? (matchedRecord?['status'] ?? '').toString().trim() : '';
      final DateTime? recordedAt =
          isToday && matchedRecord?['sortTime'] is DateTime
              ? matchedRecord!['sortTime'] as DateTime
              : null;
      final String recordedWita =
          attStatus == 'Hadir' ? _formatClockHHmmWita(recordedAt) : '';

      return StudentScheduleSessionDetail(
        scheduleId: scheduleId,
        subjectName: mapel,
        subjectIcon: _subjectIcon(mapel),
        subjectIconColor: _subjectIconColor(mapel),
        classNameDisplay: kelasDisplay,
        categoryLabel: categoryLabel,
        cleanRoomName: cleanRoom,
        teacherLabel: teacherInfo.label,
        isTeacherLinked: teacherInfo.isLinked,
        teacherRawName: effectiveRawGuru,
        dayName: hari,
        startTime: waktuMulai,
        endTime: waktuSelesai,
        timeRangeLabel: waktuLabel,
        isToday: isToday,
        sessionId: isToday
            ? (matchedSession?['sessionId'] ?? '').toString().trim()
            : '',
        isSessionActive: isToday && matchedSession?['isActive'] == true,
        isSessionClosed: isToday && matchedSession?['isClosed'] == true,
        sessionOpenedAt: isToday && matchedSession?['openedAt'] is DateTime
            ? matchedSession!['openedAt'] as DateTime
            : null,
        sessionClosedAt: isToday && matchedSession?['closedAt'] is DateTime
            ? matchedSession!['closedAt'] as DateTime
            : null,
        sessionCloseDeadlineLabel: isToday
            ? (matchedSession?['closeDeadlineLabel'] ?? '').toString().trim()
            : '',
        pertemuanKe: isToday && matchedSession?['pertemuanKe'] is int
            ? matchedSession!['pertemuanKe'] as int
            : null,
        attendanceStatus: attStatus,
        recordedAt: recordedAt,
        recordedTimeWita: recordedWita,
        gpsDistanceLabel: isToday
            ? (matchedRecord?['gpsDistanceLabel'] ?? '').toString().trim()
            : '',
        gpsAccuracyLabel: isToday
            ? (matchedRecord?['gpsAccuracyLabel'] ?? '').toString().trim()
            : '',
        isPendingSync: isToday && matchedRecord?['isPendingSync'] == true,
        reason:
            isToday ? (matchedRecord?['catatan'] ?? '').toString().trim() : '',
        verificationStatus: isToday
            ? (matchedRecord?['verificationStatus'] ?? '').toString().trim()
            : '',
        photoUrl:
            isToday ? (matchedRecord?['photoUrl'] ?? '').toString().trim() : '',
        photoBase64: isToday
            ? (matchedRecord?['photoBase64'] ?? '').toString().trim()
            : '',
        localPhotoPath: isToday
            ? (matchedRecord?['localPhotoPath'] ?? '').toString().trim()
            : '',
        attachmentName: isToday
            ? (matchedRecord?['attachmentName'] ?? '').toString().trim()
            : '',
        isDailyLeave: isToday && matchedRecord?['isDailyLeave'] == true,
        hasDuplicateSubjectToday: hasDuplicateSubjectToday,
      );
    }

    // 4. Bangun daftar StudentScheduleSessionDetail untuk seluruh jadwal
    final List<StudentScheduleSessionDetail> scheduleDetails =
        <StudentScheduleSessionDetail>[];
    for (int i = 0; i < rawSchedules.length; i++) {
      final Map<String, dynamic> item = rawSchedules[i];
      final String hari = (item['hari'] ?? '').toString();
      final bool isToday = hari.toLowerCase() == actualTodayName.toLowerCase();
      final String mapel = (item['mapel'] ?? 'Mata Pelajaran').toString();
      final String schedDocId = (item['scheduleDocId'] ?? '').toString().trim();
      final String waktuMulai = (item['waktuMulai'] ?? '').toString();
      final String waktuSelesai = (item['waktuSelesai'] ?? '').toString();
      final Map<String, dynamic>? matchedSession =
          isToday ? matchedSessionByScheduleIdx[i] : null;
      final bool hasDup =
          isToday && (todaySubjectCounts[mapel.trim().toLowerCase()] ?? 0) > 1;

      Map<String, dynamic>? matchedRecord;
      if (isToday) {
        matchedRecord = _findMatchingTodayAttendanceRecord(
          todayFirestoreRecords: todayFirestoreRecords,
          todayOfflineRecords: todayOfflineRecords,
          sessionId: (matchedSession?['sessionId'] ?? '').toString().trim(),
          scheduleId: schedDocId,
          subjectName: mapel,
          startTime: waktuMulai,
          endTime: waktuSelesai,
          hasDuplicateSubjectToday: hasDup,
        );
      }

      scheduleDetails.add(
        buildDetail(
          scheduleId: schedDocId,
          mapel: mapel,
          rawGuru: (item['guru'] ?? '').toString(),
          kategoriJadwal: (item['kategoriJadwal'] ?? '').toString(),
          rawRuang: (item['ruang'] ?? kelasSiswa).toString(),
          hari: hari,
          waktuMulai: waktuMulai,
          waktuSelesai: waktuSelesai,
          waktuLabel: (item['waktu'] ?? '-').toString(),
          isToday: isToday,
          hasDuplicateSubjectToday: hasDup,
          matchedSession: matchedSession,
          matchedRecord: matchedRecord,
        ),
      );
    }

    // 5. Bangun daftar sesi AKTIF hari ini (termasuk sesi pengganti di luar jadwal reguler)
    final List<StudentScheduleSessionDetail> activeSessionDetails =
        <StudentScheduleSessionDetail>[];
    for (final Map<String, dynamic> sesi in todaySessions) {
      if (sesi['isActive'] != true) continue;
      final String sid = (sesi['sessionId'] ?? '').toString().trim();
      final String sSchedId = (sesi['scheduleId'] ?? '').toString().trim();
      final String mapel = (sesi['mapel'] ?? 'Mata Pelajaran').toString();
      final String waktuMulai = (sesi['waktuMulai'] ?? '').toString();
      final String waktuSelesai = (sesi['waktuSelesai'] ?? '').toString();
      final bool hasDup =
          (todaySubjectCounts[mapel.trim().toLowerCase()] ?? 0) > 1;
      final Map<String, dynamic>? matchedRecord =
          _findMatchingTodayAttendanceRecord(
        todayFirestoreRecords: todayFirestoreRecords,
        todayOfflineRecords: todayOfflineRecords,
        sessionId: sid,
        scheduleId: sSchedId,
        subjectName: mapel,
        startTime: waktuMulai,
        endTime: waktuSelesai,
        hasDuplicateSubjectToday: hasDup,
      );

      activeSessionDetails.add(
        buildDetail(
          scheduleId: sSchedId,
          mapel: mapel,
          rawGuru: (sesi['guru'] ?? '').toString(),
          kategoriJadwal: (sesi['kategoriJadwal'] ?? '').toString(),
          rawRuang: (sesi['rawRuang'] ?? kelasSiswa).toString(),
          hari: actualTodayName,
          waktuMulai: waktuMulai,
          waktuSelesai: waktuSelesai,
          waktuLabel: (sesi['waktu'] ?? '-').toString(),
          isToday: true,
          hasDuplicateSubjectToday: hasDup,
          matchedSession: sesi,
          matchedRecord: matchedRecord,
        ),
      );
    }

    // Sesi yang belum dipresensi diletakkan paling atas, lalu yang paling baru dibuka
    activeSessionDetails.sort((a, b) {
      final bool aPending = a.attendanceStatus.isEmpty;
      final bool bPending = b.attendanceStatus.isEmpty;
      if (aPending != bPending) return aPending ? -1 : 1;
      final DateTime dtA =
          a.sessionOpenedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final DateTime dtB =
          b.sessionOpenedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return dtB.compareTo(dtA);
    });

    return (
      rawSchedules: rawSchedules,
      scheduleDetails: scheduleDetails,
      activeSessionDetails: activeSessionDetails,
    );
  }

  /// Memilih hingga 3 sesi untuk kartu Beranda Siswa:
  /// - Jika hari ini memiliki sesi aktif / belum seluruhnya selesai -> `Jadwal Hari Ini`
  /// - Jika hari libur atau seluruh sesi hari ini sudah selesai -> `Jadwal Terdekat`
  ({
    String title,
    bool isTodayMode,
    int todaySessionCount,
    List<StudentScheduleSessionDetail> items,
  }) _selectBerandaSchedulePreview({
    required List<StudentScheduleSessionDetail> allDetails,
    required List<StudentScheduleSessionDetail> activeSessionDetails,
  }) {
    final DateTime nowWita = _nowWita();
    final int nowMin = (nowWita.hour * 60) + nowWita.minute;

    final List<StudentScheduleSessionDetail> todayDetails =
        allDetails.where((d) => d.isToday).toList();
    final Set<String> todayMatchedSessionIds = <String>{
      for (final d in todayDetails)
        if (d.sessionId.isNotEmpty) d.sessionId,
    };
    final int extraActiveCount = activeSessionDetails
        .where((s) => !todayMatchedSessionIds.contains(s.sessionId))
        .length;
    final int todaySessionCount = todayDetails.length + extraActiveCount;

    bool isSlotStillOpenOrUpcoming(StudentScheduleSessionDetail d) {
      if (d.isSessionActive) return true;
      final String st = d.resolvedStatusLabel;
      if (st == 'Sesi Dibuka' || st == 'Terjadwal') return true;
      final int? endMin = _parseHourMinuteToMinutes(d.endTime);
      return endMin != null && nowMin <= endMin;
    }

    final bool hasActiveOrRemainingToday =
        todayDetails.isNotEmpty && todayDetails.any(isSlotStillOpenOrUpcoming);

    if (hasActiveOrRemainingToday) {
      int firstUpcomingIdx = todayDetails.indexWhere(isSlotStillOpenOrUpcoming);
      if (firstUpcomingIdx < 0) firstUpcomingIdx = 0;
      int startIdx = firstUpcomingIdx;
      if (todayDetails.length - startIdx < 3) {
        startIdx = (todayDetails.length - 3).clamp(0, todayDetails.length);
      }
      final int endIdx = (startIdx + 3).clamp(0, todayDetails.length);
      return (
        title: 'Jadwal Hari Ini',
        isTodayMode: true,
        todaySessionCount: todaySessionCount,
        items: todayDetails.sublist(startIdx, endIdx),
      );
    }

    // Hari libur / seluruh sesi hari ini sudah selesai -> cari hari sekolah terdekat
    for (int offset = 1; offset <= 7; offset++) {
      final DateTime candidateDate = nowWita.add(Duration(days: offset));
      final String candidateDay = _dayNameFromDate(candidateDate).toLowerCase();
      final List<StudentScheduleSessionDetail> dayList = allDetails
          .where((d) => d.dayName.toLowerCase() == candidateDay)
          .toList();
      if (dayList.isNotEmpty) {
        return (
          title: 'Jadwal Terdekat',
          isTodayMode: false,
          todaySessionCount: todaySessionCount,
          items: dayList.take(3).toList(),
        );
      }
    }

    return (
      title: 'Jadwal Terdekat',
      isTodayMode: false,
      todaySessionCount: todaySessionCount,
      items: allDetails.take(3).toList(),
    );
  }

  void _openScheduleDetailScreen({
    required StudentScheduleSessionDetail detail,
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
    required List<String> availableSubjects,
    required Set<int> scheduledWeekdays,
  }) {
    if (!mounted) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ScheduleSessionDetailScreen(
          initialDetail: detail,
          uid: uid,
          studentClass: kelasSiswa,
          hasDuplicateSubjectToday: detail.hasDuplicateSubjectToday,
          onRequestLeave: () => _showAjukanIzinSheet(
            uid: uid,
            namaLengkap: namaLengkap,
            nisnSiswa: nisnSiswa,
            kelasSiswa: kelasSiswa,
            availableSubjects: availableSubjects,
            scheduledWeekdays: scheduledWeekdays,
            initialSubject: availableSubjects.contains(detail.subjectName)
                ? detail.subjectName
                : null,
          ),
        ),
      ),
    ).then((_) {
      _refreshGpsStatus();
      _loadPendingOfflineQueue();
    });
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String currentUid = currentUser?.uid ?? '';
    final String currentEmail = currentUser?.email ?? '';

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: currentUid.isNotEmpty
          ? FirebaseFirestore.instance
              .collection('users')
              .doc(currentUid)
              .snapshots()
          : null,
      builder: (context, userSnapshot) {
        String rawNama = currentUser?.displayName ?? '';
        String kelasSiswa = '-';
        String nisnSiswa = '-';

        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final Map<String, dynamic>? rawUser = userSnapshot.data!.data();
          if (rawUser != null) {
            final String dbNama =
                (rawUser['nama_lengkap'] ?? rawUser['nama'] ?? '')
                    .toString()
                    .trim();
            final String dbKelas = (rawUser['kelas'] ??
                    rawUser['className'] ??
                    rawUser['class'] ??
                    '')
                .toString()
                .trim();
            final String dbNisn = (rawUser['nisn_nip'] ??
                    rawUser['nis_nip'] ??
                    rawUser['nisn'] ??
                    '')
                .toString()
                .trim();

            if (dbNama.isNotEmpty) rawNama = dbNama;
            if (dbKelas.isNotEmpty) kelasSiswa = dbKelas;
            if (dbNisn.isNotEmpty) nisnSiswa = dbNisn;
          }
        }

        final String namaLengkap =
            _formatCleanStudentName(rawNama, currentEmail);
        final String namaDepan = namaLengkap.split(' ').first;
        final String kelasDisplay = _formatKelasDisplay(kelasSiswa);

        final String nextListenKey = '$currentUid|$kelasSiswa';
        if (currentUid.isNotEmpty &&
            _lastNotificationListenKey != nextListenKey) {
          _lastNotificationListenKey = nextListenKey;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            NotificationService.startListeningForStudent(
              uid: currentUid,
              kelas: kelasSiswa,
            );
          });
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: currentUid.isNotEmpty
              ? FirebaseFirestore.instance
                  .collection('attendance_records')
                  .where('siswa_id', isEqualTo: currentUid)
                  .snapshots()
              : null,
          builder: (context, attendanceSnapshot) {
            final List<Map<String, dynamic>> attendanceList = [];
            final Set<String> seenDailyLeaveKeys = <String>{};
            if (attendanceSnapshot.hasData &&
                attendanceSnapshot.data!.docs.isNotEmpty) {
              for (final doc in attendanceSnapshot.data!.docs) {
                final Map<String, dynamic> raw = doc.data();
                final String verifLower = (raw['status_verifikasi'] ??
                        raw['statusVerifikasi'] ??
                        raw['status_pengajuan'] ??
                        '')
                    .toString()
                    .trim()
                    .toLowerCase();
                // Jangan hitung pengajuan izin/sakit yang ditolak sebagai kehadiran sah
                if (verifLower == 'ditolak') continue;
                final bool isDailyLeave = raw['pengajuan_harian'] == true;
                final String tanggalKey =
                    (raw['tanggalKey'] ?? '').toString().trim();
                if (isDailyLeave && tanggalKey.isNotEmpty) {
                  if (seenDailyLeaveKeys.contains(tanggalKey)) continue;
                  seenDailyLeaveKeys.add(tanggalKey);
                }

                final String normalizedStatus =
                    _normalizeAttendanceStatusDisplay(
                  (raw['status'] ?? raw['jenis'] ?? 'Hadir').toString(),
                );
                final bool isLeaveRequest = raw['pengajuan_izin'] == true ||
                    isDailyLeave ||
                    normalizedStatus == 'Izin' ||
                    normalizedStatus == 'Sakit';
                final String rawMapel = (raw['mataPelajaran'] ??
                        raw['mata_pelajaran'] ??
                        raw['mapel'] ??
                        (isDailyLeave
                            ? _allSubjectsLeaveOption
                            : 'Mata Pelajaran'))
                    .toString()
                    .trim();
                final String catatan = (raw['alasan'] ??
                        raw['catatan_guru'] ??
                        raw['keterangan'] ??
                        '')
                    .toString()
                    .trim();
                final dynamic rawTime =
                    raw['waktu_absen'] ?? raw['createdAt'] ?? raw['created_at'];
                final String tanggalLabel =
                    (raw['tanggalLabel'] ?? '').toString().trim();

                attendanceList.add({
                  'docId': doc.id,
                  'sessionId': (raw['sessionId'] ?? raw['session_id'] ?? '')
                      .toString()
                      .trim(),
                  'scheduleId': (raw['scheduleId'] ?? raw['schedule_id'] ?? '')
                      .toString()
                      .trim(),
                  'waktuMulai': (raw['jamMulai'] ??
                          raw['jam_mulai'] ??
                          raw['waktu_mulai'] ??
                          '')
                      .toString()
                      .trim(),
                  'tanggalKey': tanggalKey,
                  'mapel': rawMapel.isNotEmpty ? rawMapel : 'Mata Pelajaran',
                  'status': normalizedStatus,
                  'isLate': raw['is_late'] == true ||
                      raw['isLate'] == true ||
                      raw['terlambat'] == true ||
                      (raw['status'] ?? '').toString().trim().toLowerCase() ==
                          'terlambat',
                  'is_late': raw['is_late'] == true ||
                      raw['isLate'] == true ||
                      raw['terlambat'] == true,
                  'terlambat': raw['is_late'] == true ||
                      raw['isLate'] == true ||
                      raw['terlambat'] == true,
                  'terlambat_menit': raw['terlambat_menit'] is num
                      ? (raw['terlambat_menit'] as num).toInt()
                      : 0,
                  'waktuText': isDailyLeave && tanggalLabel.isNotEmpty
                      ? '$tanggalLabel • Satu Hari Penuh'
                      : (isLeaveRequest && tanggalLabel.isNotEmpty
                          ? '$tanggalLabel • Pengajuan $normalizedStatus'
                          : _formatDateTimeHistory(rawTime)),
                  'sortTime': _extractSortTime(rawTime),
                  'catatan': catatan,
                  'isDailyLeave': isDailyLeave,
                  'isLeaveRequest': isLeaveRequest,
                  'gpsDistanceLabel': (raw['jarak_meter'] ??
                          raw['jarak'] ??
                          raw['distance'] ??
                          '')
                      .toString()
                      .trim(),
                  'gpsAccuracyLabel':
                      (raw['akurasi_gps'] ?? raw['accuracy'] ?? '')
                          .toString()
                          .trim(),
                  'verificationStatus': _extractVerificationStatus(
                    raw,
                    normalizedStatus,
                  ),
                  'photoUrl': _extractPhotoOrAttachmentUrl(raw),
                  'photoBase64': _extractImageBase64(raw),
                  'localPhotoPath': (raw['image_path'] ??
                          raw['foto_path'] ??
                          raw['photo_path'] ??
                          '')
                      .toString()
                      .trim(),
                  'attachmentName': (raw['lampiran_nama'] ??
                          raw['attachment_name'] ??
                          raw['file_name'] ??
                          '')
                      .toString()
                      .trim(),
                  'isPendingSync': raw['status_sinkronisasi'] == false,
                });
              }
            }

            attendanceList.sort((a, b) {
              final DateTime dtA = a['sortTime'] is DateTime
                  ? a['sortTime'] as DateTime
                  : DateTime.fromMillisecondsSinceEpoch(0);
              final DateTime dtB = b['sortTime'] is DateTime
                  ? b['sortTime'] as DateTime
                  : DateTime.fromMillisecondsSinceEpoch(0);
              return dtB.compareTo(dtA);
            });

            final int totalPertemuan = attendanceList.length;
            int hadirCount = 0;
            int izinCount = 0;
            int sakitCount = 0;
            int alpaCount = 0;
            for (final rec in attendanceList) {
              final String st = (rec['status'] ?? '').toString().toLowerCase();
              if (st == 'hadir') {
                hadirCount++;
              } else if (st == 'izin') {
                izinCount++;
              } else if (st == 'sakit') {
                sakitCount++;
              } else if (st == 'alpha' || st == 'alpa') {
                alpaCount++;
              }
            }
            final double persentaseKehadiran =
                _safePercentage(hadirCount, totalPertemuan);
            final int sisaJatahAlpa =
                (maxAlphaPerSemester - alpaCount).clamp(0, maxAlphaPerSemester);

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream:
                  FirebaseFirestore.instance.collection('sessions').snapshots(),
              builder: (context, sessionsSnapshot) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('schedules')
                      .snapshots(),
                  builder: (context, schedulesSnapshot) {
                    final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                        combinedScheduleDocs =
                        schedulesSnapshot.data?.docs ?? const [];
                    final resolvedScheduleData =
                        _resolveUnifiedStudentScheduleData(
                      sessionDocs: sessionsSnapshot.data?.docs ?? const [],
                      scheduleDocs: combinedScheduleDocs,
                      kelasSiswa: kelasSiswa,
                      kelasDisplay: kelasDisplay,
                      attendanceList: attendanceList,
                    );
                        final List<Map<String, dynamic>> allSchedules =
                            resolvedScheduleData.rawSchedules;
                        final List<StudentScheduleSessionDetail>
                            scheduleDetails =
                            resolvedScheduleData.scheduleDetails;
                        final List<StudentScheduleSessionDetail>
                            activeSessionDetails =
                            resolvedScheduleData.activeSessionDetails;

                        final List<String> classSubjects =
                            _collectStudentClassSubjects(
                          allSchedules: allSchedules,
                        );
                        final Set<int> scheduledWeekdays =
                            _collectScheduledWeekdays(allSchedules);

                        final bool isDesktop =
                            ResponsiveLayout.isDesktop(context);
                        final String activePageTitle = switch (_currentIndex) {
                          0 => 'Beranda',
                          1 => 'Jadwal Pelajaran',
                          2 => 'Riwayat Kehadiran',
                          _ => 'Profil',
                        };
                        final String? secondaryBadge =
                            (kelasDisplay.isNotEmpty &&
                                    kelasDisplay != '-' &&
                                    kelasDisplay != 'Kelas Belum Diatur')
                                ? kelasDisplay
                                : null;

                        final List<Widget> desktopTopActions = <Widget>[
                          _buildDesktopNotificationIconButton(
                            uid: currentUid,
                            kelasSiswa: kelasSiswa,
                            persentaseKehadiran: persentaseKehadiran,
                            totalCompletedSessions: totalPertemuan,
                          ),
                          if (_currentIndex == 2) ...[
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () => _showAjukanIzinSheet(
                                uid: currentUid,
                                namaLengkap: namaLengkap,
                                nisnSiswa: nisnSiswa,
                                kelasSiswa: kelasSiswa,
                                availableSubjects: classSubjects,
                                scheduledWeekdays: scheduledWeekdays,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: navyDark,
                                side: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                                backgroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: const Icon(
                                Icons.edit_note_rounded,
                                size: 17,
                              ),
                              label: Text(
                                'Ajukan Izin',
                                style: AppTypography.subtitle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: navyDark,
                                ),
                              ),
                            ),
                          ],
                          if (_currentIndex == 3) ...[
                            const SizedBox(width: 6),
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context, rootNavigator: true).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SettingsMenuScreen(
                                      role: 'siswa',
                                      uid: currentUid,
                                      nama: namaLengkap,
                                      idNumber: nisnSiswa,
                                      extraInfo: kelasSiswa,
                                    ),
                                  ),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: navyDark,
                                backgroundColor: const Color(0xFFF3F7FD),
                                side: const BorderSide(
                                  color: Color(0xFFDCE6F2),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                minimumSize: const Size(0, 36),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                              icon: const Icon(
                                Icons.settings_outlined,
                                size: 16,
                                color: Color(0xFF1554B5),
                              ),
                              label: Text(
                                'Pengaturan',
                                style: AppTypography.subtitle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: navyDark,
                                ),
                              ),
                            ),
                          ],
                        ];

                        final List<VeloraCommandItem> studentCommandItems =
                            <VeloraCommandItem>[
                          VeloraCommandItem(
                            title: 'Check-In / Check-Out Gerbang Sekolah',
                            subtitle:
                                'Catat kedatangan pagi & kepulangan gerbang SMA Negeri 2 Tondano',
                            category: 'Presensi',
                            icon: Icons.sensor_door_rounded,
                            tone: Velora3DIconTone.success,
                            onSelect: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => GateAttendanceScreen(
                                  piketMode: false,
                                  studentUid: currentUid,
                                  studentName: namaLengkap,
                                  studentNisn: nisnSiswa,
                                  studentClass: kelasSiswa,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Kartu Pelajar Digital & QR',
                            subtitle:
                                'Tunjukkan kartu & QR identitas resmi ke Guru Piket',
                            category: 'Identitas',
                            icon: Icons.badge_outlined,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => StudentIdCardScreen(
                                  uid: currentUid,
                                  studentName: namaLengkap,
                                  nisn: nisnSiswa,
                                  kelas: kelasSiswa,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Verifikasi Profil Wajah',
                            subtitle:
                                'Daftarkan atau perbarui foto referensi presensi Anda',
                            category: 'Keamanan',
                            icon: Icons.face_retouching_natural_rounded,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => FaceEnrollmentScreen(
                                  uid: currentUid,
                                  studentName: namaLengkap,
                                  studentClass: kelasSiswa,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Ajukan Izin / Sakit',
                            subtitle:
                                'Kirim pengajuan izin atau sakit beserta surat pendukung',
                            category: 'Layanan',
                            icon: Icons.medical_information_outlined,
                            onSelect: () => _showAjukanIzinSheet(
                              uid: currentUid,
                              namaLengkap: namaLengkap,
                              nisnSiswa: nisnSiswa,
                              kelasSiswa: kelasSiswa,
                              availableSubjects: classSubjects,
                              scheduledWeekdays: scheduledWeekdays,
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Izin Keluar / Gate Pass',
                            subtitle:
                                'Ajukan dispensasi keluar sementara atau pulang awal UKS',
                            category: 'Layanan',
                            icon: Icons.directions_walk_outlined,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => GatePassScreen(
                                  staffMode: false,
                                  studentUid: currentUid,
                                  studentName: namaLengkap,
                                  studentNisn: nisnSiswa,
                                  studentClass: kelasSiswa,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Ajukan Koreksi Kehadiran',
                            subtitle:
                                'Sanggah catatan Alpa atau Terlambat ke Guru Mapel',
                            category: 'Layanan',
                            icon: Icons.edit_calendar_outlined,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AttendanceDisputeScreen(
                                  staffMode: false,
                                  studentUid: currentUid,
                                  studentName: namaLengkap,
                                  studentNisn: nisnSiswa,
                                  studentClass: kelasSiswa,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Poin Tata Tertib & Prestasi',
                            subtitle:
                                'Lihat skor kedisiplinan & riwayat penghargaan Anda',
                            category: 'Kesiswaan',
                            icon: Icons.workspace_premium_outlined,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => DisciplinePointsScreen(
                                  staffMode: false,
                                  studentUid: currentUid,
                                  studentName: namaLengkap,
                                  studentClass: kelasSiswa,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Scan QR Presensi Darurat',
                            subtitle:
                                'Pindai QR dinamis dari layar Guru saat presensi darurat',
                            category: 'Presensi',
                            icon: Icons.qr_code_scanner_rounded,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => StudentQrPresenceScreen(
                                  studentUid: currentUid,
                                  studentName: namaLengkap,
                                  studentNisn: nisnSiswa,
                                  studentClass: kelasSiswa,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Notifikasi & Pengumuman',
                            subtitle:
                                'Lihat pengumuman sekolah dan pemberitahuan terbaru',
                            category: 'Informasi',
                            icon: Icons.notifications_outlined,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => StudentNotificationsScreen(
                                  uid: currentUid,
                                  studentKelas: kelasSiswa,
                                  persentaseKehadiran: persentaseKehadiran,
                                  totalCompletedSessions: totalPertemuan,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Laporkan Kendala Teknis',
                            subtitle:
                                'Laporkan masalah akun, perangkat, atau aplikasi ke Admin',
                            category: 'Bantuan',
                            icon: Icons.support_agent_outlined,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ReportIssueScreen(
                                  role: 'siswa',
                                  uid: currentUid,
                                  nama: namaLengkap,
                                  idNumber: nisnSiswa,
                                  extraInfo: kelasDisplay,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Pengaturan & Ubah Kata Sandi',
                            subtitle:
                                'Keamanan akun, pengingat jadwal & panduan penggunaan',
                            category: 'Akun',
                            icon: Icons.settings_outlined,
                            onSelect: () => Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SettingsMenuScreen(
                                  role: 'siswa',
                                  uid: currentUid,
                                  nama: namaLengkap,
                                  idNumber: nisnSiswa,
                                  extraInfo: kelasDisplay,
                                ),
                              ),
                            ),
                          ),
                        ];

                        final List<VeloraSidebarShortcutSection>
                            studentSidebarSections =
                            <VeloraSidebarShortcutSection>[
                          VeloraSidebarShortcutSection(
                            title: 'LAYANAN SISWA',
                            items: <VeloraSidebarShortcutItem>[
                              VeloraSidebarShortcutItem(
                                label: 'Gerbang Sekolah',
                                icon: Icons.sensor_door_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => GateAttendanceScreen(
                                      piketMode: false,
                                      studentUid: currentUid,
                                      studentName: namaLengkap,
                                      studentNisn: nisnSiswa,
                                      studentClass: kelasSiswa,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Kartu Pelajar Digital',
                                icon: Icons.badge_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => StudentIdCardScreen(
                                      uid: currentUid,
                                      studentName: namaLengkap,
                                      nisn: nisnSiswa,
                                      kelas: kelasSiswa,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Profil Wajah',
                                icon: Icons.face_retouching_natural_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => FaceEnrollmentScreen(
                                      uid: currentUid,
                                      studentName: namaLengkap,
                                      studentClass: kelasSiswa,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Izin Keluar',
                                icon: Icons.directions_walk_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => GatePassScreen(
                                      staffMode: false,
                                      studentUid: currentUid,
                                      studentName: namaLengkap,
                                      studentNisn: nisnSiswa,
                                      studentClass: kelasSiswa,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Koreksi Kehadiran',
                                icon: Icons.edit_calendar_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AttendanceDisputeScreen(
                                      staffMode: false,
                                      studentUid: currentUid,
                                      studentName: namaLengkap,
                                      studentNisn: nisnSiswa,
                                      studentClass: kelasSiswa,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Poin & Prestasi',
                                icon: Icons.workspace_premium_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DisciplinePointsScreen(
                                      staffMode: false,
                                      studentUid: currentUid,
                                      studentName: namaLengkap,
                                      studentClass: kelasSiswa,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Presensi QR Darurat',
                                icon: Icons.qr_code_scanner_rounded,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => StudentQrPresenceScreen(
                                      studentUid: currentUid,
                                      studentName: namaLengkap,
                                      studentNisn: nisnSiswa,
                                      studentClass: kelasSiswa,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Laporkan Kendala',
                                icon: Icons.support_agent_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ReportIssueScreen(
                                      role: 'siswa',
                                      uid: currentUid,
                                      nama: namaLengkap,
                                      idNumber: nisnSiswa,
                                      extraInfo: kelasDisplay,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ];

                        return VeloraResponsiveShell(
                          selectedIndex: _currentIndex,
                          onSelectedIndexChanged: _openTab,
                          sidebarSections: studentSidebarSections,
                          activePageTitle: activePageTitle,
                          userName: namaLengkap,
                          roleBadge: 'Siswa',
                          secondaryRoleBadge: secondaryBadge,
                          onProfileTap: () => _openTab(3),
                          backgroundColor:
                              isDesktop ? const Color(0xFFF8FAFC) : bgSoft,
                          desktopTopBarActions: desktopTopActions,
                          commandItems: studentCommandItems,
                          mobileAppBar: _currentIndex == 0
                              ? null
                              : _buildStudentAppBar(
                                  namaLengkap: namaLengkap,
                                  kelasDisplay: kelasDisplay,
                                  uid: currentUid,
                                  nisnSiswa: nisnSiswa,
                                  kelasSiswa: kelasSiswa,
                                ),
                          floatingActionButton: (!isDesktop &&
                                  _currentIndex == 2)
                              ? FloatingActionButton.extended(
                                  onPressed: () => _showAjukanIzinSheet(
                                    uid: currentUid,
                                    namaLengkap: namaLengkap,
                                    nisnSiswa: nisnSiswa,
                                    kelasSiswa: kelasSiswa,
                                    availableSubjects: classSubjects,
                                    scheduledWeekdays: scheduledWeekdays,
                                  ),
                                  isExtended: _isRiwayatFabExtended,
                                  tooltip: 'Ajukan Izin / Sakit',
                                  backgroundColor: const Color(0xFF1E5AA8),
                                  foregroundColor: Colors.white,
                                  elevation: 3,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  icon: const Icon(
                                    Icons.edit_note_rounded,
                                    size: 22,
                                  ),
                                  label: Text(
                                    'Ajukan Izin',
                                    style: AppTypography.headingStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                      letterSpacing: -0.1,
                                    ),
                                  ),
                                )
                              : null,
                          navItems: const <VeloraShellNavItem>[
                            VeloraShellNavItem(
                              label: 'Beranda',
                              description: 'Ringkasan kehadiran & jadwal aktif hari ini',
                              icon: Icons.home_outlined,
                              activeIcon: Icons.home_rounded,
                            ),
                            VeloraShellNavItem(
                              label: 'Jadwal',
                              description: 'Jadwal pelajaran mingguan kelas Anda',
                              icon: Icons.calendar_today_outlined,
                              activeIcon: Icons.calendar_today_rounded,
                            ),
                            VeloraShellNavItem(
                              label: 'Riwayat',
                              description: 'Catatan presensi, izin & sakit semester ini',
                              icon: Icons.history_outlined,
                              activeIcon: Icons.history_rounded,
                            ),
                            VeloraShellNavItem(
                              label: 'Profil',
                              description: 'Data pelajar, perangkat & keamanan akun',
                              icon: Icons.person_outline_rounded,
                              activeIcon: Icons.person_rounded,
                            ),
                          ],
                          body: ColoredBox(
                            color: isDesktop ? const Color(0xFFF8FAFC) : bgSoft,
                            child: _currentIndex == 0
                                ? _buildBerandaTab(
                                    uid: currentUid,
                                    namaLengkap: namaLengkap,
                                    namaDepan: namaDepan,
                                    nisnSiswa: nisnSiswa,
                                    kelasSiswa: kelasSiswa,
                                    kelasDisplay: kelasDisplay,
                                    totalPertemuan: totalPertemuan,
                                    hadirCount: hadirCount,
                                    izinCount: izinCount,
                                    sakitCount: sakitCount,
                                    alpaCount: alpaCount,
                                    persentaseKehadiran: persentaseKehadiran,
                                    sisaJatahAlpa: sisaJatahAlpa,
                                    attendanceList: attendanceList,
                                    allScheduleDetails: scheduleDetails,
                                    activeSessionDetails: activeSessionDetails,
                                    availableSubjects: classSubjects,
                                    scheduledWeekdays: scheduledWeekdays,
                                  )
                                : _currentIndex == 3
                                    ? const ProfileScreen()
                                    : ResponsivePageContainer(
                                        type: isDesktop
                                            ? ResponsivePageWidth.wide
                                            : ResponsivePageWidth.studentTablet,
                                        child: _currentIndex == 1
                                            ? _buildJadwalTab(
                                                uid: currentUid,
                                                namaLengkap: namaLengkap,
                                                nisnSiswa: nisnSiswa,
                                                kelasSiswa: kelasSiswa,
                                                allScheduleDetails:
                                                    scheduleDetails,
                                                activeSessionDetails:
                                                    activeSessionDetails,
                                                availableSubjects:
                                                    classSubjects,
                                                scheduledWeekdays:
                                                    scheduledWeekdays,
                                              )
                                            : _buildRiwayatTab(
                                                uid: currentUid,
                                                namaLengkap: namaLengkap,
                                                nisnSiswa: nisnSiswa,
                                                kelasSiswa: kelasSiswa,
                                                attendanceList: attendanceList,
                                                availableSubjects:
                                                    classSubjects,
                                                scheduledWeekdays:
                                                    scheduledWeekdays,
                                                kelasDisplay: kelasDisplay,
                                              ),
                                      ),
                          ),
                        );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  PreferredSizeWidget _buildStudentAppBar({
    required String namaLengkap,
    required String kelasDisplay,
    required String uid,
    required String nisnSiswa,
    required String kelasSiswa,
  }) {
    if (_currentIndex == 1) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: AppTypography.buildAppBarTitle(
          title: 'Jadwal Pelajaran',
          subtitle: '$kelasDisplay • SMA Negeri 2 Tondano',
        ),
      );
    }

    if (_currentIndex == 2) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: AppTypography.buildAppBarTitle(
          title: 'Riwayat Kehadiran',
          subtitle: '$kelasDisplay • SMA Negeri 2 Tondano',
        ),
      );
    }

    return AppBar(
      backgroundColor: navyDark,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      centerTitle: false,
      title: AppTypography.buildAppBarTitle(
        title: 'Profil',
        subtitle: 'SMA Negeri 2 Tondano',
      ),
      actions: [
        IconButton(
          tooltip: 'Pengaturan',
          icon: const Icon(
            Icons.settings_outlined,
            color: Colors.white,
            size: 22,
          ),
          onPressed: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsMenuScreen(
                  role: 'siswa',
                  uid: uid,
                  nama: namaLengkap,
                  idNumber: nisnSiswa,
                  extraInfo: kelasSiswa,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildDesktopNotificationIconButton({
    required String uid,
    required String kelasSiswa,
    required double persentaseKehadiran,
    required int totalCompletedSessions,
  }) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('notifications')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots(),
      builder: (context, notifSnap) {
        int unreadCount = 0;
        final docs = notifSnap.data?.docs ?? const [];
        for (final doc in docs) {
          final Map<String, dynamic> data = doc.data();
          if (NotificationService.matchesStudent(
                data: data,
                uid: uid,
                studentKelas: kelasSiswa,
              ) &&
              NotificationService.isUnreadBy(data, uid)) {
            unreadCount++;
          }
        }
        if (totalCompletedSessions >= 1 && persentaseKehadiran < 75.0) {
          unreadCount++;
        }

        return Tooltip(
          message: 'Notifikasi',
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () async {
                final bool? jumpToHome = await Navigator.of(
                  context,
                  rootNavigator: true,
                ).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => StudentNotificationsScreen(
                      uid: uid,
                      studentKelas: kelasSiswa,
                      persentaseKehadiran: persentaseKehadiran,
                      totalCompletedSessions: totalCompletedSessions,
                    ),
                  ),
                );
                if (jumpToHome == true && mounted) {
                  _openTab(0);
                }
              },
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(
                        Icons.notifications_outlined,
                        color: navyDark,
                        size: 20,
                      ),
                      if (unreadCount > 0)
                        Positioned(
                          right: -4,
                          top: -4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 15,
                              minHeight: 15,
                            ),
                            decoration: BoxDecoration(
                              color: redDanger,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Center(
                              child: Text(
                                unreadCount > 9 ? '9+' : '$unreadCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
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
        );
      },
    );
  }

  Widget _buildNotificationBellButton({
    required String uid,
    required String kelasSiswa,
    required double persentaseKehadiran,
    required int totalCompletedSessions,
  }) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('notifications')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots(),
      builder: (context, notifSnap) {
        int unreadCount = 0;
        final docs = notifSnap.data?.docs ?? const [];
        for (final doc in docs) {
          final Map<String, dynamic> data = doc.data();
          if (NotificationService.matchesStudent(
                data: data,
                uid: uid,
                studentKelas: kelasSiswa,
              ) &&
              NotificationService.isUnreadBy(data, uid)) {
            unreadCount++;
          }
        }
        if (totalCompletedSessions >= 1 && persentaseKehadiran < 75.0) {
          unreadCount++;
        }

        return Material(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () async {
              final bool? jumpToHome =
                  await Navigator.of(context, rootNavigator: true).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) => StudentNotificationsScreen(
                    uid: uid,
                    studentKelas: kelasSiswa,
                    persentaseKehadiran: persentaseKehadiran,
                    totalCompletedSessions: totalCompletedSessions,
                  ),
                ),
              );
              if (jumpToHome == true && mounted) {
                _openTab(0);
              }
            },
            child: SizedBox(
              width: 42,
              height: 42,
              child: Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(
                      Icons.notifications_outlined,
                      color: Colors.white,
                      size: 23,
                    ),
                    if (unreadCount > 0)
                      Positioned(
                        right: -5,
                        top: -5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 17,
                            minHeight: 17,
                          ),
                          decoration: BoxDecoration(
                            color: redDanger,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: navyDark, width: 1.4),
                          ),
                          child: Center(
                            child: Text(
                              unreadCount > 9 ? '9+' : '$unreadCount',
                              style: AppTypography.clockStatus(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0,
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
        );
      },
    );
  }

  /// Pil status real-time seragam untuk Beranda Siswa & Tab Jadwal Pelajaran Siswa.
  Widget _buildScheduleStatusPill(String status, {bool compact = false}) {
    Color bg = const Color(0xFFF1F5F9);
    Color border = const Color(0xFFE2E8F0);
    Color textColor = AppTypography.inkSecondary;
    bool showLiveDot = false;

    switch (status) {
      case 'Hadir':
        bg = const Color(0xFFDCFCE7);
        border = const Color(0xFFBBF7D0);
        textColor = const Color(0xFF15803D);
        break;
      case 'Izin':
        bg = const Color(0xFFEFF6FF);
        border = const Color(0xFFBFDBFE);
        textColor = brightBlue;
        break;
      case 'Sakit':
        bg = const Color(0xFFFFFBEB);
        border = const Color(0xFFFDE68A);
        textColor = const Color(0xFFB45309);
        break;
      case 'Alpa':
        bg = const Color(0xFFFEF2F2);
        border = const Color(0xFFFECACA);
        textColor = redDanger;
        break;
      case 'Sesi Dibuka':
        bg = const Color(0xFFF0FDFA);
        border = const Color(0xFF99F6E4);
        textColor = const Color(0xFF0F766E);
        showLiveDot = true;
        break;
      case 'Sesi Selesai':
      case 'Terjadwal':
      default:
        bg = const Color(0xFFF1F5F9);
        border = const Color(0xFFE2E8F0);
        textColor = AppTypography.inkMuted;
        break;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 9,
        vertical: compact ? 3 : 3.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLiveDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Color(0xFF14B8A6),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            status,
            style: AppTypography.subtitle(
              fontSize: compact ? 10.5 : 11,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  DesktopStatusDot _buildDesktopScheduleStatusDot(String statusLabel) {
    final String lower = statusLabel.trim().toLowerCase();
    if (lower == 'sesi dibuka') {
      return DesktopStatusDot(
        label: statusLabel,
        color: tealAccent,
        textColor: const Color(0xFF0F766E),
      );
    }
    if (lower == 'hadir' ||
        lower == 'izin' ||
        lower == 'sakit' ||
        lower == 'alpa' ||
        lower == 'alpha') {
      return DesktopStatusDot.attendance(statusLabel);
    }
    if (lower == 'sesi selesai') {
      return DesktopStatusDot.inactive(label: statusLabel);
    }
    return DesktopStatusDot(
      label: statusLabel,
      color: brightBlue,
      textColor: navyDark,
    );
  }

  Widget _buildDesktopQuickActionRow({
    required IconData icon,
    required Velora3DIconTone tone,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return VeloraInteractiveCard.menuTile(
      icon: icon,
      tone: tone,
      title: title,
      subtitle: subtitle,
      compact: true,
      onTap: onTap,
    );
  }

  /// Strip Layanan Cepat Siswa: Pengingat Jadwal Cerdas, Presensi Gerbang 2-Lapis,
  /// Kartu Pelajar Digital QR, dan Pendaftaran Profil Wajah 1-ke-1.
  Widget _buildStudentQuickServicesStrip({
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
    required List<Map<String, dynamic>> todayScheduleMaps,
    bool compactDesktopBar = false,
  }) {
    final List<UpcomingScheduleReminder> upcoming = _reminderEnabled
        ? ScheduleReminderService.findUpcomingSessionsWithinWindow(
            todaySchedules: todayScheduleMaps,
            nowWita: _nowWita(),
            leadMinutes: _reminderLeadMinutes,
          )
        : const <UpcomingScheduleReminder>[];

    if (_reminderEnabled && upcoming.isNotEmpty) {
      final String reminderBatchKey =
          '${upcoming.first.scheduleId}_${upcoming.first.startTime}_$_reminderLeadMinutes';
      if (_lastEvaluatedReminderKey != reminderBatchKey) {
        _lastEvaluatedReminderKey = reminderBatchKey;
        ScheduleReminderService.evaluateAndNotify(
          todaySchedules: todayScheduleMaps,
          isTeacher: false,
        ).catchError((_) => const <UpcomingScheduleReminder>[]);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (upcoming.isNotEmpty) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(
              children: [
                const Velora3DIconBadge(
                  icon: Icons.alarm_rounded,
                  tone: Velora3DIconTone.warning,
                  size: Velora3DIconSize.medium,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sesi Segera Dimulai: ${upcoming.first.subject}',
                        style: AppTypography.cardTitle(
                          fontSize: 13.5,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                      Text(
                        upcoming.first.minutesUntilStart == 0
                            ? 'Dimulai sekarang (${upcoming.first.startTime} WITA) • Ruang ${upcoming.first.room}'
                            : 'Dalam ${upcoming.first.minutesUntilStart} menit (${upcoming.first.startTime} WITA) • Ruang ${upcoming.first.room}',
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: const Color(0xFF78350F),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        StreamBuilder<GateAttendanceRecord?>(
          stream: GateAttendanceService.streamTodayGateRecord(uid),
          builder: (
            BuildContext context,
            AsyncSnapshot<GateAttendanceRecord?> gateSnap,
          ) {
            final GateAttendanceRecord? gate = gateSnap.data;
            final String gateSub = gate?.hasCheckedOut == true
                ? 'Masuk ${gate!.checkInWita} • Pulang ${gate.checkOutWita}'
                : (gate?.hasCheckedIn == true
                    ? 'Tiba ${gate!.checkInWita} WITA • Tap untuk Check-Out'
                    : 'Catat tiba pagi & pulang gerbang sekolah');

            if (compactDesktopBar) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.sensor_door_outlined,
                      size: 19,
                      color: gate?.hasCheckedIn == true
                          ? greenSuccess
                          : navyDark,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Presensi Gerbang Sekolah',
                            style: AppTypography.subtitle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          Text(
                            gateSub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyStyle(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: navyDark,
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => StudentIdCardScreen(
                            uid: uid,
                            studentName: namaLengkap,
                            nisn: nisnSiswa,
                            kelas: kelasSiswa,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.badge_outlined, size: 15),
                      label: Text(
                        'Kartu Pelajar',
                        style: AppTypography.subtitle(
                          fontSize: 12,
                          color: navyDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: navyDark,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => GateAttendanceScreen(
                            piketMode: false,
                            studentUid: uid,
                            studentName: namaLengkap,
                            studentNisn: nisnSiswa,
                            studentClass: kelasSiswa,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.login_rounded, size: 15),
                      label: Text(
                        gate?.hasCheckedIn == true ? 'Check-Out' : 'Presensi Gerbang',
                        style: AppTypography.subtitle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            return ResponsiveCardGrid(
              mobileColumns: 1,
              tabletColumns: 3,
              desktopColumns: 3,
              spacing: 12,
              runSpacing: 10,
              children: [
                VeloraInteractiveCard.menuTile(
                  icon: Icons.sensor_door_rounded,
                  tone: gate?.hasCheckedIn == true
                      ? Velora3DIconTone.success
                      : Velora3DIconTone.primary,
                  title: 'Gerbang Sekolah',
                  subtitle: gateSub,
                  compact: true,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => GateAttendanceScreen(
                        piketMode: false,
                        studentUid: uid,
                        studentName: namaLengkap,
                        studentNisn: nisnSiswa,
                        studentClass: kelasSiswa,
                      ),
                    ),
                  ),
                ),
                VeloraInteractiveCard.menuTile(
                  icon: Icons.badge_rounded,
                  tone: Velora3DIconTone.info,
                  title: 'Kartu Pelajar Digital',
                  subtitle: 'Kartu identitas & kode QR resmi sekolah',
                  compact: true,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StudentIdCardScreen(
                        uid: uid,
                        studentName: namaLengkap,
                        nisn: nisnSiswa,
                        kelas: kelasSiswa,
                      ),
                    ),
                  ),
                ),
                VeloraInteractiveCard.menuTile(
                  icon: Icons.face_retouching_natural_rounded,
                  tone: Velora3DIconTone.warning,
                  title: 'Verifikasi Profil Wajah',
                  subtitle: 'Foto referensi pribadi untuk presensi kelas',
                  compact: true,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FaceEnrollmentScreen(
                        uid: uid,
                        studentName: namaLengkap,
                        studentClass: kelasSiswa,
                      ),
                    ),
                  ),
                ),
                VeloraInteractiveCard.menuTile(
                  icon: Icons.directions_walk_rounded,
                  tone: Velora3DIconTone.warning,
                  title: 'Izin Keluar / Gate Pass',
                  subtitle: 'Dispensasi lomba atau izin pulang awal UKS',
                  compact: true,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => GatePassScreen(
                        staffMode: false,
                        studentUid: uid,
                        studentName: namaLengkap,
                        studentNisn: nisnSiswa,
                        studentClass: kelasSiswa,
                      ),
                    ),
                  ),
                ),
                VeloraInteractiveCard.menuTile(
                  icon: Icons.edit_calendar_rounded,
                  tone: Velora3DIconTone.info,
                  title: 'Koreksi Kehadiran',
                  subtitle: 'Ajukan sanggahan Alpa/Terlambat ke Guru',
                  compact: true,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AttendanceDisputeScreen(
                        staffMode: false,
                        studentUid: uid,
                        studentName: namaLengkap,
                        studentNisn: nisnSiswa,
                        studentClass: kelasSiswa,
                      ),
                    ),
                  ),
                ),
                VeloraInteractiveCard.menuTile(
                  icon: Icons.workspace_premium_rounded,
                  tone: Velora3DIconTone.success,
                  title: 'Poin & Prestasi',
                  subtitle: 'Skor tata tertib & penghargaan kesiswaan',
                  compact: true,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DisciplinePointsScreen(
                        staffMode: false,
                        studentUid: uid,
                        studentName: namaLengkap,
                        studentClass: kelasSiswa,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  // ==================== TAB 0: BERANDA SISWA ====================
  Widget _buildBerandaTab({
    required String uid,
    required String namaLengkap,
    required String namaDepan,
    required String nisnSiswa,
    required String kelasSiswa,
    required String kelasDisplay,
    required int totalPertemuan,
    required int hadirCount,
    required int izinCount,
    required int sakitCount,
    required int alpaCount,
    required double persentaseKehadiran,
    required int sisaJatahAlpa,
    required List<Map<String, dynamic>> attendanceList,
    required List<StudentScheduleSessionDetail> allScheduleDetails,
    required List<StudentScheduleSessionDetail> activeSessionDetails,
    required List<String> availableSubjects,
    required Set<int> scheduledWeekdays,
  }) {
    final List<({String tanggalKey, String status, bool isLate})>
        recognitionEntries = attendanceList.map((Map<String, dynamic> rec) {
      final DateTime? dt =
          rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
      final DateTime witaDt = dt != null ? _toWita(dt) : _nowWita();
      final String dateKey =
          '${witaDt.year}-${witaDt.month.toString().padLeft(2, '0')}-${witaDt.day.toString().padLeft(2, '0')}';
      final String st = (rec['status'] ?? '').toString().trim();
      final bool isLate = st.toLowerCase() == 'terlambat' ||
          rec['isLate'] == true ||
          rec['terlambat'] == true;
      return (tanggalKey: dateKey, status: st, isLate: isLate);
    }).toList();
    final DateTime nowWita = _nowWita();
    final bool isBelowMinimum =
        totalPertemuan > 0 && persentaseKehadiran < 75.0;
    final Color progressColor = isBelowMinimum
        ? redDanger
        : (totalPertemuan > 0 && persentaseKehadiran < 80.0)
            ? orangeWarning
            : greenSuccess;

    final bool hasUnattendedActiveSession = activeSessionDetails.any(
      (StudentScheduleSessionDetail s) => s.attendanceStatus.isEmpty,
    );

    final preview = _selectBerandaSchedulePreview(
      allDetails: allScheduleDetails,
      activeSessionDetails: activeSessionDetails,
    );

    final String todayCountPillLabel = preview.todaySessionCount > 0
        ? '${preview.todaySessionCount} sesi hari ini'
        : 'Tidak ada sesi hari ini';

    if (ResponsiveLayout.isDesktop(context)) {
      return RefreshIndicator(
        color: navyDark,
        onRefresh: () async {
          await Future.wait<void>(<Future<void>>[
            _refreshGpsStatus(),
            _loadPendingOfflineQueue(),
          ]);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            maxWidthOverride: 1180,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 22, 28, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Sapaan Ringkas Desktop (Enterprise Clean)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Halo, $namaDepan',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.pageTitle(
                                fontSize: 22,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '$kelasDisplay • ${_formatFullIndonesianDate(nowWita)} • $todayCountPillLabel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.subtitle(
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Navigator.of(context).push<bool>(
                            MaterialPageRoute<bool>(
                              builder: (_) => StudentQrPresenceScreen(
                                studentUid: uid,
                                studentName: namaLengkap,
                                studentNisn: nisnSiswa,
                                studentClass: kelasSiswa,
                              ),
                            ),
                          );
                          if (mounted) {
                            _loadPendingOfflineQueue();
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: navyDark,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 17,
                          color: Color(0xFF059669),
                        ),
                        label: Text(
                          'Presensi QR Darurat',
                          style: AppTypography.subtitle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: navyDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  const AcademicCalendarBanner(),
                  PositiveRecognitionCard(
                    profile: PositiveRecognitionService.evaluateStudentRecognition(
                      totalSessions: totalPertemuan,
                      hadirCount: hadirCount,
                      alpaCount: alpaCount,
                      recentEntries: recognitionEntries,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildStudentQuickServicesStrip(
                    uid: uid,
                    namaLengkap: namaLengkap,
                    nisnSiswa: nisnSiswa,
                    kelasSiswa: kelasSiswa,
                    compactDesktopBar: true,
                    todayScheduleMaps: allScheduleDetails
                        .where((s) => s.isToday)
                        .map(
                          (s) => <String, dynamic>{
                            'id': s.scheduleId,
                            'mataPelajaran': s.subjectName,
                            'kelas': kelasSiswa,
                            'jam': s.timeRangeLabel,
                            'ruangan': s.cleanRoomName,
                          },
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),

                  if (_pendingOfflineRecords.isNotEmpty) ...[
                    _buildOfflineSyncBanner(),
                    const SizedBox(height: 18),
                  ],

                  // 2-Kolom Utama Desktop: Kiri (flex: 7) Sesi & Jadwal | Kanan (flex: 5) KPI & Aksi
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 7,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 1. Sesi Presensi Aktif
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Sesi Presensi Aktif',
                                    style: AppTypography.sectionTitle(
                                      fontSize: 15.5,
                                      color: AppTypography.inkHeading,
                                    ),
                                  ),
                                ),
                                if (activeSessionDetails.isNotEmpty)
                                  DesktopStatusDot(
                                    label:
                                        '${activeSessionDetails.length} sesi dibuka',
                                    color: tealAccent,
                                    textColor: const Color(0xFF0F766E),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (activeSessionDetails.isNotEmpty) ...[
                              if (hasUnattendedActiveSession) ...[
                                _buildCompactGpsLocationStrip(),
                                const SizedBox(height: 10),
                              ],
                              for (int i = 0;
                                  i < activeSessionDetails.length;
                                  i++) ...[
                                _buildActiveSessionCard(
                                  detail: activeSessionDetails[i],
                                  uid: uid,
                                  namaLengkap: namaLengkap,
                                  nisnSiswa: nisnSiswa,
                                  kelasSiswa: kelasSiswa,
                                  availableSubjects: availableSubjects,
                                  scheduledWeekdays: scheduledWeekdays,
                                ),
                                if (i < activeSessionDetails.length - 1)
                                  const SizedBox(height: 10),
                              ],
                            ] else
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: <Color>[
                                      Color(0xFFF3F8FF),
                                      Colors.white,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFD0E1F7),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE5F0FE),
                                        borderRadius: BorderRadius.circular(11),
                                        border: Border.all(
                                          color: const Color(0xFFBFDBFE),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.schedule_rounded,
                                        size: 21,
                                        color: Color(0xFF1554B5),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Belum ada sesi presensi aktif saat ini',
                                            style: AppTypography.cardTitle(
                                              fontSize: 14,
                                              color: AppTypography.inkHeading,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'Tombol Presensi Sekarang muncul otomatis setelah guru membuka sesi kelas Anda.',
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
                              ),

                            const SizedBox(height: 22),

                            // 2. Jadwal Hari Ini / Terdekat
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  preview.title,
                                  style: AppTypography.sectionTitle(
                                    fontSize: 15.5,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                DesktopGhostAction(
                                  label: 'Lihat Semua Jadwal',
                                  icon: Icons.arrow_forward_rounded,
                                  onPressed: () => _openTab(1),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (preview.items.isNotEmpty)
                              VeloraPortalSheet(
                                padding: const EdgeInsets.all(18),
                                child: ResponsiveCardGrid(
                                  mobileColumns: 1,
                                  tabletColumns: 2,
                                  desktopColumns: 2,
                                  spacing: 14,
                                  runSpacing: 14,
                                  children: List<Widget>.generate(
                                    preview.items.length,
                                    (int idx) {
                                      final StudentScheduleSessionDetail item =
                                          preview.items[idx];
                                      final String statusLabel =
                                          item.resolvedStatusLabel;
                                      final String timeMeta = preview.isTodayMode
                                          ? '${item.timeRangeLabel} • ${item.cleanRoomName} • ${item.teacherLabel}'
                                          : '${item.dayName} • ${item.timeRangeLabel} • ${item.cleanRoomName}';
                                      const List<VeloraAcademicTone> tones =
                                          <VeloraAcademicTone>[
                                        VeloraAcademicTone.navy,
                                        VeloraAcademicTone.steel,
                                        VeloraAcademicTone.teal,
                                        VeloraAcademicTone.amber,
                                        VeloraAcademicTone.indigo,
                                        VeloraAcademicTone.emerald,
                                      ];
                                      const List<VeloraBannerPattern> patterns =
                                          <VeloraBannerPattern>[
                                        VeloraBannerPattern.circles,
                                        VeloraBannerPattern.facets,
                                        VeloraBannerPattern.tiles,
                                        VeloraBannerPattern.waves,
                                      ];
                                      final String academicYear =
                                          AcademicYearHelper
                                              .getCurrentAcademicYear();

                                      return VeloraAcademicCoverCard(
                                        title: item.subjectName,
                                        subtitle: timeMeta,
                                        footerText:
                                            '$statusLabel • TA $academicYear',
                                        categoryLabel: item.canSubmitPresenceNow
                                            ? 'Sesi Dibuka'
                                            : (item.isToday ? 'Hari Ini' : item.dayName),
                                        icon: item.subjectIcon,
                                        tone: item.canSubmitPresenceNow
                                            ? VeloraAcademicTone.emerald
                                            : tones[idx % tones.length],
                                        pattern: patterns[idx % patterns.length],
                                        bannerHeight: 78,
                                        onTap: () {
                                          if (item.canSubmitPresenceNow) {
                                            _bukaHalamanPresensi(
                                              subject: item.subjectName,
                                              className: kelasSiswa != '-'
                                                  ? kelasSiswa
                                                  : null,
                                              sessionId: item.sessionId,
                                              scheduleId:
                                                  item.scheduleId.isNotEmpty
                                                      ? item.scheduleId
                                                      : null,
                                              room: item.cleanRoomName,
                                              teacherName: item.teacherRawName,
                                              sessionTime: item.timeRangeLabel,
                                            );
                                            return;
                                          }
                                          _openScheduleDetailScreen(
                                            detail: item,
                                            uid: uid,
                                            namaLengkap: namaLengkap,
                                            nisnSiswa: nisnSiswa,
                                            kelasSiswa: kelasSiswa,
                                            availableSubjects: availableSubjects,
                                            scheduledWeekdays: scheduledWeekdays,
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              )
                            else
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Text(
                                  'Belum ada jadwal pelajaran yang tercatat untuk kelas ini.',
                                  style: AppTypography.supporting(
                                    fontSize: 13,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      // Kolom Kanan (flex: 5): 2x2 KPI + Aksi Cepat + Pengumuman
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ringkasan Kehadiran',
                              style: AppTypography.sectionTitle(
                                fontSize: 15.5,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: DesktopKpiCard(
                                    label: 'Kehadiran',
                                    value: totalPertemuan == 0
                                        ? '—'
                                        : '${persentaseKehadiran.round()}%',
                                    icon: Icons.pie_chart_outline_rounded,
                                    iconColor: progressColor,
                                    valueColor: isBelowMinimum
                                        ? redDanger
                                        : AppTypography.inkHeading,
                                    subtitle: isBelowMinimum
                                        ? 'Di bawah batas 75%'
                                        : '$totalPertemuan pertemuan',
                                    onTap: () => _openTab(2),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: DesktopKpiCard(
                                    label: 'Hadir',
                                    value: '$hadirCount',
                                    icon: Icons.check_circle_outline_rounded,
                                    iconColor: const Color(0xFF059669),
                                    subtitle: 'Sesi terverifikasi',
                                    onTap: () {
                                      setState(
                                        () => _selectedRiwayatFilter = 'Hadir',
                                      );
                                      _openTab(2);
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: DesktopKpiCard(
                                    label: 'Izin / Sakit',
                                    value: '${izinCount + sakitCount}',
                                    icon: Icons.assignment_outlined,
                                    iconColor: brightBlue,
                                    subtitle:
                                        '$izinCount izin • $sakitCount sakit',
                                    onTap: () {
                                      setState(
                                        () => _selectedRiwayatFilter =
                                            (izinCount == 0 && sakitCount > 0)
                                                ? 'Sakit'
                                                : 'Izin',
                                      );
                                      _openTab(2);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: DesktopKpiCard(
                                    label: 'Alpa',
                                    value: '$alpaCount',
                                    icon: Icons.cancel_outlined,
                                    iconColor: alpaCount > 0
                                        ? redDanger
                                        : const Color(0xFF64748B),
                                    valueColor:
                                        alpaCount > 0 ? redDanger : null,
                                    subtitle:
                                        'Sisa jatah alpa: $sisaJatahAlpa',
                                    onTap: () {
                                      setState(
                                        () => _selectedRiwayatFilter = 'Alpa',
                                      );
                                      _openTab(2);
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            Text(
                              'Aksi Cepat',
                              style: AppTypography.sectionTitle(
                                fontSize: 16,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                            const SizedBox(height: 10),
                            VeloraFadeSlideIn.stagger(
                              index: 1,
                              child: _buildDesktopQuickActionRow(
                                icon: Icons.edit_note_rounded,
                                tone: Velora3DIconTone.info,
                                title: 'Ajukan Izin / Sakit',
                                subtitle:
                                    'Kirim permohonan ketidakhadiran & lampiran',
                                onTap: () => _showAjukanIzinSheet(
                                  uid: uid,
                                  namaLengkap: namaLengkap,
                                  nisnSiswa: nisnSiswa,
                                  kelasSiswa: kelasSiswa,
                                  availableSubjects: availableSubjects,
                                  scheduledWeekdays: scheduledWeekdays,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            VeloraFadeSlideIn.stagger(
                              index: 2,
                              child: _buildDesktopQuickActionRow(
                                icon: Icons.flag_outlined,
                                tone: Velora3DIconTone.neutral,
                                title: 'Laporkan Kendala',
                                subtitle:
                                    'Bantuan kamera browser, GPS, dan sesi',
                                onTap: () => _openReportIssueScreen(
                                  uid: uid,
                                  namaLengkap: namaLengkap,
                                  nisnSiswa: nisnSiswa,
                                  kelasSiswa: kelasSiswa,
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            _buildAnnouncementsSection(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTypography.navyStatusBarOverlay,
      child: RefreshIndicator(
        color: navyDark,
        edgeOffset: MediaQuery.paddingOf(context).top + 8,
        onRefresh: () async {
          await Future.wait<void>(<Future<void>>[
            _refreshGpsStatus(),
            _loadPendingOfflineQueue(),
          ]);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. HEADER SAPAAN PERSONAL NAVY + KARTU EWS MENUMPUK RAPI (ANTI-CLIPPING)
              Stack(
                children: [
                  Positioned.fill(
                    bottom: 136,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: <Color>[
                            Color(0xFF0B1F4B),
                            Color(0xFF132E63),
                          ],
                        ),
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                      ),
                    ),
                  ),
                  ResponsivePageContainer(
                    type: ResponsivePageWidth.studentTablet,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 14, 16, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Halo, $namaDepan',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.pageTitle(
                                          fontSize: 22,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    _buildNotificationBellButton(
                                      uid: uid,
                                      kelasSiswa: kelasSiswa,
                                      persentaseKehadiran: persentaseKehadiran,
                                      totalCompletedSessions: totalPertemuan,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$kelasDisplay • ${_formatFullIndonesianDate(nowWita)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.subtitle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: 0.80),
                                  ),
                                ),
                                const SizedBox(height: 11),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.13),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.22),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.calendar_today_rounded,
                                        size: 12.5,
                                        color:
                                            Colors.white.withValues(alpha: 0.9),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        todayCountPillLabel,
                                        style: AppTypography.clockStatus(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.white
                                              .withValues(alpha: 0.94),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // KARTU RINGKASAN KEHADIRAN (EWS — 4 SUDUT UTUH MENUMPUK HALUS)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border:
                                  Border.all(color: const Color(0xFFE2E8F0)),
                              boxShadow: [
                                BoxShadow(
                                  color: navyDark.withValues(alpha: 0.08),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.bar_chart_rounded,
                                      color: brightBlue,
                                      size: 19,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Ringkasan Kehadiran',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.sectionTitle(
                                          fontSize: 15,
                                          color: navyDark,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 92,
                                      height: 92,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          CircularProgressIndicator(
                                            value: _safeProgress(
                                              persentaseKehadiran,
                                            ),
                                            strokeWidth: 9,
                                            backgroundColor:
                                                const Color(0xFFE2E8F0),
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                              progressColor,
                                            ),
                                          ),
                                          Center(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    '${persentaseKehadiran.round()}%',
                                                    style: AppTypography
                                                        .heroMetric(
                                                      fontSize: 22,
                                                      color: navyDark,
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  'Kehadiran',
                                                  style:
                                                      AppTypography.supporting(
                                                    fontSize: 10.5,
                                                    color:
                                                        AppTypography.inkMuted,
                                                    height: 1.2,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        children: [
                                          // Pil 1: Status Batas Minimal 75%
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isBelowMinimum
                                                  ? const Color(0xFFFEE2E2)
                                                  : const Color(0xFFDCFCE7),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  isBelowMinimum
                                                      ? Icons.error_rounded
                                                      : Icons
                                                          .check_circle_rounded,
                                                  color: isBelowMinimum
                                                      ? redDanger
                                                      : greenSuccess,
                                                  size: 17,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    totalPertemuan == 0
                                                        ? 'Target kehadiran minimal 75%'
                                                        : isBelowMinimum
                                                            ? 'Di bawah batas minimal 75%'
                                                            : 'Memenuhi batas minimal 75%',
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style:
                                                        AppTypography.subtitle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: isBelowMinimum
                                                          ? redDanger
                                                          : const Color(
                                                              0xFF14532D,
                                                            ),
                                                      height: 1.3,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          // Pil 2: Sisa Jatah Alpa Dinamis
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEF3C7),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.warning_amber_rounded,
                                                  color: orangeWarning,
                                                  size: 17,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    'Sisa Jatah Alpa: $sisaJatahAlpa Pertemuan',
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: AppTypography
                                                        .clockStatus(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: const Color(
                                                        0xFF78350F,
                                                      ),
                                                      height: 1.3,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // KONTEN BAWAH BERANDA
              ResponsivePageContainer(
                type: ResponsivePageWidth.studentTablet,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AcademicCalendarBanner(),
                      PositiveRecognitionCard(
                        profile: PositiveRecognitionService
                            .evaluateStudentRecognition(
                          totalSessions: totalPertemuan,
                          hadirCount: hadirCount,
                          alpaCount: alpaCount,
                          recentEntries: recognitionEntries,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildStudentQuickServicesStrip(
                        uid: uid,
                        namaLengkap: namaLengkap,
                        nisnSiswa: nisnSiswa,
                        kelasSiswa: kelasSiswa,
                        todayScheduleMaps: allScheduleDetails
                            .where((s) => s.isToday)
                            .map(
                              (s) => <String, dynamic>{
                                'id': s.scheduleId,
                                'mataPelajaran': s.subjectName,
                                'kelas': kelasSiswa,
                                'jam': s.timeRangeLabel,
                                'ruangan': s.cleanRoomName,
                              },
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 14),
                      if (_pendingOfflineRecords.isNotEmpty) ...[
                        _buildOfflineSyncBanner(),
                        const SizedBox(height: 14),
                      ],
                      _buildAnnouncementsSection(),
                      // 2. SESI PRESENSI AKTIF (Kontekstual — hanya tampil saat Guru membuka sesi)
                      if (activeSessionDetails.isNotEmpty) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Sesi Presensi Aktif',
                                style: AppTypography.sectionTitle(
                                  fontSize: 16,
                                  color: AppTypography.inkHeading,
                                ),
                              ),
                            ),
                            if (activeSessionDetails.length > 1)
                              Text(
                                '${activeSessionDetails.length} sesi',
                                style: AppTypography.clockStatus(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: tealAccent,
                                ),
                              ),
                          ],
                        ),
                        if (hasUnattendedActiveSession) ...[
                          const SizedBox(height: 8),
                          _buildCompactGpsLocationStrip(),
                        ],
                        const SizedBox(height: 10),
                        for (int i = 0;
                            i < activeSessionDetails.length;
                            i++) ...[
                          _buildActiveSessionCard(
                            detail: activeSessionDetails[i],
                            uid: uid,
                            namaLengkap: namaLengkap,
                            nisnSiswa: nisnSiswa,
                            kelasSiswa: kelasSiswa,
                            availableSubjects: availableSubjects,
                            scheduledWeekdays: scheduledWeekdays,
                          ),
                          if (i < activeSessionDetails.length - 1)
                            const SizedBox(height: 10),
                        ],
                        const SizedBox(height: 20),
                      ],

                      // 3. JADWAL HARI INI / JADWAL TERDEKAT (Hingga 3 Sesi Clean List)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            preview.title,
                            style: AppTypography.sectionTitle(
                              fontSize: 16,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _openTab(1),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Lihat Semua',
                                      style: AppTypography.subtitle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: brightBlue,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 16,
                                      color: brightBlue,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (preview.items.isNotEmpty)
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: List<Widget>.generate(
                              preview.items.length,
                              (int idx) {
                                final StudentScheduleSessionDetail item =
                                    preview.items[idx];
                                final String statusLabel =
                                    item.resolvedStatusLabel;
                                final String timeMeta = preview.isTodayMode
                                    ? '${item.timeRangeLabel} • ${item.cleanRoomName}'
                                    : '${item.dayName} • ${item.timeRangeLabel} • ${item.cleanRoomName}';

                                return Column(
                                  children: [
                                    if (idx > 0)
                                      const Divider(
                                        height: 1,
                                        thickness: 0.8,
                                        indent: 66,
                                        color: Color(0xFFF1F5F9),
                                      ),
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: () => _openScheduleDetailScreen(
                                          detail: item,
                                          uid: uid,
                                          namaLengkap: namaLengkap,
                                          nisnSiswa: nisnSiswa,
                                          kelasSiswa: kelasSiswa,
                                          availableSubjects: availableSubjects,
                                          scheduledWeekdays: scheduledWeekdays,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 13,
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 40,
                                                height: 40,
                                                decoration: BoxDecoration(
                                                  color: item.isSessionActive &&
                                                          item.isToday
                                                      ? const Color(0xFFF0FDFA)
                                                      : const Color(0xFFEFF6FF),
                                                  borderRadius:
                                                      BorderRadius.circular(11),
                                                ),
                                                child: Icon(
                                                  item.subjectIcon,
                                                  color: item.isSessionActive &&
                                                          item.isToday
                                                      ? tealAccent
                                                      : item.subjectIconColor,
                                                  size: 20,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      item.subjectName,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: AppTypography
                                                          .primaryInfo(
                                                        fontSize: 14,
                                                        color: navyDark,
                                                        height: 1.25,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      timeMeta,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: AppTypography
                                                          .clockStatus(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: AppTypography
                                                            .inkMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              _buildScheduleStatusPill(
                                                statusLabel,
                                                compact: true,
                                              ),
                                              const SizedBox(width: 2),
                                              const Icon(
                                                Icons.chevron_right_rounded,
                                                color: AppTypography.inkHint,
                                                size: 18,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 18,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Text(
                            'Belum ada jadwal pelajaran yang tercatat untuk kelas ini.',
                            textAlign: TextAlign.center,
                            style: AppTypography.supporting(
                              fontSize: 12.5,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ),

                      // 4. AKSES CEPAT (2 KOLOM SEJAJAR CLEAN LIST)
                      const SizedBox(height: 20),
                      Text(
                        'Akses Cepat',
                        style: AppTypography.sectionTitle(
                          fontSize: 16,
                          color: AppTypography.inkHeading,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildQuickAccessCard(
                              icon: Icons.edit_note_rounded,
                              iconBg: const Color(0xFFEFF6FF),
                              iconColor: brightBlue,
                              title: 'Ajukan Izin / Sakit',
                              subtitle: 'Kirim surat ketidakhadiran',
                              onTap: () => _showAjukanIzinSheet(
                                uid: uid,
                                namaLengkap: namaLengkap,
                                nisnSiswa: nisnSiswa,
                                kelasSiswa: kelasSiswa,
                                availableSubjects: availableSubjects,
                                scheduledWeekdays: scheduledWeekdays,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildQuickAccessCard(
                              icon: Icons.flag_outlined,
                              iconBg: const Color(0xFFF1F5F9),
                              iconColor: navyDark,
                              title: 'Laporkan Kendala',
                              subtitle: 'Bantuan GPS, kamera & sesi',
                              onTap: () => _openReportIssueScreen(
                                uid: uid,
                                namaLengkap: namaLengkap,
                                nisnSiswa: nisnSiswa,
                                kelasSiswa: kelasSiswa,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () async {
                            await Navigator.of(context).push<bool>(
                              MaterialPageRoute<bool>(
                                builder: (_) => StudentQrPresenceScreen(
                                  studentUid: uid,
                                  studentName: namaLengkap,
                                  studentNisn: nisnSiswa,
                                  studentClass: kelasSiswa,
                                ),
                              ),
                            );
                            if (mounted) {
                              _loadPendingOfflineQueue();
                            }
                          },
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border:
                                  Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE1F7EE),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: const Icon(
                                    Icons.qr_code_scanner_rounded,
                                    size: 21,
                                    color: Color(0xFF19B77A),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Presensi QR Darurat',
                                        style: AppTypography.cardTitle(
                                          fontSize: 13.5,
                                          color: navyDark,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Pindai QR dinamis Guru (mendukung mode offline & GPS lemah)',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.supporting(
                                          fontSize: 11.5,
                                          color: AppTypography.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: AppTypography.inkHint,
                                ),
                              ],
                            ),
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
    );
  }

  Widget _buildOfflineSyncBanner() {
    final int count = _pendingOfflineRecords.length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.cloud_upload_outlined,
              size: 19,
              color: Color(0xFFB45309),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count presensi menunggu sinkronisasi',
                  style: AppTypography.cardTitle(
                    fontSize: 13,
                    color: const Color(0xFF78350F),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Data tersimpan aman secara offline di perangkat Anda.',
                  style: AppTypography.supporting(
                    fontSize: 11.5,
                    color: const Color(0xFF92400E),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: navyDark,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _isSyncingOfflineQueue ? null : _manualSyncOfflineQueue,
            child: _isSyncingOfflineQueue
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Sinkronkan',
                    style: AppTypography.button(
                      fontSize: 12,
                      color: Colors.white,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickAccessCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, size: 20, color: iconColor),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTypography.inkHint,
                  ),
                ],
              ),
              const SizedBox(height: 11),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.primaryInfo(
                  fontSize: 13.5,
                  color: navyDark,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.supporting(
                  fontSize: 11.5,
                  color: AppTypography.inkMuted,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Strip status lokasi ringkas (hanya ditampilkan saat ada sesi presensi aktif yang belum diabsen).
  Widget _buildCompactGpsLocationStrip() {
    Color bgColor = const Color(0xFFECFDF5);
    Color borderColor = const Color(0xFFA7F3D0);
    Color iconColor = const Color(0xFF15803D);
    Color textColor = const Color(0xFF14532D);
    IconData iconData = Icons.my_location_rounded;
    String statusText =
        'Dalam radius sekolah (${_formatDistanceIndonesian(_distanceToSchool)})';

    if (_isCheckingGps) {
      bgColor = const Color(0xFFEFF6FF);
      borderColor = const Color(0xFFBFDBFE);
      iconColor = brightBlue;
      textColor = navyDark;
      iconData = Icons.gps_fixed_rounded;
      statusText = 'Memeriksa posisi GPS...';
    } else if (_isMockLocationBlocked) {
      bgColor = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFECACA);
      iconColor = redDanger;
      textColor = const Color(0xFFB91C1C);
      iconData = Icons.gpp_bad_rounded;
      statusText = 'Lokasi palsu terdeteksi';
    } else if (!_gpsReady || _gpsPermissionDenied) {
      bgColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFFDE68A);
      iconColor = const Color(0xFFB45309);
      textColor = const Color(0xFF78350F);
      iconData = Icons.location_off_outlined;
      statusText = 'GPS belum aktif • ketuk untuk periksa';
    } else if (_distanceToSchool > _activeMaxRadius) {
      bgColor = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFECACA);
      iconColor = redDanger;
      textColor = const Color(0xFFB91C1C);
      iconData = Icons.location_searching_rounded;
      statusText =
          'Jarak ${_formatDistanceIndonesian(_distanceToSchool)} • maks ${_formatDistanceIndonesian(_activeMaxRadius)}';
    } else if (_gpsAccuracy > _activeMaxAccuracy) {
      bgColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFFDE68A);
      iconColor = const Color(0xFFB45309);
      textColor = const Color(0xFF78350F);
      iconData = Icons.gps_not_fixed_rounded;
      statusText =
          'Dalam radius (${_formatDistanceIndonesian(_distanceToSchool)}) • akurasi ${_gpsAccuracy.round()} m';
    }

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _isCheckingGps ? null : _refreshGpsStatus,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              if (_isCheckingGps)
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: brightBlue,
                  ),
                )
              else
                Icon(iconData, color: iconColor, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.tabularNumStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              if (!_isCheckingGps) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.refresh_rounded,
                  size: 16,
                  color: iconColor.withValues(alpha: 0.85),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Badge status tenang untuk sesi yang sudah dipresensi/izin/sakit oleh siswa.
  Widget _buildAttendedStatusBadge({
    required String status,
    required String attendedTimeWita,
  }) {
    final String lower = status.trim().toLowerCase();
    Color bg = const Color(0xFFECFDF5);
    Color textColor = const Color(0xFF15803D);
    IconData icon = Icons.check_circle_rounded;
    String label =
        attendedTimeWita.isNotEmpty ? 'Hadir • $attendedTimeWita' : 'Hadir';

    if (lower == 'izin') {
      bg = const Color(0xFFEFF6FF);
      textColor = brightBlue;
      icon = Icons.assignment_turned_in_rounded;
      label = 'Izin';
    } else if (lower == 'sakit') {
      bg = const Color(0xFFFFFBEB);
      textColor = const Color(0xFFB45309);
      icon = Icons.medical_services_outlined;
      label = 'Sakit';
    } else if (lower == 'alpa' || lower == 'alpha') {
      bg = const Color(0xFFFEF2F2);
      textColor = redDanger;
      icon = Icons.cancel_outlined;
      label = 'Alpa';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: textColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.tabularNumStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu Sesi Presensi Aktif (dipakai di Beranda Siswa & untuk sesi aktif di luar hari terpilih pada Tab Jadwal).
  Widget _buildActiveSessionCard({
    required StudentScheduleSessionDetail detail,
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
    required List<String> availableSubjects,
    required Set<int> scheduledWeekdays,
  }) {
    final bool isPending = detail.attendanceStatus.isEmpty;
    final int pertemuanKe = detail.pertemuanKe ?? 1;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openScheduleDetailScreen(
          detail: detail,
          uid: uid,
          namaLengkap: namaLengkap,
          nisnSiswa: nisnSiswa,
          kelasSiswa: kelasSiswa,
          availableSubjects: availableSubjects,
          scheduledWeekdays: scheduledWeekdays,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isPending ? brightBlue : const Color(0xFFE2E8F0),
              width: isPending ? 1.4 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: (isPending ? brightBlue : navyDark)
                    .withValues(alpha: isPending ? 0.06 : 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Baris Atas: Badge hidup `Sesi Dibuka` + Pertemuan + Chevron
              Row(
                children: [
                  _buildScheduleStatusPill('Sesi Dibuka'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pertemuan $pertemuanKe',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: AppTypography.clockStatus(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTypography.inkHint,
                  ),
                ],
              ),
              const SizedBox(height: 9),

              // Nama Mata Pelajaran
              Text(
                detail.subjectName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.primaryInfo(
                  fontSize: 15,
                  color: navyDark,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 4),

              // Meta: Jam WITA • Ruang • Guru
              Text(
                '${detail.timeRangeLabel} • ${detail.cleanRoomName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.clockStatus(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTypography.inkSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail.teacherLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.supporting(
                  fontSize: 12,
                  fontWeight: detail.isTeacherLinked
                      ? FontWeight.w500
                      : FontWeight.w400,
                  color: detail.isTeacherLinked
                      ? AppTypography.inkSecondary
                      : AppTypography.inkMuted,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),

              // Baris Aksi / Status Instan
              if (isPending)
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: navyDark,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => _bukaHalamanPresensi(
                      subject: detail.subjectName,
                      className: kelasSiswa != '-' ? kelasSiswa : null,
                      sessionId: detail.sessionId,
                      scheduleId: detail.scheduleId.isNotEmpty
                          ? detail.scheduleId
                          : null,
                      room: detail.cleanRoomName,
                      teacherName: detail.teacherRawName,
                      sessionTime: detail.timeRangeLabel,
                    ),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: Text(
                      'Presensi',
                      style: AppTypography.button(
                        fontSize: 13.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                )
              else
                _buildAttendedStatusBadge(
                  status: detail.attendanceStatus,
                  attendedTimeWita: detail.isPendingSync
                      ? 'Menunggu sinkronisasi'
                      : detail.recordedTimeWita,
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDistanceIndonesian(double meters) {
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

  // ==================== TAB 1: JADWAL PELAJARAN ====================
  ({Color bg, Color border, Color text}) _studentCategoryRoomBadgePalette({
    required String kategoriJadwal,
    required String rawRuang,
  }) {
    final bool isMapil = ScheduleFormatHelper.isMapelPilihan(
      kategoriJadwal: kategoriJadwal,
      ruangan: rawRuang,
    );
    final String lower = rawRuang.trim().toLowerCase();
    if (isMapil) {
      if (lower.contains('r1')) {
        return (
          bg: const Color(0xFFEEF2FF),
          border: const Color(0xFFC7D2FE),
          text: const Color(0xFF4338CA),
        );
      }
      if (lower.contains('r2')) {
        return (
          bg: const Color(0xFFECFDF5),
          border: const Color(0xFFA7F3D0),
          text: const Color(0xFF047857),
        );
      }
      if (lower.contains('r3')) {
        return (
          bg: const Color(0xFFFFFBEB),
          border: const Color(0xFFFDE68A),
          text: const Color(0xFFB45309),
        );
      }
      return (
        bg: const Color(0xFFF3E8FF),
        border: const Color(0xFFD8B4FE),
        text: const Color(0xFF6B21A8),
      );
    }
    return (
      bg: const Color(0xFFF1F5F9),
      border: const Color(0xFFCBD5E1),
      text: const Color(0xFF334155),
    );
  }

  Widget _buildStudentScheduleCard({
    required StudentScheduleSessionDetail detail,
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
    required List<String> availableSubjects,
    required Set<int> scheduledWeekdays,
  }) {
    final bool isMapil = detail.categoryLabel == 'Mapel Pilihan';
    final String categoryRoomBadgeLabel = detail.cleanRoomName != '-'
        ? '${detail.categoryLabel} • ${detail.cleanRoomName}'
        : detail.categoryLabel;
    final ({Color bg, Color border, Color text}) roomPalette =
        _studentCategoryRoomBadgePalette(
      kategoriJadwal: detail.categoryLabel,
      rawRuang: detail.cleanRoomName,
    );

    final String statusLabel = detail.resolvedStatusLabel;
    final bool isLiveOpenForAttendance = detail.canSubmitPresenceNow;
    final bool isHadirToday = detail.isToday && statusLabel == 'Hadir';

    final Color borderColor = isLiveOpenForAttendance
        ? brightBlue
        : (isHadirToday ? const Color(0xFFBBF7D0) : const Color(0xFFE2E8F0));

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openScheduleDetailScreen(
            detail: detail,
            uid: uid,
            namaLengkap: namaLengkap,
            nisnSiswa: nisnSiswa,
            kelasSiswa: kelasSiswa,
            availableSubjects: availableSubjects,
            scheduledWeekdays: scheduledWeekdays,
          ),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: borderColor,
                width: isLiveOpenForAttendance ? 1.4 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: (isLiveOpenForAttendance ? brightBlue : navyDark)
                      .withValues(alpha: isLiveOpenForAttendance ? 0.06 : 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: isLiveOpenForAttendance
                            ? const Color(0xFFF0FDFA)
                            : (isHadirToday
                                ? const Color(0xFFF0FDF4)
                                : const Color(0xFFEAF2FF)),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        detail.subjectIcon,
                        color: isLiveOpenForAttendance
                            ? tealAccent
                            : (isHadirToday
                                ? const Color(0xFF15803D)
                                : detail.subjectIconColor),
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  detail.timeRangeLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.clockStatus(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildScheduleStatusPill(
                                statusLabel,
                                compact: true,
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: AppTypography.inkHint,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            detail.subjectName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.primaryInfo(
                              fontSize: 14.5,
                              color: navyDark,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            detail.teacherLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.supporting(
                              fontSize: 12,
                              fontWeight: detail.isTeacherLinked
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: detail.isTeacherLinked
                                  ? AppTypography.inkSecondary
                                  : AppTypography.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: roomPalette.bg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: roomPalette.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isMapil
                                          ? Icons.auto_awesome_mosaic_outlined
                                          : Icons.meeting_room_outlined,
                                      size: 12,
                                      color: roomPalette.text,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        categoryRoomBadgeLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.subtitle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: roomPalette.text,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isHadirToday &&
                                  (detail.recordedTimeWita.isNotEmpty ||
                                      detail.isPendingSync))
                                Text(
                                  detail.isPendingSync
                                      ? 'Menunggu sinkronisasi'
                                      : 'Tercatat ${detail.recordedTimeWita}',
                                  style: AppTypography.clockStatus(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: detail.isPendingSync
                                        ? const Color(0xFFB45309)
                                        : const Color(0xFF15803D),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (isLiveOpenForAttendance) ...[
                  const SizedBox(height: 11),
                  const Divider(
                    height: 1,
                    thickness: 0.8,
                    color: Color(0xFFF1F5F9),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Sesi presensi dibuka guru',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.subtitle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF0F766E),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 36,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: navyDark,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => _bukaHalamanPresensi(
                            subject: detail.subjectName,
                            className: kelasSiswa != '-' ? kelasSiswa : null,
                            sessionId: detail.sessionId,
                            scheduleId: detail.scheduleId.isNotEmpty
                                ? detail.scheduleId
                                : null,
                            room: detail.cleanRoomName,
                            teacherName: detail.teacherRawName,
                            sessionTime: detail.timeRangeLabel,
                          ),
                          icon: const Icon(Icons.camera_alt_outlined, size: 16),
                          label: Text(
                            'Presensi',
                            style: AppTypography.button(
                              fontSize: 12.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildJadwalTab({
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
    required List<StudentScheduleSessionDetail> allScheduleDetails,
    required List<StudentScheduleSessionDetail> activeSessionDetails,
    required List<String> availableSubjects,
    required Set<int> scheduledWeekdays,
  }) {
    final Set<String> activeDaysSet = <String>{};
    for (final StudentScheduleSessionDetail d in allScheduleDetails) {
      final String day = d.dayName.trim().toLowerCase();
      if (day.isNotEmpty) activeDaysSet.add(day);
    }

    final bool hasFridaySchedule = activeDaysSet.contains('jumat');
    final List<String> visibleDays = hasFridaySchedule
        ? const <String>['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat']
        : const <String>['Senin', 'Selasa', 'Rabu', 'Kamis'];

    final DateTime nowWita = _nowWita();
    final String actualTodayName = _dayNameFromDate(nowWita);
    final bool todayHasSchedule =
        activeDaysSet.contains(actualTodayName.toLowerCase());
    final bool isNonKbmDayToday = (nowWita.weekday >= 5) && !todayHasSchedule;

    final String effectiveHari = (!_userManuallyPickedHari && isNonKbmDayToday)
        ? 'Senin'
        : (visibleDays.contains(_selectedHari)
            ? _selectedHari
            : visibleDays.first);

    final List<StudentScheduleSessionDetail> dayDetails = allScheduleDetails
        .where(
          (d) =>
              d.dayName.toLowerCase().trim() ==
              effectiveHari.toLowerCase().trim(),
        )
        .toList();

    final Set<String> shownTodaySessionIds = <String>{
      for (final StudentScheduleSessionDetail d in dayDetails)
        if (d.isToday && d.sessionId.isNotEmpty) d.sessionId,
    };

    // Sesi aktif yang belum muncul di kartu jadwal hari terpilih (mis. sesi pengganti
    // atau saat siswa sedang melihat tab hari lain) ditampilkan di bagian atas Tab Jadwal.
    final List<StudentScheduleSessionDetail> unmatchedActiveDetails =
        activeSessionDetails
            .where((s) => !shownTodaySessionIds.contains(s.sessionId))
            .toList();

    final String sessionCountBadge = '${dayDetails.length} Sesi';

    if (ResponsiveLayout.isDesktop(context)) {
      final String desktopSelectedDay = _selectedDesktopHari ?? effectiveHari;
      final List<StudentScheduleSessionDetail> baseDesktopList =
          desktopSelectedDay == 'Semua'
              ? allScheduleDetails
              : allScheduleDetails
                  .where(
                    (d) =>
                        d.dayName.toLowerCase().trim() ==
                        desktopSelectedDay.toLowerCase().trim(),
                  )
                  .toList();

      final String q = _jadwalDesktopQuery.trim().toLowerCase();
      final List<StudentScheduleSessionDetail> filteredDesktopList = q.isEmpty
          ? baseDesktopList
          : baseDesktopList.where((StudentScheduleSessionDetail d) {
              return d.subjectName.toLowerCase().contains(q) ||
                  d.teacherLabel.toLowerCase().contains(q) ||
                  d.cleanRoomName.toLowerCase().contains(q) ||
                  d.dayName.toLowerCase().contains(q);
            }).toList();

      final List<DesktopFilterOption> dayOptions = <DesktopFilterOption>[
        DesktopFilterOption(
          value: 'Semua',
          label: 'Semua Hari',
          count: allScheduleDetails.length,
        ),
        for (final String hari in visibleDays)
          DesktopFilterOption(
            value: hari,
            label: hari,
            count: allScheduleDetails
                .where(
                  (d) => d.dayName.toLowerCase().trim() == hari.toLowerCase(),
                )
                .length,
          ),
      ];

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(0, 22, 0, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (activeSessionDetails.isNotEmpty) ...[
              Row(
                children: [
                  Text(
                    'Sesi Presensi Aktif',
                    style: AppTypography.sectionTitle(
                      fontSize: 15.5,
                      color: AppTypography.inkHeading,
                    ),
                  ),
                  const Spacer(),
                  DesktopStatusDot(
                    label: '${activeSessionDetails.length} sesi dibuka',
                    color: tealAccent,
                    textColor: const Color(0xFF0F766E),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (int i = 0; i < activeSessionDetails.length; i++) ...[
                _buildActiveSessionCard(
                  detail: activeSessionDetails[i],
                  uid: uid,
                  namaLengkap: namaLengkap,
                  nisnSiswa: nisnSiswa,
                  kelasSiswa: kelasSiswa,
                  availableSubjects: availableSubjects,
                  scheduledWeekdays: scheduledWeekdays,
                ),
                if (i < activeSessionDetails.length - 1)
                  const SizedBox(height: 10),
              ],
              const SizedBox(height: 18),
            ],
            DesktopFilterToolbar(
              options: dayOptions,
              selectedValue: desktopSelectedDay,
              onSelected: (String value) {
                setState(() {
                  _selectedDesktopHari = value;
                  if (value != 'Semua') {
                    _selectedHari = value;
                    _userManuallyPickedHari = true;
                  }
                });
              },
              searchHint: 'Cari mata pelajaran, guru, atau ruang...',
              onSearchChanged: (String v) =>
                  setState(() => _jadwalDesktopQuery = v),
              onClearSearch: () => setState(() => _jadwalDesktopQuery = ''),
            ),
            const SizedBox(height: 14),
            DesktopDataTableCard(
              emptyIcon: Icons.calendar_today_outlined,
              emptyTitle: desktopSelectedDay == 'Semua'
                  ? 'Belum ada jadwal pelajaran tercatat'
                  : 'Tidak ada jadwal pada hari $desktopSelectedDay',
              emptySubtitle:
                  'Jadwal kelas diatur oleh Administrator sekolah sesuai tahun ajaran aktif.',
              columns: const <DesktopTableColumn>[
                DesktopTableColumn(label: 'Hari', fixedWidth: 96),
                DesktopTableColumn(label: 'Waktu (WITA)', fixedWidth: 128),
                DesktopTableColumn(label: 'Mata Pelajaran', flex: 3),
                DesktopTableColumn(label: 'Guru Pengampu', flex: 2),
                DesktopTableColumn(label: 'Ruangan', flex: 1),
                DesktopTableColumn(label: 'Status', fixedWidth: 130),
                DesktopTableColumn(
                  label: 'Aksi',
                  fixedWidth: 112,
                  alignment: Alignment.centerRight,
                ),
              ],
              rows: filteredDesktopList.map((StudentScheduleSessionDetail d) {
                return DesktopTableRowData(
                  onTap: () => _openScheduleDetailScreen(
                    detail: d,
                    uid: uid,
                    namaLengkap: namaLengkap,
                    nisnSiswa: nisnSiswa,
                    kelasSiswa: kelasSiswa,
                    availableSubjects: availableSubjects,
                    scheduledWeekdays: scheduledWeekdays,
                  ),
                  cells: <Widget>[
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          d.dayName,
                          style: AppTypography.primaryInfo(
                            fontSize: 13,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        if (d.isToday)
                          Text(
                            'Hari ini',
                            style: AppTypography.supporting(
                              fontSize: 11,
                              color: tealAccent,
                            ),
                          ),
                      ],
                    ),
                    Text(
                      d.timeRangeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.dataValue(
                        fontSize: 12.5,
                        color: AppTypography.inkBody,
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          d.subjectName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.primaryInfo(
                            fontSize: 13.5,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        if (d.categoryLabel.isNotEmpty)
                          Text(
                            d.categoryLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.supporting(
                              fontSize: 11.5,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                      ],
                    ),
                    Text(
                      d.teacherLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 12.5,
                        color: d.isTeacherLinked
                            ? AppTypography.inkBody
                            : AppTypography.inkMuted,
                      ),
                    ),
                    Text(
                      d.cleanRoomName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 12.5,
                        color: AppTypography.inkSecondary,
                      ),
                    ),
                    _buildDesktopScheduleStatusDot(d.resolvedStatusLabel),
                    if (d.canSubmitPresenceNow)
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: navyDark,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          minimumSize: Size.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () => _bukaHalamanPresensi(
                          subject: d.subjectName,
                          className: kelasSiswa != '-' ? kelasSiswa : null,
                          sessionId: d.sessionId,
                          scheduleId:
                              d.scheduleId.isNotEmpty ? d.scheduleId : null,
                          room: d.cleanRoomName,
                          teacherName: d.teacherRawName,
                          sessionTime: d.timeRangeLabel,
                        ),
                        child: Text(
                          'Presensi',
                          style: AppTypography.button(
                            fontSize: 12,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else
                      DesktopGhostAction(
                        label: 'Detail',
                        onPressed: () => _openScheduleDetailScreen(
                          detail: d,
                          uid: uid,
                          namaLengkap: namaLengkap,
                          nisnSiswa: nisnSiswa,
                          kelasSiswa: kelasSiswa,
                          availableSubjects: availableSubjects,
                          scheduledWeekdays: scheduledWeekdays,
                        ),
                      ),
                  ],
                );
              }).toList(),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 0A. SESI PRESENSI AKTIF YANG TIDAK MASUK JADWAL HARI TERPILIH
          if (unmatchedActiveDetails.isNotEmpty) ...[
            Row(
              children: [
                Text(
                  'SESI PRESENSI AKTIF',
                  style: AppTypography.groupLabel(),
                ),
                const Spacer(),
                Text(
                  '${unmatchedActiveDetails.length} Sesi',
                  style: AppTypography.clockStatus(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0F766E),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < unmatchedActiveDetails.length; i++) ...[
              _buildActiveSessionCard(
                detail: unmatchedActiveDetails[i],
                uid: uid,
                namaLengkap: namaLengkap,
                nisnSiswa: nisnSiswa,
                kelasSiswa: kelasSiswa,
                availableSubjects: availableSubjects,
                scheduledWeekdays: scheduledWeekdays,
              ),
              if (i < unmatchedActiveDetails.length - 1)
                const SizedBox(height: 10),
            ],
            const SizedBox(height: 16),
          ],

          // 0B. BANNER INFO HARI NON-KBM (Jumat tanpa jadwal / Sabtu / Minggu)
          if (isNonKbmDayToday &&
              !_userManuallyPickedHari &&
              effectiveHari == 'Senin') ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: brightBlue.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: brightBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Hari ini tidak ada jadwal KBM reguler — menampilkan jadwal Senin',
                      style: AppTypography.subtitle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: navyDark,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 1. FILTER HARI DINAMIS (Senin–Kamis, + Jumat hanya jika ada jadwal Jumat)
          Row(
            children: List<Widget>.generate(visibleDays.length, (index) {
              final String hari = visibleDays[index];
              final bool isSelected = effectiveHari == hari;
              final bool hasDaySchedule =
                  activeDaysSet.contains(hari.toLowerCase());
              final bool hasLiveTodayOnPill = activeSessionDetails.isNotEmpty &&
                  hari.toLowerCase() == actualTodayName.toLowerCase();
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: index == visibleDays.length - 1 ? 0 : 6,
                  ),
                  child: Material(
                    color: isSelected ? navyDark : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() {
                        _selectedHari = hari;
                        _userManuallyPickedHari = true;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color:
                                isSelected ? navyDark : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                hari,
                                maxLines: 1,
                                style: AppTypography.subtitle(
                                  color: isSelected ? Colors.white : navyDark,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0.0,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: hasLiveTodayOnPill
                                    ? const Color(0xFF14B8A6)
                                    : (hasDaySchedule
                                        ? (isSelected
                                            ? const Color(0xFF93C5FD)
                                            : brightBlue)
                                        : Colors.transparent),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),

          // 1B. HEADER RINGKASAN HARI & METRIK SESI
          Row(
            children: [
              Expanded(
                child: Text(
                  'Jadwal Hari $effectiveHari',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionTitle(
                    fontSize: 16,
                    color: AppTypography.inkHeading,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  sessionCountBadge,
                  style: AppTypography.clockStatus(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: brightBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. DAFTAR KARTU MATA PELAJARAN INTERAKTIF & REAL-TIME
          if (dayDetails.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 38,
                    color: Color(0xFF94A3B8),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Belum ada jadwal pelajaran untuk hari $effectiveHari. Jadwal kelas diatur oleh Administrator sekolah.',
                    textAlign: TextAlign.center,
                    style: AppTypography.supporting(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppTypography.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: dayDetails.length,
              itemBuilder: (context, index) => _buildStudentScheduleCard(
                detail: dayDetails[index],
                uid: uid,
                namaLengkap: namaLengkap,
                nisnSiswa: nisnSiswa,
                kelasSiswa: kelasSiswa,
                availableSubjects: availableSubjects,
                scheduledWeekdays: scheduledWeekdays,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAnnouncementsSection() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('announcements')
          .orderBy('createdAt', descending: true)
          .limit(25)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const SizedBox.shrink();
        }

        final docs = snapshot.data!.docs
            .where((doc) {
              final data = doc.data();
              final target =
                  data['target_role']?.toString().toLowerCase() ?? 'semua';
              return target == 'semua' || target == 'siswa';
            })
            .take(3)
            .toList();

        if (docs.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Papan Pengumuman',
                    style: AppTypography.sectionTitle(
                      fontSize: 16,
                      color: AppTypography.inkHeading,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...docs.map((doc) {
              final data = doc.data();
              final title = data['title'] ?? 'Pengumuman';
              final message = data['message'] ?? '';
              
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.campaign_rounded, color: Color(0xFF0284C7), size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF075985),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            message,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF0369A1),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  // ==================== TAB 2: RIWAYAT KEHADIRAN ====================
  Widget _buildRiwayatFilterCard({
    required String label,
    required int count,
    required Color bgColor,
    required Color textColor,
    required bool isSelected,
    required VoidCallback onTap,
    bool isDarkFill = false,
  }) {
    final Color activeBorderColor = isDarkFill ? brightBlue : navyDark;
    final Color idleBorderColor =
        isDarkFill ? navyDark : textColor.withValues(alpha: 0.24);

    return Material(
      color: bgColor,
      elevation: isSelected ? 2 : 0,
      shadowColor: navyDark.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isSelected ? activeBorderColor : idleBorderColor,
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$count',
                  style: AppTypography.tabularNumStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                    useDisplayFont: true,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRiwayatTab({
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
    required List<Map<String, dynamic>> attendanceList,
    required List<String> availableSubjects,
    required Set<int> scheduledWeekdays,
    required String kelasDisplay,
  }) {
    final List<String> subjectFilterOptions = <String>[
      _allMapelFilter,
      ...availableSubjects,
    ];
    final String activeMapelFilter =
        subjectFilterOptions.contains(_selectedRiwayatMapel)
            ? _selectedRiwayatMapel
            : _allMapelFilter;

    // Hitung jumlah sesi riwayat per mata pelajaran untuk indikator di SubjectPickerSheet
    final Map<String, int> sessionCountsBySubject = <String, int>{};
    for (final Map<String, dynamic> item in attendanceList) {
      if (item['isDailyLeave'] == true) continue;
      final String mKey = (item['mapel'] ?? '').toString().trim().toLowerCase();
      if (mKey.isEmpty) continue;
      sessionCountsBySubject[mKey] = (sessionCountsBySubject[mKey] ?? 0) + 1;
    }

    final List<Map<String, dynamic>> subjectScopedAttendance =
        activeMapelFilter == _allMapelFilter
            ? attendanceList
            : attendanceList.where((item) {
                final String itemMapel =
                    (item['mapel'] ?? '').toString().trim().toLowerCase();
                return itemMapel == activeMapelFilter.toLowerCase();
              }).toList();

    int hadirCount = 0;
    int izinCount = 0;
    int sakitCount = 0;
    int alpaCount = 0;

    for (final item in subjectScopedAttendance) {
      final String stLower =
          (item['status'] ?? 'Hadir').toString().trim().toLowerCase();
      if (stLower == 'hadir') {
        hadirCount++;
      } else if (stLower == 'izin') {
        izinCount++;
      } else if (stLower == 'sakit') {
        sakitCount++;
      } else if (stLower == 'alpha' || stLower == 'alpa') {
        alpaCount++;
      }
    }

    final int scopedTotalPertemuan = subjectScopedAttendance.length;
    final double scopedPersentaseKehadiran =
        _safePercentage(hadirCount, scopedTotalPertemuan);
    final String attendancePercentLabel = scopedTotalPertemuan == 0
        ? '—'
        : '${scopedPersentaseKehadiran.round()}%';

    final List<Map<String, dynamic>> filteredAttendance =
        subjectScopedAttendance.where((item) {
      if (_selectedRiwayatFilter == 'Semua') return true;
      final String stLower =
          (item['status'] ?? 'Hadir').toString().trim().toLowerCase();
      if (_selectedRiwayatFilter == 'Hadir') return stLower == 'hadir';
      if (_selectedRiwayatFilter == 'Izin') return stLower == 'izin';
      if (_selectedRiwayatFilter == 'Sakit') return stLower == 'sakit';
      if (_selectedRiwayatFilter == 'Alpa') {
        return stLower == 'alpha' || stLower == 'alpa';
      }
      return true;
    }).toList();

    if (ResponsiveLayout.isDesktop(context)) {
      return SingleChildScrollView(
        controller: _riwayatScrollController,
        padding: const EdgeInsets.fromLTRB(0, 22, 0, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. 4 Kartu KPI Ringkas (Anti-Kaku)
            Row(
              children: [
                Expanded(
                  child: DesktopKpiCard(
                    label: 'Kehadiran',
                    value: attendancePercentLabel,
                    icon: Icons.pie_chart_outline_rounded,
                    iconColor: scopedTotalPertemuan > 0 &&
                            scopedPersentaseKehadiran < 75.0
                        ? redDanger
                        : navyDark,
                    valueColor: scopedTotalPertemuan > 0 &&
                            scopedPersentaseKehadiran < 75.0
                        ? redDanger
                        : AppTypography.inkHeading,
                    subtitle: '$scopedTotalPertemuan pertemuan',
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: DesktopKpiCard(
                    label: 'Hadir',
                    value: '$hadirCount',
                    icon: Icons.check_circle_outline_rounded,
                    iconColor: const Color(0xFF059669),
                    isActive: _selectedRiwayatFilter == 'Hadir',
                    onTap: () =>
                        setState(() => _selectedRiwayatFilter = 'Hadir'),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: DesktopKpiCard(
                    label: 'Izin / Sakit',
                    value: '${izinCount + sakitCount}',
                    icon: Icons.assignment_outlined,
                    iconColor: brightBlue,
                    subtitle: '$izinCount izin • $sakitCount sakit',
                    isActive: _selectedRiwayatFilter == 'Izin' ||
                        _selectedRiwayatFilter == 'Sakit',
                    onTap: () =>
                        setState(() => _selectedRiwayatFilter = 'Izin'),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: DesktopKpiCard(
                    label: 'Alpa',
                    value: '$alpaCount',
                    icon: Icons.cancel_outlined,
                    iconColor: alpaCount > 0
                        ? redDanger
                        : const Color(0xFF64748B),
                    valueColor: alpaCount > 0 ? redDanger : null,
                    isActive: _selectedRiwayatFilter == 'Alpa',
                    onTap: () =>
                        setState(() => _selectedRiwayatFilter = 'Alpa'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 2. Filter Toolbar Satu Baris (Status + Mapel Dropdown + Ajukan Izin)
            DesktopFilterToolbar(
              options: <DesktopFilterOption>[
                DesktopFilterOption(
                  value: 'Semua',
                  label: 'Semua',
                  count: subjectScopedAttendance.length,
                ),
                DesktopFilterOption(
                  value: 'Hadir',
                  label: 'Hadir',
                  count: hadirCount,
                ),
                DesktopFilterOption(
                  value: 'Izin',
                  label: 'Izin',
                  count: izinCount,
                ),
                DesktopFilterOption(
                  value: 'Sakit',
                  label: 'Sakit',
                  count: sakitCount,
                ),
                DesktopFilterOption(
                  value: 'Alpa',
                  label: 'Alpa',
                  count: alpaCount,
                ),
              ],
              selectedValue: _selectedRiwayatFilter,
              onSelected: (String value) => setState(() {
                _selectedRiwayatFilter = value;
                _isRiwayatFabExtended = true;
              }),
              trailingAction: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: activeMapelFilter,
                        isDense: true,
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: AppTypography.inkMuted,
                        ),
                        style: AppTypography.subtitle(
                          fontSize: 12.5,
                          color: AppTypography.inkHeading,
                        ),
                        items: subjectFilterOptions.map((String m) {
                          return DropdownMenuItem<String>(
                            value: m,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 190),
                              child: Text(
                                m,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: (String? value) {
                          if (value == null) return;
                          setState(() {
                            _selectedRiwayatMapel = value;
                            _isRiwayatFabExtended = true;
                          });
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 3. Tabel Riwayat Kehadiran
            DesktopDataTableCard(
              emptyIcon: Icons.history_toggle_off_rounded,
              emptyTitle: attendanceList.isEmpty
                  ? 'Belum ada riwayat kehadiran tercatat'
                  : 'Tidak ada riwayat untuk filter yang dipilih',
              emptySubtitle: attendanceList.isEmpty
                  ? 'Catatan presensi dan pengajuan izin atau sakit Anda akan tampil otomatis di sini.'
                  : 'Coba ubah filter status atau mata pelajaran untuk melihat catatan lainnya.',
              emptyAction: attendanceList.isNotEmpty
                  ? OutlinedButton(
                      onPressed: () => setState(() {
                        _selectedRiwayatFilter = 'Semua';
                        _selectedRiwayatMapel = _allMapelFilter;
                      }),
                      child: const Text('Tampilkan Semua Riwayat'),
                    )
                  : null,
              columns: const <DesktopTableColumn>[
                DesktopTableColumn(label: 'Tanggal', fixedWidth: 160),
                DesktopTableColumn(label: 'Waktu', fixedWidth: 132),
                DesktopTableColumn(label: 'Mata Pelajaran', flex: 3),
                DesktopTableColumn(label: 'Status', fixedWidth: 118),
                DesktopTableColumn(label: 'Keterangan', flex: 3),
              ],
              rows: filteredAttendance.map((Map<String, dynamic> item) {
                final String mapel =
                    (item['mapel'] ?? 'Mata Pelajaran').toString();
                final String waktuText = (item['waktuText'] ?? '-').toString();
                final List<String> parts = waktuText.split(' • ');
                final String tanggalCol =
                    parts.isNotEmpty ? parts.first.trim() : '-';
                final String waktuCol = parts.length > 1
                    ? parts.sublist(1).join(' • ').trim()
                    : '-';
                final String status = _normalizeAttendanceStatusDisplay(
                  (item['status'] ?? 'Hadir').toString(),
                );
                final String catatan = (item['catatan'] ?? '').toString().trim();
                final String verif =
                    (item['verificationStatus'] ?? '').toString().trim();
                final bool isPendingSync = item['isPendingSync'] == true;
                final String noteText = catatan.isNotEmpty
                    ? catatan
                    : (isPendingSync
                        ? 'Menunggu sinkronisasi jaringan'
                        : (verif.isNotEmpty ? verif : '—'));

                return DesktopTableRowData(
                  cells: <Widget>[
                    Text(
                      tanggalCol,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.dataValue(
                        fontSize: 12.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    Text(
                      waktuCol,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkSecondary,
                      ),
                    ),
                    Text(
                      mapel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.primaryInfo(
                        fontSize: 13.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    DesktopStatusDot.attendance(status),
                    Text(
                      noteText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.supporting(
                        fontSize: 12.5,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      controller: _riwayatScrollController,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 0. FILTER MATA PELAJARAN (Modal Bottom Sheet Ringkas Sesuai Jadwal Kelas)
          SubjectSelectorField(
            subjects: availableSubjects,
            selectedSubject: activeMapelFilter,
            allOptionLabel: _allMapelFilter,
            modalSubtitle: 'Sesuai jadwal $kelasDisplay',
            sessionCountsBySubject: sessionCountsBySubject,
            totalSessionCount: attendanceList.length,
            fillColor: Colors.white,
            borderRadius: 14,
            borderColor: const Color(0xFFE2E8F0),
            iconColor: brightBlue,
            onChanged: (String value) {
              setState(() {
                _selectedRiwayatMapel = value;
                _isRiwayatFabExtended = true;
              });
            },
          ),
          const SizedBox(height: 10),

          // 1. 2 KARTU RINGKASAN RAMPING (Total Pertemuan & Kehadiran)
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 11,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: navyDark.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Total Pertemuan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$scopedTotalPertemuan',
                          style: AppTypography.tabularNumStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: navyDark,
                            useDisplayFont: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 11,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: navyDark.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Kehadiran',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          attendancePercentLabel,
                          style: AppTypography.tabularNumStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: scopedTotalPertemuan == 0
                                ? const Color(0xFF94A3B8)
                                : navyDark,
                            useDisplayFont: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 2. KARTU FILTER STATUS INTERAKTIF (Semua, Hadir, Izin, Sakit, Alpa)
          Row(
            children: [
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Semua',
                  count: subjectScopedAttendance.length,
                  bgColor: navyDark,
                  textColor: Colors.white,
                  isSelected: _selectedRiwayatFilter == 'Semua',
                  isDarkFill: true,
                  onTap: () => setState(() {
                    _selectedRiwayatFilter = 'Semua';
                    _isRiwayatFabExtended = true;
                  }),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Hadir',
                  count: hadirCount,
                  bgColor: const Color(0xFFDCFCE7),
                  textColor: const Color(0xFF15803D),
                  isSelected: _selectedRiwayatFilter == 'Hadir',
                  onTap: () => setState(() {
                    _selectedRiwayatFilter = 'Hadir';
                    _isRiwayatFabExtended = true;
                  }),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Izin',
                  count: izinCount,
                  bgColor: const Color(0xFFEAF2FF),
                  textColor: brightBlue,
                  isSelected: _selectedRiwayatFilter == 'Izin',
                  onTap: () => setState(() {
                    _selectedRiwayatFilter = 'Izin';
                    _isRiwayatFabExtended = true;
                  }),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Sakit',
                  count: sakitCount,
                  bgColor: const Color(0xFFFEF3C7),
                  textColor: const Color(0xFFB45309),
                  isSelected: _selectedRiwayatFilter == 'Sakit',
                  onTap: () => setState(() {
                    _selectedRiwayatFilter = 'Sakit';
                    _isRiwayatFabExtended = true;
                  }),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Alpa',
                  count: alpaCount,
                  bgColor: const Color(0xFFFEE2E2),
                  textColor: redDanger,
                  isSelected: _selectedRiwayatFilter == 'Alpa',
                  onTap: () => setState(() {
                    _selectedRiwayatFilter = 'Alpa';
                    _isRiwayatFabExtended = true;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 3. DAFTAR KARTU RIWAYAT REAL-TIME DARI FIRESTORE
          if (attendanceList.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.history_toggle_off_rounded,
                    size: 40,
                    color: AppTypography.inkHint,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Belum ada riwayat kehadiran tercatat.',
                    textAlign: TextAlign.center,
                    style: AppTypography.cardTitle(
                      fontSize: 14.5,
                      color: AppTypography.inkHeading,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Catatan presensi dan pengajuan izin atau sakit Anda akan tampil di sini.',
                    textAlign: TextAlign.center,
                    style: AppTypography.supporting(
                      fontSize: 12.5,
                      color: AppTypography.inkMuted,
                    ),
                  ),
                ],
              ),
            )
          else if (filteredAttendance.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.filter_list_off_rounded,
                    size: 38,
                    color: AppTypography.inkHint,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    activeMapelFilter == _allMapelFilter
                        ? 'Tidak ada riwayat berstatus "$_selectedRiwayatFilter".'
                        : (_selectedRiwayatFilter == 'Semua'
                            ? 'Belum ada riwayat untuk $activeMapelFilter.'
                            : 'Tidak ada riwayat "$_selectedRiwayatFilter" untuk $activeMapelFilter.'),
                    textAlign: TextAlign.center,
                    style: AppTypography.cardTitle(
                      fontSize: 14,
                      color: AppTypography.inkHeading,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: brightBlue,
                      side: BorderSide(
                        color: brightBlue.withValues(alpha: 0.35),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => setState(() {
                      _selectedRiwayatFilter = 'Semua';
                      _selectedRiwayatMapel = _allMapelFilter;
                    }),
                    child: const Text(
                      'Tampilkan Semua Riwayat',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredAttendance.length,
              itemBuilder: (context, index) {
                final Map<String, dynamic> item = filteredAttendance[index];
                final String mapel =
                    (item['mapel'] ?? 'Mata Pelajaran').toString();
                final String waktuText = (item['waktuText'] ?? '-').toString();
                final String status = _normalizeAttendanceStatusDisplay(
                  (item['status'] ?? 'Hadir').toString(),
                );
                final String catatan = (item['catatan'] ?? '').toString();

                final String stLower = status.toLowerCase();
                Color badgeBg = const Color(0xFFDCFCE7);
                Color badgeColor = const Color(0xFF15803D);
                IconData statusIcon = Icons.check_circle_rounded;

                if (stLower == 'izin') {
                  badgeBg = const Color(0xFFEAF2FF);
                  badgeColor = brightBlue;
                  statusIcon = Icons.assignment_turned_in_rounded;
                } else if (stLower == 'sakit') {
                  badgeBg = const Color(0xFFFEF3C7);
                  badgeColor = const Color(0xFFB45309);
                  statusIcon = Icons.medical_services_rounded;
                } else if (stLower == 'alpha' || stLower == 'alpa') {
                  badgeBg = const Color(0xFFFEE2E2);
                  badgeColor = redDanger;
                  statusIcon = Icons.cancel_rounded;
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: navyDark.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          _subjectIcon(mapel),
                          color: _subjectIconColor(mapel),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mapel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: navyDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              waktuText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.tabularNumStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            if (catatan.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                catatan,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontStyle: FontStyle.italic,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(statusIcon, size: 16, color: badgeColor),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _StudentLeaveRequestPage extends StatefulWidget {
  final String uid;
  final String namaLengkap;
  final String nisnSiswa;
  final String resolvedKelas;
  final List<String> availableSubjects;
  final Set<int> scheduledWeekdays;
  final String? initialSubject;
  final String Function(String) formatKelasDisplay;
  final String Function(DateTime) formatFullIndonesianDate;
  final String Function(DateTime) formatDateKey;
  final String Function(String) normalizeClassName;
  final bool Function(Map<String, dynamic>) isSessionDocFromToday;

  const _StudentLeaveRequestPage({
    required this.uid,
    required this.namaLengkap,
    required this.nisnSiswa,
    required this.resolvedKelas,
    required this.availableSubjects,
    required this.scheduledWeekdays,
    this.initialSubject,
    required this.formatKelasDisplay,
    required this.formatFullIndonesianDate,
    required this.formatDateKey,
    required this.normalizeClassName,
    required this.isSessionDocFromToday,
  });

  @override
  State<_StudentLeaveRequestPage> createState() =>
      _StudentLeaveRequestPageState();
}

class _StudentLeaveRequestPageState extends State<_StudentLeaveRequestPage> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _orangeWarning = Color(0xFFF59E0B);
  static const Color _redDanger = Color(0xFFDC2626);
  static const String _allSubjectsOption = 'Seharian (Semua Mapel)';
  static const int _maxAttachmentBytes = 5 * 1024 * 1024;

  final TextEditingController _alasanController = TextEditingController();
  String _selectedJenis = 'Izin';
  late String _selectedMapel;
  DateTime _selectedDate = DateTime.now();
  bool _isSubmitting = false;
  String? _alasanErrorText;
  String? _attachmentName;
  int? _attachmentSizeBytes;
  Uint8List? _attachmentPreviewBytes;

  @override
  void initState() {
    super.initState();
    final String initSubj = (widget.initialSubject ?? '').trim();
    _selectedMapel =
        initSubj.isNotEmpty && widget.availableSubjects.contains(initSubj)
            ? initSubj
            : _allSubjectsOption;
  }

  bool get _isSelectedDateNonKbm {
    if (widget.scheduledWeekdays.isNotEmpty) {
      return !widget.scheduledWeekdays.contains(_selectedDate.weekday);
    }
    return _selectedDate.weekday >= DateTime.friday;
  }

  String _slugifySubject(String input) {
    final String slug = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return slug.isEmpty ? 'mapel' : slug;
  }

  @override
  void dispose() {
    _alasanController.dispose();
    super.dispose();
  }

  Future<void> _pickAttachment() async {
    if (_isSubmitting) return;
    try {
      final List<PlatformFile> pickedFiles = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['jpg', 'jpeg', 'png', 'pdf'],
      );
      if (pickedFiles.isEmpty || !mounted) return;
      final PlatformFile file = pickedFiles.first;
      final String ext = (file.extension ?? '').toLowerCase();
      Uint8List? preview;
      if (ext == 'jpg' || ext == 'jpeg' || ext == 'png') {
        try {
          preview = await file.readAsBytes();
        } catch (_) {
          preview = null;
        }
      }
      int? fileSize = file.lengthSync() ?? preview?.length;
      if (fileSize == null) {
        try {
          fileSize = await file.length();
        } catch (_) {
          fileSize = null;
        }
      }
      if (!mounted) return;
      if (fileSize != null && fileSize > _maxAttachmentBytes) {
        NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: _redDanger,
            content: Text('Ukuran file melebihi batas maksimal 5 MB.'),
          ),
        );
        return;
      }
      // Batasi ukuran lampiran gambar untuk Firestore (maks 450 KB agar tidak melewati batas 1 MiB)
      if (preview != null && preview.length > 450 * 1024) {
        NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: _redDanger,
            content: Text(
              'Ukuran foto lampiran terlalu besar (> 450 KB). Pilih foto dengan ukuran lebih kecil atau kompres terlebih dahulu.',
            ),
          ),
        );
        return;
      }
      if (ext == 'pdf') {
        NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: Color(0xFFD97706),
            content: Text(
              'Saat ini pratinjau surat di Panel Admin mendukung gambar (JPG/PNG). Gunakan foto surat agar dapat langsung diverifikasi.',
            ),
          ),
        );
        return;
      }
      setState(() {
        _attachmentName = file.name;
        _attachmentSizeBytes = fileSize;
        _attachmentPreviewBytes = preview;
      });
    } catch (_) {
      if (!mounted) return;
      NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _redDanger,
          content: Text('Gagal memilih berkas lampiran. Silakan coba lagi.'),
        ),
      );
    }
  }

  String _formatFileSize(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      helpText: 'PILIH TANGGAL KETIDAKHADIRAN',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      fieldLabelText: 'Masukkan Tanggal',
      errorFormatText: 'Format tanggal tidak valid.',
      errorInvalidText: 'Tanggal di luar rentang.',
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _handleSubmit() async {
    FocusScope.of(context).unfocus();
    final String alasanVal = _alasanController.text.trim();
    if (alasanVal.isEmpty) {
      final String requiredMsg = _selectedJenis == 'Sakit'
          ? 'Keterangan sakit wajib diisi.'
          : 'Keterangan izin wajib diisi.';
      setState(() => _alasanErrorText = requiredMsg);
      NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _redDanger,
          content: Text(requiredMsg),
        ),
      );
      return;
    }

    setState(() {
      _alasanErrorText = null;
      _isSubmitting = true;
    });
    try {
      final bool isFullDay = _selectedMapel == _allSubjectsOption;
      final String tanggalKey = widget.formatDateKey(_selectedDate);
      final String targetDocId = isFullDay
          ? '${widget.uid}_$tanggalKey'
          : '${widget.uid}_${tanggalKey}_${_slugifySubject(_selectedMapel)}';
      final String tanggalLabel =
          widget.formatFullIndonesianDate(_selectedDate);

      // Cek duplikasi pengajuan Izin/Sakit untuk tanggal & mata pelajaran yang sama
      bool alreadyExists = false;
      final DocumentSnapshot<Map<String, dynamic>> existingDirect =
          await FirebaseFirestore.instance
              .collection('izin')
              .doc(targetDocId)
              .get()
              .timeout(const Duration(seconds: 5));
      if (existingDirect.exists) {
        alreadyExists = true;
      } else {
        final QuerySnapshot<Map<String, dynamic>> existingByUser =
            await FirebaseFirestore.instance
                .collection('izin')
                .where('userId', isEqualTo: widget.uid)
                .get()
                .timeout(const Duration(seconds: 5));
        for (final d in existingByUser.docs) {
          final Map<String, dynamic> dData = d.data();
          final String existingKey =
              (dData['tanggalKey'] ?? '').toString().trim();
          if (existingKey != tanggalKey) continue;

          final bool existingIsFullDay = dData['pengajuan_harian'] != false;
          if (existingIsFullDay) {
            alreadyExists = true;
            break;
          }
          if (!isFullDay) {
            final String existingMapel = (dData['mataPelajaran'] ??
                    dData['mata_pelajaran'] ??
                    dData['mapel'] ??
                    '')
                .toString()
                .trim()
                .toLowerCase();
            if (existingMapel == _selectedMapel.trim().toLowerCase()) {
              alreadyExists = true;
              break;
            }
          }
        }
      }

      if (alreadyExists) {
        if (!mounted) return;
        Navigator.of(context).pop((
          status: 'duplicate',
          jenis: _selectedJenis,
          mapel: _selectedMapel,
          date: _selectedDate,
        ));
        return;
      }

      final DateTime now = DateTime.now();
      final DateTime recordDateTime = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        now.hour,
        now.minute,
      );
      final String normalizedClass =
          widget.normalizeClassName(widget.resolvedKelas);
      final String savedMapel = isFullDay ? _allSubjectsOption : _selectedMapel;

      final Map<String, dynamic> leavePayload = {
        'tanggalKey': tanggalKey,
        'tanggalLabel': tanggalLabel,
        'jenis': _selectedJenis,
        'status': _selectedJenis,
        'mataPelajaran': savedMapel,
        'mata_pelajaran': savedMapel,
        'mapel': savedMapel,
        'alasan': alasanVal,
        'keterangan': alasanVal,
        'userId': widget.uid,
        'siswa_id': widget.uid,
        'userName': widget.namaLengkap,
        'nama_lengkap': widget.namaLengkap,
        'nama': widget.namaLengkap,
        'nisn': widget.nisnSiswa,
        'nisn_nip': widget.nisnSiswa,
        'nis_nip': widget.nisnSiswa,
        'kelas': widget.resolvedKelas,
        'kelasNormalized': normalizedClass,
        'pengajuan_harian': isFullDay,
        'status_pengajuan': 'Menunggu',
        'statusVerifikasi': 'Menunggu',
        'status_verifikasi': 'Menunggu',
        'ada_lampiran': _attachmentName != null && _attachmentName!.isNotEmpty,
        if (_attachmentName != null && _attachmentName!.isNotEmpty)
          'lampiran_nama': _attachmentName,
        if (_attachmentPreviewBytes != null)
          'lampiran_base64': base64Encode(_attachmentPreviewBytes!),
        'waktu_absen': Timestamp.fromDate(recordDateTime),
        'createdAt': FieldValue.serverTimestamp(),
        'created_at': FieldValue.serverTimestamp(),
      };

      // 1. Simpan dokumen pengajuan di koleksi `izin`
      await FirebaseFirestore.instance
          .collection('izin')
          .doc(targetDocId)
          .set(leavePayload)
          .timeout(const Duration(seconds: 5));

      // 2. Simpan tepat 1 dokumen di `attendance_records`
      await FirebaseFirestore.instance
          .collection('attendance_records')
          .doc('izin_$targetDocId')
          .set({
        ...leavePayload,
        'jarak_meter': '-',
        'pengajuan_izin': true,
      }).timeout(const Duration(seconds: 5));

      // 3. Jika pengajuan untuk hari ini, sinkronkan ke sesi kelas hari ini yang sudah dibuka Guru
      final String todayKey = widget.formatDateKey(
        DateTime.now().toUtc().add(const Duration(hours: 8)),
      );
      if (tanggalKey == todayKey && normalizedClass.isNotEmpty) {
        try {
          final QuerySnapshot<Map<String, dynamic>> sessionsSnap =
              await FirebaseFirestore.instance
                  .collection('sessions')
                  .get()
                  .timeout(const Duration(seconds: 4));
          for (final sDoc in sessionsSnap.docs) {
            final Map<String, dynamic> sData = sDoc.data();
            final String sClass =
                widget.normalizeClassName((sData['kelas'] ?? '').toString());
            if (sClass != normalizedClass) continue;
            if (!widget.isSessionDocFromToday(sData)) continue;

            final String sessionMapel = (sData['mataPelajaran'] ??
                    sData['mapel'] ??
                    sData['mata_pelajaran'] ??
                    'Mata Pelajaran')
                .toString()
                .trim();
            if (!isFullDay &&
                sessionMapel.toLowerCase() !=
                    _selectedMapel.trim().toLowerCase()) {
              continue;
            }

            final DocumentReference<Map<String, dynamic>> presRef =
                FirebaseFirestore.instance
                    .collection('sessions')
                    .doc(sDoc.id)
                    .collection('presensi')
                    .doc(widget.uid);
            // Jangan menimpa status bila siswa sudah tercatat Hadir pada sesi ini
            final DocumentSnapshot<Map<String, dynamic>> existingPres =
                await presRef.get().timeout(const Duration(seconds: 3));
            final String existingStatus =
                (existingPres.data()?['status'] ?? '').toString().toLowerCase();
            if (existingPres.exists && existingStatus == 'hadir') {
              continue;
            }
            await presRef.set(
              {
                ...leavePayload,
                'uid': widget.uid,
                'mataPelajaran': sessionMapel,
                'mapel': sessionMapel,
                'mata_pelajaran': sessionMapel,
                'jarak_meter': '-',
                'pengajuan_izin': true,
              },
              SetOptions(merge: true),
            ).timeout(const Duration(seconds: 4));
          }
        } catch (_) {
          // Sinkronisasi sesi aktif tetap akan ditarik otomatis oleh panel Guru
        }
      }

      // 4. Beritahu Orang Tua / Wali secara real-time mengenai pengajuan Izin/Sakit
      NotificationService.sendParentAttendanceNotification(
        studentUid: widget.uid,
        studentName: widget.namaLengkap,
        kelas: widget.resolvedKelas,
        mataPelajaran: savedMapel,
        status: _selectedJenis,
        metode: 'Pengajuan Ketidakhadiran',
      );

      if (!mounted) return;
      Navigator.of(context).pop((
        status: 'submitted',
        jenis: _selectedJenis,
        mapel: savedMapel,
        date: _selectedDate,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _redDanger,
          content: Text('Gagal mengirim pengajuan: $e'),
        ),
      );
    }
  }

  Widget _buildCategorySegmentButton({
    required String value,
    required String label,
    required IconData icon,
    required Color activeColor,
  }) {
    final bool isSelected = _selectedJenis == value;
    return Material(
      color: isSelected ? activeColor : _bgSoft,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _isSubmitting
            ? null
            : () => setState(() {
                  _selectedJenis = value;
                  _alasanErrorText = null;
                  if (value == 'Sakit') {
                    _selectedMapel = _allSubjectsOption;
                  }
                }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? activeColor : const Color(0xFFCBD5E1),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected ? Colors.white : _navyDark,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : _navyDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String kelasHeader =
        widget.resolvedKelas.isNotEmpty && widget.resolvedKelas != '-'
            ? widget.formatKelasDisplay(widget.resolvedKelas)
            : '';

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final Widget submitBtn = SizedBox(
      height: isDesktop ? 44 : 48,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: _navyDark,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        onPressed: _isSubmitting ? null : _handleSubmit,
        icon: _isSubmitting
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.send_rounded, size: 18),
        label: Text(
          _isSubmitting ? 'Mengirim...' : 'Kirim Pengajuan',
          style: AppTypography.button(fontSize: 14, color: Colors.white),
        ),
      ),
    );

    return PopScope(
      canPop: !_isSubmitting,
      child: Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: 'Pengajuan Izin / Sakit',
        subtitle: 'SMA Negeri 2 Tondano',
        backEnabled: !_isSubmitting,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: isDesktop ? 24 : 16,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // KARTU IDENTITAS SISWA
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          radius: 20,
                          backgroundColor: Color(0xFFEAF2FF),
                          child: Icon(
                            Icons.person_rounded,
                            color: _brightBlue,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.namaLengkap,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: _navyDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                kelasHeader.isNotEmpty
                                    ? 'NISN: ${widget.nisnSiswa} • $kelasHeader'
                                    : 'NISN: ${widget.nisnSiswa}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.tabularNumStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF2FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 15,
                            color: _brightBlue,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _selectedMapel == _allSubjectsOption
                                  ? 'Pengajuan berlaku untuk satu hari penuh (seluruh mata pelajaran pada tanggal dipilih).'
                                  : 'Pengajuan berlaku khusus untuk mata pelajaran $_selectedMapel pada tanggal dipilih.',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _navyDark,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KARTU FORMULIR PENGAJUAN
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kategori Pengajuan',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: _navyDark,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _buildCategorySegmentButton(
                            value: 'Izin',
                            label: 'Izin',
                            icon: Icons.assignment_turned_in_rounded,
                            activeColor: _brightBlue,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildCategorySegmentButton(
                            value: 'Sakit',
                            label: 'Sakit',
                            icon: Icons.medical_services_rounded,
                            activeColor: _orangeWarning,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Mata Pelajaran',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _navyDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SubjectSelectorField(
                      subjects: widget.availableSubjects,
                      selectedSubject: _selectedMapel,
                      allOptionLabel: _allSubjectsOption,
                      modalSubtitle: kelasHeader.isNotEmpty
                          ? 'Sesuai jadwal $kelasHeader'
                          : null,
                      enabled: !_isSubmitting,
                      fillColor: _bgSoft,
                      borderRadius: 14,
                      borderColor: const Color(0xFFCBD5E1),
                      iconColor: _navyDark,
                      onChanged: (String value) {
                        setState(() => _selectedMapel = value);
                      },
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Tanggal Ketidakhadiran',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _navyDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      color: _bgSoft,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _isSubmitting ? null : _pickDate,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 18,
                                color: _navyDark,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  widget
                                      .formatFullIndonesianDate(_selectedDate),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.tabularNumStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _navyDark,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 20,
                                color: Color(0xFF64748B),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_isSelectedDateNonKbm) ...[
                      const SizedBox(height: 6),
                      const Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 14,
                            color: Color(0xFF64748B),
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Tidak ada jadwal KBM reguler pada hari ini',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Text(
                      'Keterangan',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _navyDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _alasanController,
                      enabled: !_isSubmitting,
                      minLines: 3,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) {
                        if (_alasanErrorText != null) {
                          setState(() => _alasanErrorText = null);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'Tulis alasan ketidakhadiran secara singkat',
                        errorText: _alasanErrorText,
                        hintStyle: const TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF94A3B8),
                        ),
                        filled: true,
                        fillColor: _bgSoft,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: _navyDark,
                            width: 1.5,
                          ),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: _redDanger,
                            width: 1.3,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Bukti Pendukung',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _navyDark,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Opsional',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_attachmentName == null)
                      Material(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _isSubmitting ? null : _pickAttachment,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF2FF),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.attach_file_rounded,
                                    size: 18,
                                    color: _brightBlue,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Lampirkan Bukti',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: _navyDark,
                                        ),
                                      ),
                                      SizedBox(height: 1),
                                      Text(
                                        'Foto atau PDF • Maks. 5 MB',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.upload_rounded,
                                  size: 18,
                                  color: Color(0xFF64748B),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Row(
                          children: [
                            if (_attachmentPreviewBytes != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  _attachmentPreviewBytes!,
                                  width: 44,
                                  height: 44,
                                  fit: BoxFit.cover,
                                ),
                              )
                            else
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEAF2FF),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.picture_as_pdf_rounded,
                                  size: 22,
                                  color: _brightBlue,
                                ),
                              ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _attachmentName!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: _navyDark,
                                    ),
                                  ),
                                  if (_formatFileSize(
                                    _attachmentSizeBytes,
                                  ).isNotEmpty)
                                    Text(
                                      _formatFileSize(_attachmentSizeBytes),
                                      style: AppTypography.tabularNumStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: const Color(0xFF64748B),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Hapus Lampiran',
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              padding: const EdgeInsets.all(6),
                              onPressed: _isSubmitting
                                  ? null
                                  : () {
                                      setState(() {
                                        _attachmentName = null;
                                        _attachmentSizeBytes = null;
                                        _attachmentPreviewBytes = null;
                                      });
                                    },
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (isDesktop)
                      VeloraFormActionFooter(
                        helperNote:
                            'Pengajuan akan diteruskan otomatis ke Guru pengampu & Administrator sekolah.',
                        onCancel: _isSubmitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        primaryAction: submitBtn,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: isDesktop
          ? null
          : VeloraFormBottomBar(
              child: SizedBox(width: double.infinity, child: submitBtn),
            ),
      ),
    );
  }
}
