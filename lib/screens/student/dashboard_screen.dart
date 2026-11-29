import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/device_binding_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/responsive_container.dart';
import '../../widgets/pickers/subject_picker_sheet.dart';
import 'notifications_screen.dart';
import 'presence_screen.dart';
import 'profile_screen.dart';
import '../shared/settings_menu_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _currentIndex = 0;

  // Palet Warna Utama VELORA (Selaras Panel Guru & Panel Admin)
  static const Color navyDark = Color(0xFF0B1F4B);
  static const Color brightBlue = Color(0xFF1E5AA8);
  static const Color tealAccent = Color(0xFF1B8A9E);
  static const Color bgSoft = Color(0xFFF3F6FC);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color orangeWarning = Color(0xFFF59E0B);
  static const Color redDanger = Color(0xFFDC2626);

  // Koordinat SMA Negeri 2 Tondano & Konfigurasi Keamanan Real-Time
  static const double schoolLat = 1.3094;
  static const double schoolLng = 124.9069;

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
  bool _userManuallyPickedHari = false;
  String _selectedRiwayatFilter = 'Semua';
  String _selectedRiwayatMapel = _allMapelFilter;
  String _lastNotificationListenKey = '';

  // Controller & state auto-collapse Material 3 Extended FAB di tab Riwayat
  final ScrollController _riwayatScrollController = ScrollController();
  bool _isRiwayatFabExtended = true;

  // Status Validasi GPS Real-Time untuk Banner Beranda
  bool _isCheckingGps = true;
  bool _gpsReady = false;
  bool _isMockLocation = false;
  bool _gpsPermissionDenied = false;
  double _distanceToSchool = 0.0;
  double _gpsAccuracy = 0.0;

  @override
  void initState() {
    super.initState();
    _selectedHari = _getTodayDayNameForFilter();
    _riwayatScrollController.addListener(_handleRiwayatScroll);
    _securitySub = SecuritySettingsService.watchSettings().listen((settings) {
      if (mounted) {
        setState(() => _securitySettings = settings);
      }
    });
    _refreshGpsStatus();
  }

  @override
  void dispose() {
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
    final int weekday = DateTime.now().weekday;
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
    if (!DeviceBindingService.isMobilePlatform) {
      if (mounted) {
        setState(() {
          _isCheckingGps = false;
          _gpsReady = false;
        });
      }
      return;
    }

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

      if (!mounted) return;
      setState(() {
        _isCheckingGps = false;
        _gpsReady = true;
        _gpsPermissionDenied = false;
        _isMockLocation = position.isMocked;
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

  String _formatRuangLabel(String rawRuang) {
    final String cleaned = rawRuang.trim();
    if (cleaned.isEmpty || cleaned == '-') return '-';
    return cleaned.replaceFirst(RegExp(r'^ruang\s+', caseSensitive: false), '');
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
    final DateTime now = DateTime.now();
    final String todayKey = _formatDateKey(now);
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
      return _isSameCalendarDay(ts.toDate(), now);
    }
    if (ts is DateTime) {
      return _isSameCalendarDay(ts, now);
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
    final String endClean = endRaw
        .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
        .trim();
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

  String _resolveScheduleStatus({
    required String dayName,
    required bool hasLiveGuruSessionToday,
    required bool hasClosedGuruSessionToday,
    required bool hasStudentAttendedToday,
    required String waktuSelesai,
  }) {
    final DateTime now = DateTime.now();
    final String actualTodayName = _dayNameFromDate(now);
    final bool isToday =
        dayName.toLowerCase().trim() == actualTodayName.toLowerCase();

    // Tab hari bukan hari ini -> "Terjadwal"
    if (!isToday) {
      return 'Terjadwal';
    }

    // Hari ini & siswa sudah menyelesaikan presensi pada mapel/sesi ini
    if (hasStudentAttendedToday) {
      return 'Selesai';
    }

    // Hari ini DAN Guru sedang membuka sesi (BUKA SESI) untuk mapel & kelas ini
    if (hasLiveGuruSessionToday) {
      return 'Berlangsung';
    }

    // Hari ini DAN sesi telah ditutup oleh Guru
    if (hasClosedGuruSessionToday) {
      return 'Selesai';
    }

    // Hari ini & belum ada sesi aktif Guru: cek apakah jam selesai sudah lewat
    final int? endMin = _parseHourMinuteToMinutes(waktuSelesai);
    final int nowMin = (now.hour * 60) + now.minute;
    if (endMin != null && nowMin > endMin) {
      return 'Selesai';
    }

    return 'Terjadwal';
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
    ).then((_) {
      _refreshGpsStatus();
    });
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
          final String fetched = (uData['kelas'] ??
                  uData['className'] ??
                  uData['class'] ??
                  '')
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

  List<Map<String, dynamic>> _mergeScheduleItems({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> sessionDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> scheduleDocs,
    required String kelasSiswa,
    required List<Map<String, dynamic>> attendanceList,
  }) {
    final String normalizedStudentClass = _normalizeClassName(kelasSiswa);
    final List<Map<String, dynamic>> items = [];
    final Set<String> seenScheduleKeys = {};
    final Set<String> matchedTodaySessionMapels = {};

    final DateTime now = DateTime.now();
    final String todayKey = _formatDateKey(now);
    final Set<String> attendedTodaySessionIds = <String>{};
    final Set<String> attendedTodayMapels = <String>{};
    bool hasDailyLeaveToday = false;

    for (final rec in attendanceList) {
      final String st = (rec['status'] ?? '').toString().trim();
      final String recKey = (rec['tanggalKey'] ?? '').toString().trim();
      final DateTime? recDt =
          rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
      final bool isTodayRec = recKey == todayKey ||
          (recDt != null && _isSameCalendarDay(recDt, now));
      if (!isTodayRec) continue;

      if (rec['isDailyLeave'] == true && (st == 'Izin' || st == 'Sakit')) {
        hasDailyLeaveToday = true;
      }
      if (st == 'Hadir' || st == 'Izin' || st == 'Sakit') {
        final String sid = (rec['sessionId'] ?? '').toString().trim();
        if (sid.isNotEmpty) attendedTodaySessionIds.add(sid);
        final String m = (rec['mapel'] ?? '').toString().trim().toLowerCase();
        if (m.isNotEmpty) attendedTodayMapels.add(m);
      }
    }

    bool matchesStudentClass(String rawDocClass) {
      if (normalizedStudentClass.isEmpty || normalizedStudentClass == '-') {
        return false;
      }
      final String normDoc = _normalizeClassName(rawDocClass);
      if (normDoc.isEmpty || normDoc == '-') return false;
      return normDoc == normalizedStudentClass;
    }

    final String actualTodayName = _dayNameFromDate(DateTime.now());

    // 1. Kumpulkan sesi nyata dari Guru pada hari ini untuk kelas siswa ini
    final Map<String, Map<String, dynamic>> todaySessionsByMapel = {};
    for (final doc in sessionDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass = (data['kelas'] ?? '').toString().trim();
      if (!matchesStudentClass(docClass)) continue;
      if (!_isSessionDocFromToday(data)) continue;

      final String mapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              '')
          .toString()
          .trim();
      if (mapel.isEmpty) continue;

      final bool isActive = _isSessionDocLive(data);
      final bool isClosed = _isSessionDocClosed(data);

      final String mapelKey = mapel.toLowerCase();
      final Map<String, dynamic>? existing = todaySessionsByMapel[mapelKey];
      // Sesi aktif selalu diprioritaskan daripada sesi yang sudah ditutup
      if (existing != null && existing['isActive'] == true && !isActive) {
        continue;
      }

      final String guru = (data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              'Guru Pengampu')
          .toString()
          .trim();
      final String ruang = (data['ruang'] ??
              data['ruangan'] ??
              (docClass.isNotEmpty ? docClass : kelasSiswa))
          .toString()
          .trim();
      final String waktuMulai = (data['jamMulai'] ??
              data['waktu_mulai'] ??
              data['jam_mulai'] ??
              '')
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
      final int pertemuanKe =
          int.tryParse((data['pertemuanKe'] ?? data['pertemuan_ke'] ?? '').toString()) ??
              1;

      todaySessionsByMapel[mapelKey] = {
        'id': doc.id,
        'mapel': mapel,
        'guru': guru.isNotEmpty ? guru : 'Guru Pengampu',
        'ruang': ruang.isNotEmpty ? ruang : kelasSiswa,
        'waktuMulai': waktuMulai,
        'waktuSelesai': waktuSelesai,
        'pertemuanKe': pertemuanKe,
        'isActive': isActive,
        'isClosed': isClosed,
      };
    }

    // 2. Masukkan seluruh jadwal terstruktur dari koleksi `schedules` / `jadwal`
    for (final doc in scheduleDocs) {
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

      final String guru = (data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              data['guru_nama'] ??
              '')
          .toString()
          .trim();
      final String kodeGuru =
          (data['kode_guru'] ?? data['kodeGuru'] ?? '').toString().trim();
      final String kategoriJadwal =
          (data['kategori_jadwal'] ?? data['kategoriJadwal'] ?? '')
              .toString()
              .trim();
      final String ruang = (data['ruangan'] ??
              data['ruang'] ??
              (docClass.isNotEmpty ? docClass : kelasSiswa))
          .toString()
          .trim();
      final String waktuMulai = (data['jamMulai'] ??
              data['jam_mulai'] ??
              data['waktu_mulai'] ??
              '')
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

      final bool isToday = hari.toLowerCase() == actualTodayName.toLowerCase();
      final Map<String, dynamic>? liveOrClosedSession =
          isToday ? todaySessionsByMapel[mapel.toLowerCase()] : null;

      final bool hasLiveToday = liveOrClosedSession?['isActive'] == true;
      final bool hasClosedToday = liveOrClosedSession?['isClosed'] == true;
      final String matchedSessionId =
          (liveOrClosedSession?['id'] ?? '').toString().trim();
      final bool hasStudentAttendedToday = isToday &&
          (hasDailyLeaveToday ||
              (matchedSessionId.isNotEmpty &&
                  attendedTodaySessionIds.contains(matchedSessionId)) ||
              attendedTodayMapels.contains(mapel.toLowerCase()));
      if (liveOrClosedSession != null) {
        matchedTodaySessionMapels.add(mapel.toLowerCase());
      }

      final String status = _resolveScheduleStatus(
        dayName: hari,
        hasLiveGuruSessionToday: hasLiveToday,
        hasClosedGuruSessionToday: hasClosedToday,
        hasStudentAttendedToday: hasStudentAttendedToday,
        waktuSelesai: waktuSelesai,
      );

      final String dedupKey =
          '${hari.toLowerCase()}|${mapel.toLowerCase()}|${waktuMulai.toLowerCase()}|${ruang.toLowerCase()}';
      if (seenScheduleKeys.contains(dedupKey)) continue;
      seenScheduleKeys.add(dedupKey);

      items.add({
        'id': hasLiveToday
            ? (liveOrClosedSession?['id'] ?? doc.id).toString()
            : doc.id,
        'scheduleDocId': doc.id,
        'mapel': mapel,
        'guru': guru,
        'kodeGuru': kodeGuru,
        'kategoriJadwal': kategoriJadwal,
        'ruang': ruang.isNotEmpty ? ruang : '-',
        'hari': hari,
        'waktu': waktuLabel,
        'waktuMulai': waktuMulai,
        'waktuSelesai': waktuSelesai,
        'pertemuanKe': liveOrClosedSession?['pertemuanKe'] ?? 1,
        'status': status,
        'isLive': hasLiveToday,
      });
    }

    // 3. Tambahkan sesi Guru hari ini yang belum terdaftar pada `schedules` (Senin–Jumat)
    if (_daftarHari.any(
      (h) => h.toLowerCase() == actualTodayName.toLowerCase(),
    )) {
      for (final entry in todaySessionsByMapel.entries) {
        if (matchedTodaySessionMapels.contains(entry.key)) continue;
        final Map<String, dynamic> sesi = entry.value;
        final String mapel = (sesi['mapel'] ?? '').toString();
        final String waktuMulai = (sesi['waktuMulai'] ?? '').toString();
        final String waktuSelesai = (sesi['waktuSelesai'] ?? '').toString();
        final String sid = (sesi['id'] ?? '').toString().trim();
        final bool hasStudentAttendedToday = hasDailyLeaveToday ||
            (sid.isNotEmpty && attendedTodaySessionIds.contains(sid)) ||
            attendedTodayMapels.contains(mapel.toLowerCase());
        final String status = _resolveScheduleStatus(
          dayName: actualTodayName,
          hasLiveGuruSessionToday: sesi['isActive'] == true,
          hasClosedGuruSessionToday: sesi['isClosed'] == true,
          hasStudentAttendedToday: hasStudentAttendedToday,
          waktuSelesai: waktuSelesai,
        );
        items.add({
          'id': sid,
          'mapel': mapel,
          'guru': (sesi['guru'] ?? 'Guru Pengampu').toString(),
          'ruang': (sesi['ruang'] ?? kelasSiswa).toString(),
          'hari': actualTodayName,
          'waktu': _formatScheduleTimeRange(
            rawWaktu: '',
            startRaw: waktuMulai,
            endRaw: waktuSelesai,
          ),
          'waktuMulai': waktuMulai,
          'waktuSelesai': waktuSelesai,
          'status': status,
          'isLive': sesi['isActive'] == true,
        });
      }
    }

    // Urutkan seluruh jadwal dari pagi ke siang berdasarkan jam mulai
    items.sort((a, b) {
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
      return (a['mapel'] ?? '')
          .toString()
          .toLowerCase()
          .compareTo((b['mapel'] ?? '').toString().toLowerCase());
    });

    return items;
  }

  String _formatClockHHmmWita(DateTime? dt) {
    if (dt == null || dt.millisecondsSinceEpoch <= 0) return '';
    final String h = dt.hour.toString().padLeft(2, '0');
    final String m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m WITA';
  }

  /// Mengumpulkan SELURUH sesi presensi aktif hari ini untuk kelas siswa
  /// (termasuk sesi pengganti di luar jadwal reguler dan sesi ganda),
  /// lengkap dengan status kehadiran aktual siswa pada masing-masing `sessionId`.
  List<Map<String, dynamic>> _collectActiveStudentSessions({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> sessionDocs,
    required String kelasSiswa,
    required List<Map<String, dynamic>> attendanceList,
  }) {
    final String normalizedStudentClass = _normalizeClassName(kelasSiswa);
    if (normalizedStudentClass.isEmpty || normalizedStudentClass == '-') {
      return const <Map<String, dynamic>>[];
    }

    final DateTime now = DateTime.now();
    final String todayKey = _formatDateKey(now);
    final List<Map<String, dynamic>> active = <Map<String, dynamic>>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in sessionDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass =
          _normalizeClassName((data['kelas'] ?? '').toString());
      if (docClass != normalizedStudentClass) continue;
      if (!_isSessionDocFromToday(data)) continue;
      if (!_isSessionDocLive(data)) continue;

      final String sessionId = doc.id;
      final String scheduleId =
          (data['scheduleId'] ?? data['schedule_id'] ?? '').toString().trim();
      final String mapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              'Mata Pelajaran')
          .toString()
          .trim();
      final String guru = (data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              data['guru_nama'] ??
              '')
          .toString()
          .trim();
      final String kodeGuru =
          (data['kode_guru'] ?? data['kodeGuru'] ?? '').toString().trim();
      final String rawRuang =
          (data['ruang'] ?? data['ruangan'] ?? kelasSiswa).toString().trim();
      final String cleanRoom = ScheduleFormatHelper.formatCleanRoomName(
        rawRuang,
        fallbackKelas: kelasSiswa,
      );
      final String waktuMulai = (data['jamMulai'] ??
              data['waktu_mulai'] ??
              data['jam_mulai'] ??
              '')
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
      final DateTime openedAt = _extractSortTime(
        data['openedAt'] ?? data['waktu_buka'] ?? data['created_at'],
      );

      // Cocokkan status aktual siswa pada sesi spesifik ini
      String studentStatus = '';
      String attendedTimeWita = '';
      final String mapelLower = mapel.toLowerCase();

      // 1. Prioritas utama: catatan dengan `sessionId` persis sama
      for (final Map<String, dynamic> rec in attendanceList) {
        final String recSessionId = (rec['sessionId'] ?? '').toString().trim();
        if (recSessionId == sessionId) {
          studentStatus = (rec['status'] ?? 'Hadir').toString().trim();
          final DateTime? recDt =
              rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
          if (studentStatus == 'Hadir') {
            attendedTimeWita = _formatClockHHmmWita(recDt);
          }
          break;
        }
      }

      // 2. Fallback: izin/sakit harian hari ini atau izin/sakit mapel hari ini
      if (studentStatus.isEmpty) {
        for (final Map<String, dynamic> rec in attendanceList) {
          final String recKey = (rec['tanggalKey'] ?? '').toString().trim();
          final DateTime? recDt =
              rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
          final bool isTodayRec =
              recKey == todayKey || (recDt != null && _isSameCalendarDay(recDt, now));
          if (!isTodayRec) continue;

          final String st = (rec['status'] ?? '').toString().trim();
          final bool isDaily = rec['isDailyLeave'] == true;
          final String recMapelLower =
              (rec['mapel'] ?? '').toString().trim().toLowerCase();
          final String recSessionId = (rec['sessionId'] ?? '').toString().trim();

          if (isDaily && (st == 'Izin' || st == 'Sakit')) {
            studentStatus = st;
            break;
          }
          if (recSessionId.isEmpty &&
              recMapelLower == mapelLower &&
              (st == 'Hadir' || st == 'Izin' || st == 'Sakit')) {
            studentStatus = st;
            if (st == 'Hadir') {
              attendedTimeWita = _formatClockHHmmWita(recDt);
            }
            break;
          }
        }
      }

      active.add(<String, dynamic>{
        'sessionId': sessionId,
        'scheduleId': scheduleId,
        'mapel': mapel,
        'guru': guru,
        'kodeGuru': kodeGuru,
        'ruang': cleanRoom,
        'waktu': waktuLabel,
        'waktuMulai': waktuMulai,
        'waktuSelesai': waktuSelesai,
        'pertemuanKe': pertemuanKe,
        'openedAt': openedAt,
        'studentStatus': studentStatus,
        'attendedTimeWita': attendedTimeWita,
      });
    }

    // Sesi yang belum dipresensi diletakkan paling atas, lalu urut waktu mulai / dibuka
    active.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
      final bool aPending = (a['studentStatus'] ?? '').toString().isEmpty;
      final bool bPending = (b['studentStatus'] ?? '').toString().isEmpty;
      if (aPending != bPending) return aPending ? -1 : 1;
      final DateTime dtA = a['openedAt'] is DateTime
          ? a['openedAt'] as DateTime
          : DateTime.fromMillisecondsSinceEpoch(0);
      final DateTime dtB = b['openedAt'] is DateTime
          ? b['openedAt'] as DateTime
          : DateTime.fromMillisecondsSinceEpoch(0);
      return dtB.compareTo(dtA);
    });

    return active;
  }

  Map<String, dynamic>? _pickNearestSchedule(
    List<Map<String, dynamic>> allSchedules,
  ) {
    if (allSchedules.isEmpty) return null;
    for (final item in allSchedules) {
      if (item['status'] == 'Berlangsung') return item;
    }
    final String today = _getTodayDayNameForFilter().toLowerCase();
    for (final item in allSchedules) {
      if ((item['hari'] ?? '').toString().toLowerCase() == today &&
          item['status'] == 'Akan Datang') {
        return item;
      }
    }
    for (final item in allSchedules) {
      if ((item['hari'] ?? '').toString().toLowerCase() == today) {
        return item;
      }
    }
    return allSchedules.first;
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
                  .limit(50)
                  .snapshots()
              : null,
          builder: (context, attendanceSnapshot) {
            final List<Map<String, dynamic>> attendanceList = [];
            final Set<String> seenDailyLeaveKeys = <String>{};
            if (attendanceSnapshot.hasData &&
                attendanceSnapshot.data!.docs.isNotEmpty) {
              for (final doc in attendanceSnapshot.data!.docs) {
                final Map<String, dynamic> raw = doc.data();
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
                  'tanggalKey': tanggalKey,
                  'mapel': rawMapel.isNotEmpty ? rawMapel : 'Mata Pelajaran',
                  'status': normalizedStatus,
                  'waktuText': isDailyLeave && tanggalLabel.isNotEmpty
                      ? '$tanggalLabel • Satu Hari Penuh'
                      : (isLeaveRequest && tanggalLabel.isNotEmpty
                          ? '$tanggalLabel • Pengajuan $normalizedStatus'
                          : _formatDateTimeHistory(rawTime)),
                  'sortTime': _extractSortTime(rawTime),
                  'catatan': catatan,
                  'isDailyLeave': isDailyLeave,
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
            int alpaCount = 0;
            for (final rec in attendanceList) {
              final String st = (rec['status'] ?? '').toString().toLowerCase();
              if (st == 'hadir') {
                hadirCount++;
              } else if (st == 'alpha' || st == 'alpa') {
                alpaCount++;
              }
            }
            final double persentaseKehadiran =
                _safePercentage(hadirCount, totalPertemuan);
            final int sisaJatahAlpa =
                (maxAlphaPerSemester - alpaCount).clamp(0, maxAlphaPerSemester);

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('sessions')
                  .snapshots(),
              builder: (context, sessionsSnapshot) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('schedules')
                      .snapshots(),
                  builder: (context, schedulesSnapshot) {
                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('jadwal')
                          .snapshots(),
                      builder: (context, jadwalSnapshot) {
                        final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                            combinedScheduleDocs = [
                          ...(schedulesSnapshot.data?.docs ?? const []),
                          ...(jadwalSnapshot.data?.docs ?? const []),
                        ];
                        final List<Map<String, dynamic>> allSchedules =
                            _mergeScheduleItems(
                          sessionDocs: sessionsSnapshot.data?.docs ?? const [],
                          scheduleDocs: combinedScheduleDocs,
                          kelasSiswa: kelasSiswa,
                          attendanceList: attendanceList,
                        );
                        final List<Map<String, dynamic>> activeSessions =
                            _collectActiveStudentSessions(
                          sessionDocs: sessionsSnapshot.data?.docs ?? const [],
                          kelasSiswa: kelasSiswa,
                          attendanceList: attendanceList,
                        );
                        final Map<String, dynamic>? nearestSchedule =
                            _pickNearestSchedule(allSchedules);

                        final List<String> classSubjects =
                            _collectStudentClassSubjects(
                          allSchedules: allSchedules,
                        );
                        final Set<int> scheduledWeekdays =
                            _collectScheduledWeekdays(allSchedules);

                        return Scaffold(
                          backgroundColor: bgSoft,
                          appBar: _buildStudentAppBar(
                            namaLengkap: namaLengkap,
                            namaDepan: namaDepan,
                            kelasDisplay: kelasDisplay,
                            uid: currentUid,
                            nisnSiswa: nisnSiswa,
                            kelasSiswa: kelasSiswa,
                            persentaseKehadiran: persentaseKehadiran,
                            totalCompletedSessions: totalPertemuan,
                          ),
                          floatingActionButton: _currentIndex == 2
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
                          body: ColoredBox(
                            color: bgSoft,
                            child: ResponsiveContainer(
                              child: _currentIndex == 1
                                  ? _buildJadwalTab(
                                      allSchedules: allSchedules,
                                      activeSessions: activeSessions,
                                      kelasSiswa: kelasSiswa,
                                    )
                                  : _currentIndex == 2
                                      ? _buildRiwayatTab(
                                          attendanceList: attendanceList,
                                          availableSubjects: classSubjects,
                                          kelasDisplay: kelasDisplay,
                                        )
                                      : _currentIndex == 3
                                          ? const ProfileScreen(
                                              isTeacher: false,
                                            )
                                          : _buildBerandaTab(
                                              kelasSiswa: kelasSiswa,
                                              totalPertemuan: totalPertemuan,
                                              persentaseKehadiran:
                                                  persentaseKehadiran,
                                              sisaJatahAlpa: sisaJatahAlpa,
                                              nearestSchedule: nearestSchedule,
                                              activeSessions: activeSessions,
                                            ),
                            ),
                          ),
                          bottomNavigationBar: BottomNavigationBar(
                            currentIndex: _currentIndex,
                            type: BottomNavigationBarType.fixed,
                            backgroundColor: Colors.white,
                            selectedItemColor: navyDark,
                            unselectedItemColor: const Color(0xFF64748B),
                            selectedLabelStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                            unselectedLabelStyle: const TextStyle(
                              fontSize: 11,
                            ),
                            onTap: _openTab,
                            items: const [
                              BottomNavigationBarItem(
                                icon: Icon(Icons.home_outlined),
                                activeIcon: Icon(Icons.home_rounded),
                                label: 'Beranda',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.calendar_today_outlined),
                                activeIcon: Icon(Icons.calendar_today_rounded),
                                label: 'Jadwal',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.history_outlined),
                                activeIcon: Icon(Icons.history_rounded),
                                label: 'Riwayat',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.person_outline_rounded),
                                activeIcon: Icon(Icons.person_rounded),
                                label: 'Profil',
                              ),
                            ],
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
      },
    );
  }

  PreferredSizeWidget _buildStudentAppBar({
    required String namaLengkap,
    required String namaDepan,
    required String kelasDisplay,
    required String uid,
    required String nisnSiswa,
    required String kelasSiswa,
    required double persentaseKehadiran,
    required int totalCompletedSessions,
  }) {
    if (_currentIndex == 1) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Jadwal Pelajaran',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(
              '$kelasDisplay • SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      );
    }

    if (_currentIndex == 2) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Riwayat Kehadiran',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.headingStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            Text(
              '$kelasDisplay • SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyStyle(
                fontSize: 11.5,
                color: Colors.white70,
                height: 1.3,
              ),
            ),
          ],
        ),
      );
    }

    if (_currentIndex == 3) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Profil',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(
              'SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Menu',
            icon: const Icon(
              Icons.menu,
              color: Colors.white,
              size: 24,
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

    // Tab 0 — Header Beranda Siswa + Lonceng Notifikasi Real-Time
    final String berandaSubtitle = kelasDisplay != '-' && kelasDisplay.isNotEmpty
        ? (namaDepan.trim().isNotEmpty
            ? '$namaDepan • $kelasDisplay'
            : '$kelasDisplay • SMA Negeri 2 Tondano')
        : 'SMA Negeri 2 Tondano';

    return AppBar(
      backgroundColor: navyDark,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Beranda',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.headingStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          Text(
            berandaSubtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyStyle(
              fontSize: 11.5,
              color: Colors.white70,
              height: 1.25,
            ),
          ),
        ],
      ),
      actions: [
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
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

            return IconButton(
              tooltip: 'Notifikasi',
              onPressed: () async {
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
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(
                    Icons.notifications_outlined,
                    color: Colors.white,
                    size: 24,
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      right: -4,
                      top: -4,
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
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  // ==================== TAB 0: BERANDA SISWA ====================
  Widget _buildBerandaTab({
    required String kelasSiswa,
    required int totalPertemuan,
    required double persentaseKehadiran,
    required int sisaJatahAlpa,
    required Map<String, dynamic>? nearestSchedule,
    required List<Map<String, dynamic>> activeSessions,
  }) {
    final bool isBelowMinimum =
        totalPertemuan > 0 && persentaseKehadiran < 75.0;
    final Color progressColor = isBelowMinimum
        ? redDanger
        : (totalPertemuan > 0 && persentaseKehadiran < 80.0)
            ? orangeWarning
            : greenSuccess;

    final bool hasUnattendedActiveSession = activeSessions.any(
      (Map<String, dynamic> s) => (s['studentStatus'] ?? '').toString().isEmpty,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. KARTU RINGKASAN KEHADIRAN (EARLY WARNING SYSTEM — 4 Sudut Utuh)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: navyDark.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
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
                        style: AppTypography.headingStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    SizedBox(
                      width: 94,
                      height: 94,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: _safeProgress(persentaseKehadiran),
                            strokeWidth: 9,
                            backgroundColor: const Color(0xFFE2E8F0),
                            valueColor:
                                AlwaysStoppedAnimation<Color>(progressColor),
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '${persentaseKehadiran.round()}%',
                                    style: AppTypography.tabularNumStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: navyDark,
                                      useDisplayFont: true,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Kehadiran',
                                  style: AppTypography.bodyStyle(
                                    fontSize: 10,
                                    color: AppTypography.inkMuted,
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
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isBelowMinimum
                                      ? Icons.error_rounded
                                      : Icons.check_circle_rounded,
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
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.bodyStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: isBelowMinimum
                                          ? redDanger
                                          : const Color(0xFF14532D),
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
                              borderRadius: BorderRadius.circular(12),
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
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.tabularNumStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF78350F),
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

          // 2. SESI PRESENSI AKTIF (Hanya tampil saat Guru membuka sesi untuk kelas siswa)
          if (activeSessions.isNotEmpty) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'SESI PRESENSI AKTIF',
                    style: AppTypography.headingStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTypography.inkMuted,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                if (activeSessions.length > 1)
                  Text(
                    '${activeSessions.length} sesi',
                    style: AppTypography.tabularNumStyle(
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
            for (int i = 0; i < activeSessions.length; i++) ...[
              _buildActiveSessionCard(
                session: activeSessions[i],
                kelasSiswa: kelasSiswa,
              ),
              if (i < activeSessions.length - 1) const SizedBox(height: 10),
            ],
          ],

          // 3. JADWAL TERDEKAT (Clean List Rapi)
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'JADWAL TERDEKAT',
                style: AppTypography.headingStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTypography.inkMuted,
                  letterSpacing: 0.6,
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
                          style: AppTypography.headingStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: brightBlue,
                            letterSpacing: -0.1,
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
          const SizedBox(height: 8),
          if (nearestSchedule != null)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _openTab(1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            _subjectIcon(
                              (nearestSchedule['mapel'] ?? '').toString(),
                            ),
                            color: _subjectIconColor(
                              (nearestSchedule['mapel'] ?? '').toString(),
                            ),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (nearestSchedule['mapel'] ?? 'Mata Pelajaran')
                                    .toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.headingStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: navyDark,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${nearestSchedule['hari'] ?? ''} • ${nearestSchedule['waktu'] ?? '-'} • Ruang ${_formatRuangLabel((nearestSchedule['ruang'] ?? kelasSiswa).toString())}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.tabularNumStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppTypography.inkHint,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Text(
                'Belum ada jadwal pelajaran yang tercatat untuk kelas ini.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyStyle(
                  fontSize: 12.5,
                  color: AppTypography.inkMuted,
                ),
              ),
            ),
        ],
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
    String label = attendedTimeWita.isNotEmpty
        ? 'Hadir • $attendedTimeWita'
        : 'Hadir';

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

  /// Kartu Sesi Presensi Aktif (dipakai di Beranda Siswa & untuk sesi pengganti di Tab Jadwal).
  Widget _buildActiveSessionCard({
    required Map<String, dynamic> session,
    required String kelasSiswa,
  }) {
    final String sessionId = (session['sessionId'] ?? '').toString().trim();
    final String scheduleId = (session['scheduleId'] ?? '').toString().trim();
    final String mapel = (session['mapel'] ?? 'Mata Pelajaran').toString();
    final String guruRaw = (session['guru'] ?? '').toString().trim();
    final String kodeGuru = (session['kodeGuru'] ?? '').toString().trim();
    final String teacherLabel =
        ScheduleFormatHelper.formatTeacherInfo(guruRaw, kodeGuru).label;
    final String room = (session['ruang'] ?? kelasSiswa).toString().trim();
    final String waktu = (session['waktu'] ?? '-').toString().trim();
    final int pertemuanKe = (session['pertemuanKe'] as int?) ?? 1;
    final String studentStatus =
        (session['studentStatus'] ?? '').toString().trim();
    final String attendedTimeWita =
        (session['attendedTimeWita'] ?? '').toString().trim();
    final bool isPending = studentStatus.isEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPending
              ? tealAccent.withValues(alpha: 0.55)
              : const Color(0xFFE2E8F0),
          width: isPending ? 1.3 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: (isPending ? brightBlue : navyDark).withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Baris Atas: Badge hidup `Sesi Dibuka` + Pertemuan
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDFA),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFF99F6E4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: const BoxDecoration(
                        color: Color(0xFF14B8A6),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Sesi Dibuka',
                      style: AppTypography.headingStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F766E),
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pertemuan $pertemuanKe',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: AppTypography.tabularNumStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),

          // Nama Mata Pelajaran
          Text(
            mapel,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.headingStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: navyDark,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 4),

          // Meta: Jam WITA • Ruang • Guru
          Text(
            '$waktu • Ruang ${_formatRuangLabel(room)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.tabularNumStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTypography.inkSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            teacherLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: AppTypography.inkMuted,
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
                  subject: mapel,
                  className: kelasSiswa != '-' ? kelasSiswa : null,
                  sessionId: sessionId,
                  scheduleId: scheduleId.isNotEmpty ? scheduleId : null,
                  room: room,
                  teacherName: guruRaw,
                  sessionTime: waktu,
                ),
                icon: const Icon(Icons.camera_alt_outlined, size: 18),
                label: Text(
                  'Presensi',
                  style: AppTypography.headingStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            )
          else
            _buildAttendedStatusBadge(
              status: studentStatus,
              attendedTimeWita: attendedTimeWita,
            ),
        ],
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
    required Map<String, dynamic> item,
    required String kelasSiswa,
    Map<String, dynamic>? matchedActiveSession,
  }) {
    final String mapel = (item['mapel'] ?? 'Mata Pelajaran').toString();
    final String guruRaw = (item['guru'] ?? '').toString();
    final String kodeGuru = (item['kodeGuru'] ?? '').toString();
    final ScheduleTeacherDisplay teacherInfo =
        ScheduleFormatHelper.formatTeacherInfo(guruRaw, kodeGuru);
    final String rawRuang = (item['ruang'] ?? kelasSiswa).toString().trim();
    final String kategoriJadwal =
        (item['kategoriJadwal'] ?? '').toString().trim();
    final bool isMapil = ScheduleFormatHelper.isMapelPilihan(
      kategoriJadwal: kategoriJadwal,
      ruangan: rawRuang,
    );
    final String categoryRoomBadgeLabel =
        ScheduleFormatHelper.formatCategoryRoomBadge(
      kategoriJadwal: kategoriJadwal,
      ruangan: rawRuang,
      fallbackKelas: kelasSiswa,
    );
    final ({Color bg, Color border, Color text}) roomPalette =
        _studentCategoryRoomBadgePalette(
      kategoriJadwal: kategoriJadwal,
      rawRuang: rawRuang,
    );
    final String waktu = (item['waktu'] ?? '-').toString();
    final String rawStatus = (item['status'] ?? 'Terjadwal').toString();

    final bool hasActiveSession = matchedActiveSession != null;
    final String activeSessionId =
        (matchedActiveSession?['sessionId'] ?? '').toString().trim();
    final String activeScheduleId = (matchedActiveSession?['scheduleId'] ??
            item['scheduleDocId'] ??
            '')
        .toString()
        .trim();
    final String activeRoom =
        (matchedActiveSession?['ruang'] ?? rawRuang).toString().trim();
    final String activeTeacher =
        (matchedActiveSession?['guru'] ?? guruRaw).toString().trim();
    final String activeWaktu =
        (matchedActiveSession?['waktu'] ?? waktu).toString().trim();
    final String studentStatus =
        (matchedActiveSession?['studentStatus'] ?? '').toString().trim();
    final String attendedTimeWita =
        (matchedActiveSession?['attendedTimeWita'] ?? '').toString().trim();
    final bool isActivePending = hasActiveSession && studentStatus.isEmpty;

    final String status =
        (!hasActiveSession && rawStatus == 'Berlangsung')
            ? 'Terjadwal'
            : rawStatus;

    Color badgeBg = const Color(0xFFF1F5F9);
    Color badgeText = const Color(0xFF475569);
    if (status == 'Selesai') {
      badgeBg = const Color(0xFFDCFCE7);
      badgeText = const Color(0xFF15803D);
    }

    final Color borderColor = hasActiveSession
        ? (isActivePending
            ? tealAccent.withValues(alpha: 0.55)
            : brightBlue.withValues(alpha: 0.30))
        : const Color(0xFFE2E8F0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: borderColor,
            width: hasActiveSession ? 1.3 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: (hasActiveSession ? brightBlue : navyDark)
                  .withValues(alpha: hasActiveSession ? 0.05 : 0.03),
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
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: hasActiveSession
                        ? const Color(0xFFF0FDFA)
                        : const Color(0xFFEAF2FF),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    _subjectIcon(mapel),
                    color: hasActiveSession
                        ? tealAccent
                        : _subjectIconColor(mapel),
                    size: 24,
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
                              waktu,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.tabularNumStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (hasActiveSession)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDFA),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFF99F6E4),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF14B8A6),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Sesi Aktif',
                                    style: AppTypography.headingStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0F766E),
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                status,
                                style: AppTypography.bodyStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: badgeText,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        mapel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.headingStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: navyDark,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        teacherInfo.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyStyle(
                          fontSize: 12,
                          fontWeight: teacherInfo.isLinked
                              ? FontWeight.w500
                              : FontWeight.w600,
                          color: teacherInfo.isLinked
                              ? AppTypography.inkSecondary
                              : AppTypography.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 7),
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
                                style: AppTypography.bodyStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: roomPalette.text,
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
            if (hasActiveSession) ...[
              const SizedBox(height: 11),
              const Divider(
                height: 1,
                thickness: 0.8,
                color: Color(0xFFF1F5F9),
              ),
              const SizedBox(height: 10),
              if (isActivePending)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Presensi dibuka Guru',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyStyle(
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
                          subject: mapel,
                          className: kelasSiswa != '-' ? kelasSiswa : null,
                          sessionId: activeSessionId,
                          scheduleId: activeScheduleId.isNotEmpty
                              ? activeScheduleId
                              : null,
                          room: activeRoom.isNotEmpty ? activeRoom : rawRuang,
                          teacherName: activeTeacher.isNotEmpty
                              ? activeTeacher
                              : guruRaw,
                          sessionTime:
                              activeWaktu.isNotEmpty ? activeWaktu : waktu,
                        ),
                        icon: const Icon(Icons.camera_alt_outlined, size: 16),
                        label: Text(
                          'Presensi',
                          style: AppTypography.headingStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else
                _buildAttendedStatusBadge(
                  status: studentStatus,
                  attendedTimeWita: attendedTimeWita,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildJadwalTab({
    required List<Map<String, dynamic>> allSchedules,
    required List<Map<String, dynamic>> activeSessions,
    required String kelasSiswa,
  }) {
    final Set<String> activeDaysSet = <String>{};
    for (final Map<String, dynamic> s in allSchedules) {
      final String d = (s['hari'] ?? '').toString().trim().toLowerCase();
      if (d.isNotEmpty) activeDaysSet.add(d);
    }

    final bool hasFridaySchedule = activeDaysSet.contains('jumat');
    final List<String> visibleDays = hasFridaySchedule
        ? const <String>['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat']
        : const <String>['Senin', 'Selasa', 'Rabu', 'Kamis'];

    final DateTime now = DateTime.now();
    final String actualTodayName = _dayNameFromDate(now);
    final bool todayHasSchedule =
        activeDaysSet.contains(actualTodayName.toLowerCase());
    final bool isNonKbmDayToday = (now.weekday >= 5) && !todayHasSchedule;

    final String effectiveHari = (!_userManuallyPickedHari && isNonKbmDayToday)
        ? 'Senin'
        : (visibleDays.contains(_selectedHari)
            ? _selectedHari
            : visibleDays.first);

    int compareScheduleItems(Map<String, dynamic> a, Map<String, dynamic> b) {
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
      final String ruangA = (a['ruang'] ?? '').toString().trim();
      final String ruangB = (b['ruang'] ?? '').toString().trim();
      final int roomOrderCmp = ScheduleFormatHelper.roomSortOrder(ruangA)
          .compareTo(ScheduleFormatHelper.roomSortOrder(ruangB));
      if (roomOrderCmp != 0) return roomOrderCmp;
      return (a['mapel'] ?? '')
          .toString()
          .toLowerCase()
          .compareTo((b['mapel'] ?? '').toString().toLowerCase());
    }

    final List<Map<String, dynamic>> daySchedules = allSchedules.where((s) {
      final String day = (s['hari'] ?? '').toString().toLowerCase().trim();
      return day == effectiveHari.toLowerCase().trim();
    }).toList()
      ..sort(compareScheduleItems);

    // Cocokkan sesi presensi aktif hari ini dengan jadwal hari yang sedang dilihat
    final bool isViewingToday =
        effectiveHari.toLowerCase() == actualTodayName.toLowerCase();
    final Map<int, Map<String, dynamic>> matchedSessionByScheduleIndex =
        <int, Map<String, dynamic>>{};
    final Set<String> matchedSessionIds = <String>{};

    if (isViewingToday && activeSessions.isNotEmpty) {
      // Pass 1: Cocokkan persis berdasarkan sessionId atau scheduleDocId
      for (int i = 0; i < daySchedules.length; i++) {
        final Map<String, dynamic> item = daySchedules[i];
        final String itemId = (item['id'] ?? '').toString().trim();
        final String itemScheduleDocId =
            (item['scheduleDocId'] ?? '').toString().trim();
        for (final Map<String, dynamic> s in activeSessions) {
          final String sid = (s['sessionId'] ?? '').toString().trim();
          if (sid.isEmpty || matchedSessionIds.contains(sid)) continue;
          final String sScheduleId = (s['scheduleId'] ?? '').toString().trim();
          if (itemId == sid ||
              (itemScheduleDocId.isNotEmpty &&
                  sScheduleId.isNotEmpty &&
                  sScheduleId == itemScheduleDocId)) {
            matchedSessionByScheduleIndex[i] = s;
            matchedSessionIds.add(sid);
            break;
          }
        }
      }

      // Pass 2: Cocokkan berdasarkan mata pelajaran + jam mulai, lalu fallback mapel
      for (int i = 0; i < daySchedules.length; i++) {
        if (matchedSessionByScheduleIndex.containsKey(i)) continue;
        final Map<String, dynamic> item = daySchedules[i];
        final String itemMapel =
            (item['mapel'] ?? '').toString().trim().toLowerCase();
        final String itemStart =
            (item['waktuMulai'] ?? '').toString().trim().toLowerCase();
        if (itemMapel.isEmpty) continue;

        Map<String, dynamic>? bestMatch;
        for (final Map<String, dynamic> s in activeSessions) {
          final String sid = (s['sessionId'] ?? '').toString().trim();
          if (sid.isEmpty || matchedSessionIds.contains(sid)) continue;
          final String sMapel =
              (s['mapel'] ?? '').toString().trim().toLowerCase();
          if (sMapel != itemMapel) continue;
          final String sStart =
              (s['waktuMulai'] ?? '').toString().trim().toLowerCase();
          if (itemStart.isNotEmpty &&
              sStart.isNotEmpty &&
              sStart == itemStart) {
            bestMatch = s;
            break;
          }
          bestMatch ??= s;
        }
        if (bestMatch != null) {
          final String sid = (bestMatch['sessionId'] ?? '').toString().trim();
          matchedSessionByScheduleIndex[i] = bestMatch;
          matchedSessionIds.add(sid);
        }
      }
    }

    // Sesi aktif yang belum muncul di kartu jadwal hari terpilih (mis. sesi pengganti
    // atau saat siswa sedang melihat hari lain) ditampilkan di bagian atas Tab Jadwal.
    final List<Map<String, dynamic>> unmatchedActiveSessions = activeSessions
        .where(
          (Map<String, dynamic> s) => !matchedSessionIds
              .contains((s['sessionId'] ?? '').toString().trim()),
        )
        .toList();

    final String sessionCountBadge = '${daySchedules.length} Sesi';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 0A. SESI PRESENSI AKTIF YANG TIDAK MASUK JADWAL HARI TERPILIH
          if (unmatchedActiveSessions.isNotEmpty) ...[
            Row(
              children: [
                Text(
                  'SESI PRESENSI AKTIF',
                  style: AppTypography.headingStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppTypography.inkMuted,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                Text(
                  '${unmatchedActiveSessions.length} Sesi',
                  style: AppTypography.tabularNumStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0F766E),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < unmatchedActiveSessions.length; i++) ...[
              _buildActiveSessionCard(
                session: unmatchedActiveSessions[i],
                kelasSiswa: kelasSiswa,
              ),
              if (i < unmatchedActiveSessions.length - 1)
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
                      style: AppTypography.bodyStyle(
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
              final bool hasLiveTodayOnPill = activeSessions.isNotEmpty &&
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
                            color: isSelected
                                ? navyDark
                                : const Color(0xFFE2E8F0),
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
                                style: AppTypography.headingStyle(
                                  color: isSelected ? Colors.white : navyDark,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0,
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
                  style: AppTypography.headingStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: navyDark,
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
                  style: AppTypography.tabularNumStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: brightBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. DAFTAR KARTU MATA PELAJARAN REAL-TIME (KRONOLOGIS PER ROMBEL)
          if (daySchedules.isEmpty)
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
                    style: AppTypography.bodyStyle(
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
              itemCount: daySchedules.length,
              itemBuilder: (context, index) => _buildStudentScheduleCard(
                item: daySchedules[index],
                kelasSiswa: kelasSiswa,
                matchedActiveSession: matchedSessionByScheduleIndex[index],
              ),
            ),
        ],
      ),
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
    final Color idleBorderColor = isDarkFill
        ? navyDark
        : textColor.withValues(alpha: 0.24);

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
    required List<Map<String, dynamic>> attendanceList,
    required List<String> availableSubjects,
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
                  Icon(
                    Icons.history_toggle_off_rounded,
                    size: 40,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Belum ada riwayat kehadiran tercatat.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: navyDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Catatan presensi dan pengajuan izin atau sakit Anda akan tampil di sini.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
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
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.filter_list_off_rounded,
                    size: 38,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    activeMapelFilter == _allMapelFilter
                        ? 'Tidak ada riwayat berstatus "$_selectedRiwayatFilter".'
                        : (_selectedRiwayatFilter == 'Semua'
                            ? 'Belum ada riwayat untuk $activeMapelFilter.'
                            : 'Tidak ada riwayat "$_selectedRiwayatFilter" untuk $activeMapelFilter.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: navyDark,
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
                final String waktuText =
                    (item['waktuText'] ?? '-').toString();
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
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _orangeWarning = Color(0xFFF59E0B);
  static const Color _redDanger = Color(0xFFDC2626);
  static const String _allSubjectsOption = 'Seharian (Semua Mapel)';
  static const int _maxAttachmentBytes = 5 * 1024 * 1024;

  final TextEditingController _alasanController = TextEditingController();
  String _selectedJenis = 'Izin';
  String _selectedMapel = _allSubjectsOption;
  DateTime _selectedDate = DateTime.now();
  bool _isSubmitting = false;
  String? _alasanErrorText;
  String? _attachmentName;
  int? _attachmentSizeBytes;
  Uint8List? _attachmentPreviewBytes;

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
      final String tanggalLabel = widget.formatFullIndonesianDate(_selectedDate);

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
        'catatan_guru': alasanVal,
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
        'status_pengajuan': 'Tercatat',
        'ada_lampiran': _attachmentName != null && _attachmentName!.isNotEmpty,
        if (_attachmentName != null && _attachmentName!.isNotEmpty)
          'lampiran_nama': _attachmentName,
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
      final String todayKey = widget.formatDateKey(DateTime.now());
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

            await FirebaseFirestore.instance
                .collection('sessions')
                .doc(sDoc.id)
                .collection('presensi')
                .doc(widget.uid)
                .set(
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

    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: AppBar(
        backgroundColor: _navyDark,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pengajuan Izin / Sakit',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: ResponsiveContainer(
        maxWidth: 720,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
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
                                  widget.formatFullIndonesianDate(_selectedDate),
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: ResponsiveContainer(
            maxWidth: 720,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _navyDark,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isSubmitting ? null : _handleSubmit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _isSubmitting ? 'Mengirim...' : 'Kirim Pengajuan',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
