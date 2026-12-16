import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:csv/csv.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/platform_io_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../core/utils/user_field_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/data_migration_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/emergency_qr_service.dart';
import '../../services/notification_service.dart';
import '../../services/report_export_service.dart';
import '../../services/substitute_teacher_service.dart';
import '../../widgets/common/academic_calendar_banner.dart';
import '../../widgets/common/class_level_filter.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/responsive_container.dart';
import '../../widgets/common/student_attendance_history_widgets.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_command_palette.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_motion.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import '../../widgets/common/velora_responsive_shell.dart';
import '../shared/attendance_analytics_screen.dart';
import '../shared/attendance_dispute_screen.dart';
import '../shared/discipline_points_screen.dart';
import '../shared/document_verify_screen.dart';
import '../shared/erapor_export_screen.dart';
import '../shared/gate_pass_screen.dart';
import '../shared/school_events_screen.dart';
import '../shared/settings_menu_screen.dart';
import '../student/gate_attendance_screen.dart';
import 'teacher_daily_checkin_screen.dart';
import 'teacher_emergency_qr_screen.dart';
import 'teacher_journal_screen.dart';
import 'teacher_schedules_screen.dart';

class TeacherDashboardScreen extends StatefulWidget {
  const TeacherDashboardScreen({super.key});

  /// Menentukan nomor pertemuan hari ini & ID sesi yang dapat dipakai ulang
  /// berdasarkan aturan **1 hari = 1 pertemuan** untuk kombinasi kelas + mata pelajaran:
  /// - Membuka-tutup sesi berkali-kali di tanggal WITA yang sama (`todayKey`)
  ///   selalu tetap pada pertemuan yang sama dan membuka kembali sesi hari ini.
  /// - Nomor pertemuan baru bertambah (+1) saat berganti hari (`tanggalKey != todayKey`)
  ///   setelah sesi hari sebelumnya selesai.
  static ({
    int pertemuanKe,
    String? activeTodaySessionId,
    String? reusableTodaySessionId,
  }) resolveDailySessionMeeting({
    required List<({String id, Map<String, dynamic> data})> matchingSessions,
    required String todayKey,
  }) {
    bool isDocActive(Map<String, dynamic> data) {
      if (data['isActive'] == true) return true;
      if (data['isActive'] == false) return false;
      final String stSesi =
          (data['status_sesi'] ?? '').toString().trim().toLowerCase();
      final String st = (data['status'] ?? '').toString().trim().toLowerCase();
      return stSesi == 'aktif' || st == 'aktif' || st == 'dibuka';
    }

    bool isDocCompleted(Map<String, dynamic> data) {
      if (data['isActive'] == false) return true;
      final String stSesi =
          (data['status_sesi'] ?? '').toString().trim().toLowerCase();
      final String st = (data['status'] ?? '').toString().trim().toLowerCase();
      return stSesi == 'ditutup' || st == 'selesai' || st == 'ditutup';
    }

    String extractDateKey(Map<String, dynamic> data) {
      final String explicit = (data['tanggalKey'] ?? '').toString().trim();
      if (explicit.isNotEmpty) return explicit;
      final dynamic ts =
          data['openedAt'] ?? data['waktu_buka'] ?? data['created_at'];
      if (ts is Timestamp) {
        return AcademicCalendarService.formatWitaDateKey(ts.toDate());
      }
      if (ts is DateTime) {
        return AcademicCalendarService.formatWitaDateKey(ts);
      }
      return isDocActive(data) ? todayKey : '';
    }

    int parsePertemuan(Map<String, dynamic> data) {
      final dynamic raw = data['pertemuanKe'] ?? data['pertemuan_ke'];
      if (raw is num && raw.isFinite && raw.round() > 0) {
        return raw.round().clamp(1, 64);
      }
      if (raw != null) {
        final int? parsed = int.tryParse(raw.toString().trim());
        if (parsed != null && parsed > 0) return parsed.clamp(1, 64);
      }
      return 0;
    }

    DateTime extractSortTime(Map<String, dynamic> data) {
      final dynamic ts = data['reopenedAt'] ??
          data['openedAt'] ??
          data['waktu_buka'] ??
          data['closedAt'] ??
          data['closed_at'] ??
          data['created_at'];
      if (ts is Timestamp) return ts.toDate();
      if (ts is DateTime) return ts;
      return DateTime.fromMillisecondsSinceEpoch(0);
    }

    final List<({String id, Map<String, dynamic> data, int pertemuan, DateTime time, bool active})>
        todayList = [];
    final Set<String> previousCompletedDates = <String>{};
    int maxPreviousPertemuan = 0;

    for (final item in matchingSessions) {
      final String docKey = extractDateKey(item.data);
      final int p = parsePertemuan(item.data);
      final bool active = isDocActive(item.data);

      if (docKey == todayKey) {
        todayList.add((
          id: item.id,
          data: item.data,
          pertemuan: p,
          time: extractSortTime(item.data),
          active: active,
        ));
      } else if (isDocCompleted(item.data)) {
        if (docKey.isNotEmpty) {
          previousCompletedDates.add(docKey);
        } else {
          previousCompletedDates.add('legacy_${item.id}');
        }
        if (p > maxPreviousPertemuan) {
          maxPreviousPertemuan = p;
        }
      }
    }

    final int fallbackNextPertemuan = ((maxPreviousPertemuan > 0
                ? maxPreviousPertemuan
                : previousCompletedDates.length) +
            1)
        .clamp(1, 64);

    if (todayList.isNotEmpty) {
      // Utamakan sesi yang sedang aktif hari ini; jika semuanya ditutup, pilih sesi terbaru hari ini
      // agar pembukaan ulang di hari yang sama melanjutkan pertemuan & data hadir hari ini.
      todayList.sort((a, b) {
        if (a.active != b.active) return a.active ? -1 : 1;
        final int tCmp = b.time.compareTo(a.time);
        if (tCmp != 0) return tCmp;
        return b.pertemuan.compareTo(a.pertemuan);
      });
      final primaryToday = todayList.first;
      final int resolvedPertemuan =
          primaryToday.pertemuan > 0 ? primaryToday.pertemuan : fallbackNextPertemuan;
      return (
        pertemuanKe: resolvedPertemuan,
        activeTodaySessionId: primaryToday.active ? primaryToday.id : null,
        reusableTodaySessionId: primaryToday.id,
      );
    }

    return (
      pertemuanKe: fallbackNextPertemuan,
      activeTodaySessionId: null,
      reusableTodaySessionId: null,
    );
  }

  @override
  State<TeacherDashboardScreen> createState() => _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen> {
  int _currentIndex = 0;

  double get schoolLat => _securitySettings.schoolLat;
  double get schoolLng => _securitySettings.schoolLng;

  SecuritySettings _securitySettings = SecuritySettingsService.cached;
  StreamSubscription<SecuritySettings>? _securitySub;

  // Warna Utama Sesuai Mockup VELORA
  static const Color navyDark = Color(0xFF0B2454);
  static const Color brightBlue = Color(0xFF1769D2);
  static const Color bgSoft = Color(0xFFF8FAFC);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color orangeWarning = Color(0xFFF59E0B);
  static const Color redDanger = Color(0xFFDC2626);

  // Filter Semester & Kelas Mengajar (Murni dari profil Guru & jadwal di Firestore)
  String _selectedSemester = 'Ganjil';
  final List<String> _semesterList = const ['Ganjil', 'Genap'];

  String? _selectedClass;
  String? _selectedMapel;
  ClassLevelFilter _selectedClassLevel = ClassLevelFilter.all;

  // Filter Halaman Rekap Kelas (Pertemuan ke-, Tanggal, Pencarian, Status Chip, & Mode Wali Kelas)
  int _selectedPertemuan = 1;
  final List<int> _pertemuanList = List<int>.generate(32, (index) => index + 1);
  DateTime _selectedRekapDate =
      DateTime.now().toUtc().add(const Duration(hours: 8));
  String _selectedRekapChip = 'Semua';
  bool _isViewingWaliKelasTab = false;
  late final TextEditingController _waliSearchController;
  late final FocusNode _waliSearchFocusNode;
  String _waliSearchQuery = '';
  String _selectedWaliFilter = 'Semua';

  TimeOfDay _startTime = const TimeOfDay(hour: 7, minute: 30);
  TimeOfDay _endTime = const TimeOfDay(hour: 9, minute: 0);
  final Map<String, TimeOfDay> _customStartTimesByClass = <String, TimeOfDay>{};
  final Map<String, TimeOfDay> _customEndTimesByClass = <String, TimeOfDay>{};
  bool _isUpdatingSession = false;
  bool _isExporting = false;

  // Penyimpanan lokal sementara untuk koreksi cepat status presensi siswa
  final Map<String, Map<String, dynamic>> _localRekapOverrides = {};

  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  String _searchQuery = '';

  // Stream Firestore stabil (diinisialisasi 1x di initState agar setState pencarian/filter tidak mereset stream)
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _userDocStream;
  late final Stream<List<SchoolClass>> _classesStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _schedulesStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _studentsStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _leaveStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _sessionsStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>>
      _attendanceRecordsStream;
  final Map<String, Stream<QuerySnapshot<Map<String, dynamic>>>>
      _presensiStreamsBySessionId =
      <String, Stream<QuerySnapshot<Map<String, dynamic>>>>{};

  Stream<QuerySnapshot<Map<String, dynamic>>> _presensiStreamFor(
    String sessionDocId,
  ) {
    return _presensiStreamsBySessionId.putIfAbsent(
      sessionDocId,
      () => FirebaseFirestore.instance
          .collection('sessions')
          .doc(sessionDocId)
          .collection('presensi')
          .snapshots(),
    );
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _waliSearchController = TextEditingController();
    _waliSearchFocusNode = FocusNode();

    final User? currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      _userDocStream = FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .snapshots();
    }
    _classesStream = ClassService.streamClasses();
    _schedulesStream =
        FirebaseFirestore.instance.collection('schedules').snapshots();
    _studentsStream = FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'siswa')
        .snapshots();
    _leaveStream = FirebaseFirestore.instance.collection('izin').snapshots();
    _sessionsStream =
        FirebaseFirestore.instance.collection('sessions').snapshots();
    _attendanceRecordsStream = FirebaseFirestore.instance
        .collection('attendance_records')
        .snapshots();

    _securitySub = SecuritySettingsService.watchSettings().listen((settings) {
      if (mounted) {
        setState(() => _securitySettings = settings);
      }
    });
  }

  @override
  void dispose() {
    _securitySub?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _waliSearchController.dispose();
    _waliSearchFocusNode.dispose();
    super.dispose();
  }

  String _getDynamicGreeting() {
    final int hour = DateTime.now().hour;
    if (hour >= 4 && hour < 11) return 'Selamat Pagi,';
    if (hour >= 11 && hour < 15) return 'Selamat Siang,';
    if (hour >= 15 && hour < 18) return 'Selamat Sore,';
    return 'Selamat Malam,';
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final String hour = time.hour.toString().padLeft(2, '0');
    final String minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute WITA';
  }

  String _formatDateIndonesia(DateTime date) {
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
    final String day = date.day.toString().padLeft(2, '0');
    final String month = months[date.month - 1];
    return '$day $month ${date.year}';
  }

  String _formatDateTimeWita(DateTime? dt) {
    final DateTime target = dt ?? DateTime.now();
    final String datePart = _formatDateIndonesia(target);
    final String hour = target.hour.toString().padLeft(2, '0');
    final String minute = target.minute.toString().padLeft(2, '0');
    return '$datePart • $hour:$minute WITA';
  }

  String _formatTimestamp(dynamic timestampValue) {
    if (timestampValue is Timestamp) {
      final DateTime dt = timestampValue.toDate();
      final String hour = dt.hour.toString().padLeft(2, '0');
      final String minute = dt.minute.toString().padLeft(2, '0');
      return '$hour:$minute WITA';
    }
    if (timestampValue is String && timestampValue.isNotEmpty) {
      return timestampValue;
    }
    return '-';
  }

  String _formatFullTimestamp(dynamic timestampValue) {
    if (timestampValue is Timestamp) {
      return _formatDateTimeWita(timestampValue.toDate());
    }
    return _formatDateTimeWita(DateTime.now());
  }

  String _formatDateKey(DateTime date) {
    return AcademicCalendarService.formatWitaDateKey(date);
  }

  String _todayWitaKey() {
    return AcademicCalendarService.formatWitaDateKey(
      AcademicCalendarService.nowWita(),
      alreadyWita: true,
    );
  }

  String _normalizeClassName(String rawKelas) {
    return rawKelas
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  String _normalizeStatusDisplay(String rawStatus) {
    final String lower = rawStatus.trim().toLowerCase();
    if (lower == 'hadir') return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpha' || lower == 'alpa') return 'Alpa';
    return rawStatus.trim().isNotEmpty ? rawStatus.trim() : 'Hadir';
  }

  String _extractLeaveDateKey(Map<String, dynamic> data) {
    final String directKey = (data['tanggalKey'] ?? '').toString().trim();
    if (directKey.isNotEmpty) return directKey;
    final dynamic ts =
        data['waktu_absen'] ?? data['createdAt'] ?? data['created_at'];
    if (ts is Timestamp) {
      return _formatDateKey(ts.toDate());
    }
    return '';
  }

  TimeOfDay? _parseTimeOfDayString(String raw) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (m == null) return null;
    final int? h = int.tryParse(m.group(1) ?? '');
    final int? min = int.tryParse(m.group(2) ?? '');
    if (h == null || min == null || h < 0 || h > 23 || min < 0 || min > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: min);
  }

  String _formatHHmm(TimeOfDay time) {
    final String h = time.hour.toString().padLeft(2, '0');
    final String m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  bool _isSessionDocActive(Map<String, dynamic> data) {
    if (data['isActive'] == true) return true;
    if (data['isActive'] == false) return false;
    final String stSesi =
        (data['status_sesi'] ?? '').toString().trim().toLowerCase();
    final String st = (data['status'] ?? '').toString().trim().toLowerCase();
    return stSesi == 'aktif' || st == 'aktif' || st == 'dibuka';
  }

  static const List<String> _orderedWeekdays = <String>[
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  String _dayNameFromWeekday(int weekday) {
    if (weekday >= 1 && weekday <= 7) {
      return _orderedWeekdays[weekday - 1];
    }
    return 'Senin';
  }

  int _dayOrderIndex(String rawHari) {
    final String lower = rawHari.trim().toLowerCase();
    for (int i = 0; i < _orderedWeekdays.length; i++) {
      if (_orderedWeekdays[i].toLowerCase() == lower) {
        return i + 1;
      }
    }
    return 99;
  }

  int _parseScheduleStartMinutes(Map<String, dynamic> data) {
    final String raw = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            data['waktu'] ??
            '')
        .toString();
    final TimeOfDay? t = _parseTimeOfDayString(raw);
    if (t == null) return 9999;
    return (t.hour * 60) + t.minute;
  }

  String _formatScheduleRangeText(Map<String, dynamic> data) {
    final String start = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            '')
        .toString()
        .trim();
    final String end = (data['jamSelesai'] ??
            data['jam_selesai'] ??
            data['waktu_tutup'] ??
            data['waktu_selesai'] ??
            '')
        .toString()
        .trim();
    if (start.isNotEmpty && end.isNotEmpty) {
      return '$start - $end WITA';
    }
    final String rawWaktu = (data['waktu'] ?? '').toString().trim();
    return rawWaktu.isNotEmpty ? rawWaktu : '-';
  }

  List<Map<String, dynamic>> _collectTeacherSchedules({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> scheduleDocs,
    required String teacherUid,
    required String teacherName,
  }) {
    final String lowerTeacherName = teacherName.trim().toLowerCase();
    final List<Map<String, dynamic>> result = <Map<String, dynamic>>[];

    for (final doc in scheduleDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docGuruId =
          (data['guruId'] ?? data['guru_id'] ?? data['guru_uid'] ?? '')
              .toString()
              .trim();
      final String docGuruName = (data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              data['guru_nama'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();

      final String rawHari = (data['hari'] ?? '').toString().trim();
      if (DataMigrationService.isWeekendDay(rawHari)) continue;

      final bool matchesTeacher =
          (teacherUid.isNotEmpty && docGuruId == teacherUid) ||
              (docGuruId.isEmpty &&
                  lowerTeacherName.isNotEmpty &&
                  docGuruName.isNotEmpty &&
                  docGuruName == lowerTeacherName);
      if (!matchesTeacher) continue;

      result.add(<String, dynamic>{...data, '_docId': doc.id});
    }

    result.sort((a, b) {
      final int dayCmp = _dayOrderIndex((a['hari'] ?? '').toString())
          .compareTo(_dayOrderIndex((b['hari'] ?? '').toString()));
      if (dayCmp != 0) return dayCmp;
      return _parseScheduleStartMinutes(a)
          .compareTo(_parseScheduleStartMinutes(b));
    });

    return result;
  }

  Map<String, dynamic>? _findTodayScheduleForClass({
    required List<Map<String, dynamic>> teacherSchedules,
    required String className,
    required String todayName,
  }) {
    final String normClass = _normalizeClassName(className);
    if (normClass.isEmpty) return null;
    final String lowerToday = todayName.trim().toLowerCase();

    for (final data in teacherSchedules) {
      final String docClass =
          _normalizeClassName((data['kelas'] ?? '').toString());
      final String docHari =
          (data['hari'] ?? '').toString().trim().toLowerCase();
      if (docClass == normClass && docHari == lowerToday) {
        return data;
      }
    }
    return null;
  }

  Map<String, dynamic>? _findNextUpcomingScheduleForClass({
    required List<Map<String, dynamic>> teacherSchedules,
    required String className,
    required int todayWeekday,
  }) {
    final String normClass = _normalizeClassName(className);
    if (normClass.isEmpty) return null;

    final List<Map<String, dynamic>> classOnly = teacherSchedules.where((data) {
      return _normalizeClassName((data['kelas'] ?? '').toString()) == normClass;
    }).toList();
    if (classOnly.isEmpty) return null;

    classOnly.sort((a, b) {
      final int dayA = _dayOrderIndex((a['hari'] ?? '').toString());
      final int dayB = _dayOrderIndex((b['hari'] ?? '').toString());
      final int distA =
          dayA <= 7 ? ((dayA - todayWeekday + 7) % 7) : 99;
      final int distB =
          dayB <= 7 ? ((dayB - todayWeekday + 7) % 7) : 99;
      final int effA = distA == 0 ? 7 : distA;
      final int effB = distB == 0 ? 7 : distB;
      final int cmp = effA.compareTo(effB);
      if (cmp != 0) return cmp;
      return _parseScheduleStartMinutes(a)
          .compareTo(_parseScheduleStartMinutes(b));
    });
    return classOnly.first;
  }

  Map<String, dynamic>? _findAnyTeacherScheduleForClass({
    required List<Map<String, dynamic>> teacherSchedules,
    required String className,
  }) {
    final String normClass = _normalizeClassName(className);
    if (normClass.isEmpty) return null;
    for (final data in teacherSchedules) {
      if (_normalizeClassName((data['kelas'] ?? '').toString()) == normClass) {
        return data;
      }
    }
    return null;
  }

  Future<void> _openAllTeacherSchedulesPage({
    required String teacherUid,
    required String teacherName,
    required String activeClass,
  }) async {
    final String? selectedClass = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => TeacherSchedulesScreen(
          teacherUid: teacherUid,
          teacherName: teacherName,
          activeClass: activeClass,
        ),
      ),
    );
    if (!mounted || selectedClass == null || selectedClass.trim().isEmpty) {
      return;
    }
    final String cleanClass = selectedClass.trim();
    setState(() {
      if (_selectedClassLevel != ClassLevelFilter.all &&
          !ClassLevelFilterHelper.matchesLevel(
            cleanClass,
            _selectedClassLevel,
          )) {
        _selectedClassLevel = ClassLevelFilter.all;
      }
      _selectedClass = cleanClass;
      _selectedMapel = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: navyDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Text(
          'Kelas aktif diubah ke $cleanClass.',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  String _sessionDocIdForClass(String className) {
    final String sanitized =
        className.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_');
    return 'sesi_${sanitized}_p$_selectedPertemuan';
  }

  Future<void> _pickSessionTime({
    required bool isStart,
    required String activeClass,
    required TimeOfDay currentValue,
  }) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: currentValue,
      helpText: isStart
          ? 'PILIH WAKTU MULAI (WITA)'
          : 'PILIH WAKTU TUTUP (WITA)',
      cancelText: 'Batal',
      confirmText: 'Simpan',
      hourLabelText: 'Jam',
      minuteLabelText: 'Menit',
      errorInvalidText: 'Masukkan waktu yang valid',
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (isStart) {
        _startTime = picked;
        _customStartTimesByClass[activeClass] = picked;
      } else {
        _endTime = picked;
        _customEndTimesByClass[activeClass] = picked;
      }
    });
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

  int _parseSafeInt(dynamic rawVal, {int fallback = 100}) {
    if (rawVal is num) {
      if (rawVal.isNaN || rawVal.isInfinite) return fallback;
      return rawVal.round().clamp(0, 100);
    }
    if (rawVal != null) {
      final double? parsedDouble = double.tryParse(rawVal.toString().trim());
      if (parsedDouble != null &&
          !parsedDouble.isNaN &&
          !parsedDouble.isInfinite) {
        return parsedDouble.round().clamp(0, 100);
      }
    }
    return fallback;
  }

  Future<void> _pickRekapDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedRekapDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      helpText: 'PILIH TANGGAL REKAPITULASI',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      fieldLabelText: 'Masukkan Tanggal',
      errorFormatText: 'Format tanggal tidak valid.',
      errorInvalidText: 'Tanggal di luar rentang.',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedRekapDate = picked;
    });
  }

  Future<void> _syncDailyLeavesIntoSession({
    required String sessionDocId,
    required String kelasTerpilih,
    required String teacherMapel,
  }) async {
    final String todayKey = _formatDateKey(DateTime.now());
    final String targetNormClass = _normalizeClassName(kelasTerpilih);
    if (targetNormClass.isEmpty) return;

    try {
      final QuerySnapshot<Map<String, dynamic>> leaveSnap =
          await FirebaseFirestore.instance
              .collection('izin')
              .where('tanggalKey', isEqualTo: todayKey)
              .get()
              .timeout(const Duration(seconds: 4));

      if (leaveSnap.docs.isEmpty) return;

      for (final leaveDoc in leaveSnap.docs) {
        final Map<String, dynamic> lData = leaveDoc.data();
        final String verifLower = (lData['status_verifikasi'] ??
                lData['statusVerifikasi'] ??
                lData['status_pengajuan'] ??
                '')
            .toString()
            .trim()
            .toLowerCase();
        if (verifLower == 'ditolak') continue;

        final String lClass = _normalizeClassName(
          (lData['kelas'] ?? lData['kelasNormalized'] ?? '').toString(),
        );
        if (lClass != targetNormClass) continue;

        final bool isFullDayLeave = lData['pengajuan_harian'] != false;
        if (!isFullDayLeave) {
          final String leaveMapel = (lData['mataPelajaran'] ??
                  lData['mata_pelajaran'] ??
                  lData['mapel'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
          if (leaveMapel.isNotEmpty &&
              leaveMapel != teacherMapel.trim().toLowerCase()) {
            continue;
          }
        }

        final String studentUid =
            (lData['userId'] ?? lData['siswa_id'] ?? '').toString().trim();
        if (studentUid.isEmpty) continue;

        // Pastikan siswa masih berstatus Aktif sebelum dicatat ke sesi hari ini
        bool isInactive = false;
        try {
          final DocumentSnapshot<Map<String, dynamic>> uDoc =
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(studentUid)
                  .get()
                  .timeout(const Duration(seconds: 3));
          final Map<String, dynamic>? uData = uDoc.data();
          if (uData != null) {
            isInactive = !UserFieldHelper.isActiveAccount(uData);
          }
        } catch (_) {}
        if (isInactive) continue;

        final String jenis = _normalizeStatusDisplay(
          (lData['jenis'] ?? lData['status'] ?? 'Izin').toString(),
        );
        final String nama =
            (lData['userName'] ?? lData['nama_lengkap'] ?? lData['nama'] ?? 'Siswa')
                .toString()
                .trim();
        final String nisn =
            (lData['nisn'] ?? lData['nisn_nip'] ?? lData['nis_nip'] ?? '-')
                .toString()
                .trim();
        final String alasan =
            (lData['alasan'] ?? lData['keterangan'] ?? lData['catatan_guru'] ?? '')
                .toString()
                .trim();

        await FirebaseFirestore.instance
            .collection('sessions')
            .doc(sessionDocId)
            .collection('presensi')
            .doc(studentUid)
            .set(
          {
            'uid': studentUid,
            'siswa_id': studentUid,
            'nama_lengkap': nama,
            'nama': nama,
            'nisn_nip': nisn,
            'nis_nip': nisn,
            'nisn': nisn,
            'kelas': kelasTerpilih,
            'mapel': teacherMapel,
            'mata_pelajaran': teacherMapel,
            'pertemuan_ke': _selectedPertemuan,
            'status': jenis,
            'jenis': jenis,
            'catatan_guru': alasan,
            'keterangan': alasan,
            'tanggalKey': todayKey,
            'pengajuan_harian': isFullDayLeave,
            'jarak_meter': '-',
            'waktu_absen':
                lData['waktu_absen'] ?? lData['createdAt'] ?? FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        ).timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      // Tetap sinkron secara real-time melalui stream izin di tampilan Guru
    }
  }

  /// Menghapus catatan Alpa otomatis sementara ketika Guru membuka kembali sesi
  /// di hari yang sama, sambil tetap mempertahankan seluruh data Hadir, Izin, Sakit,
  /// atau koreksi manual Guru sebelumnya.
  Future<void> _clearAutoAlpaOnSessionReopen(String sessionDocId) async {
    if (sessionDocId.trim().isEmpty) return;
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final QuerySnapshot<Map<String, dynamic>> presensiSnap = await db
          .collection('sessions')
          .doc(sessionDocId)
          .collection('presensi')
          .get()
          .timeout(const Duration(seconds: 5));

      for (final pDoc in presensiSnap.docs) {
        final Map<String, dynamic> pData = pDoc.data();
        final String st =
            (pData['status'] ?? '').toString().trim().toLowerCase();
        final String note =
            (pData['catatan_guru'] ?? '').toString().trim().toLowerCase();
        final bool isAutoAlpa = st == 'alpa' &&
            (pData['auto_alpa'] == true ||
                (pData['metode_presensi'] ?? '').toString().trim() ==
                    'auto_alpa' ||
                note == 'tidak melakukan presensi hingga sesi ditutup');
        if (!isAutoAlpa) continue;

        try {
          await pDoc.reference.delete().timeout(const Duration(seconds: 3));
        } catch (_) {}
        try {
          await db
              .collection('attendance_records')
              .doc('alpa_${sessionDocId}_${pDoc.id}')
              .delete()
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
      }
    } catch (_) {
      // Tetap izinkan sesi dibuka kembali meskipun pembersihan sebagian tertunda
    }
  }

  Future<void> _markAbsentStudentsAsAlpa({
    required String sessionDocId,
    required String kelasTerpilih,
    required String teacherMapel,
    required int pertemuanKe,
  }) async {
    final String todayKey = _todayWitaKey();
    final String targetNormClass = _normalizeClassName(kelasTerpilih);
    if (targetNormClass.isEmpty) return;

    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;

      // 1. Ambil seluruh siswa kelas ini yang berstatus Aktif (kecualikan Lulus/Nonaktif)
      final QuerySnapshot<Map<String, dynamic>> studentsSnap = await db
          .collection('users')
          .where('role', isEqualTo: 'siswa')
          .get()
          .timeout(const Duration(seconds: 5));

      // 2. Ambil daftar presensi yang sudah masuk pada sesi ini
      final QuerySnapshot<Map<String, dynamic>> presensiSnap = await db
          .collection('sessions')
          .doc(sessionDocId)
          .collection('presensi')
          .get()
          .timeout(const Duration(seconds: 5));

      final Set<String> recordedKeys = <String>{};
      for (final pDoc in presensiSnap.docs) {
        recordedKeys.add(pDoc.id);
        final Map<String, dynamic> pData = pDoc.data();
        final String pUid =
            (pData['userId'] ?? pData['uid'] ?? pData['siswa_id'] ?? '')
                .toString()
                .trim();
        final String pNisn = (pData['nisn'] ??
                pData['nisn_nip'] ??
                pData['nis_nip'] ??
                '')
            .toString()
            .trim();
        if (pUid.isNotEmpty) recordedKeys.add(pUid);
        if (pNisn.isNotEmpty && pNisn != '-') recordedKeys.add(pNisn);
      }

      // 3. Ambil daftar siswa dengan pengajuan Izin/Sakit harian pada tanggal hari ini
      final QuerySnapshot<Map<String, dynamic>> leaveSnap = await db
          .collection('izin')
          .where('tanggalKey', isEqualTo: todayKey)
          .get()
          .timeout(const Duration(seconds: 5));

      final Set<String> leaveKeys = <String>{};
      for (final lDoc in leaveSnap.docs) {
        final Map<String, dynamic> lData = lDoc.data();
        final String verif = (lData['status_verifikasi'] ??
                lData['statusVerifikasi'] ??
                lData['status_pengajuan'] ??
                '')
            .toString()
            .trim()
            .toLowerCase();
        if (verif == 'ditolak' || verif == 'rejected') continue;
        final String lClass = _normalizeClassName(
          (lData['kelas'] ?? lData['kelasNormalized'] ?? '').toString(),
        );
        if (lClass != targetNormClass) continue;

        final bool isFullDayLeave = lData['pengajuan_harian'] != false;
        if (!isFullDayLeave) {
          final String leaveMapel = (lData['mataPelajaran'] ??
                  lData['mata_pelajaran'] ??
                  lData['mapel'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
          if (leaveMapel.isNotEmpty &&
              leaveMapel != teacherMapel.trim().toLowerCase()) {
            continue;
          }
        }
        final String lUid =
            (lData['userId'] ?? lData['siswa_id'] ?? '').toString().trim();
        final String lNisn =
            (lData['nisn'] ?? lData['nisn_nip'] ?? '').toString().trim();
        if (lUid.isNotEmpty) leaveKeys.add(lUid);
        if (lNisn.isNotEmpty && lNisn != '-') leaveKeys.add(lNisn);
      }

      for (final uDoc in studentsSnap.docs) {
        final Map<String, dynamic> uData = uDoc.data();
        final String uClass = _normalizeClassName(
          (uData['kelas'] ?? uData['className'] ?? uData['class'] ?? '')
              .toString(),
        );
        if (uClass != targetNormClass) continue;

        final String stAkun =
            (uData['status_akun'] ?? uData['status'] ?? 'Aktif')
                .toString()
                .trim()
                .toLowerCase();
        if (stAkun == 'lulus' ||
            stAkun == 'nonaktif' ||
            stAkun == 'non-aktif' ||
            stAkun == 'tidak aktif') {
          continue;
        }

        final String studentUid = uDoc.id;
        final String nisn = (uData['nisn_nip'] ??
                uData['nis_nip'] ??
                uData['nisn'] ??
                '-')
            .toString()
            .trim();
        if (recordedKeys.contains(studentUid) ||
            (nisn != '-' && recordedKeys.contains(nisn))) {
          continue;
        }
        if (leaveKeys.contains(studentUid) ||
            (nisn != '-' && leaveKeys.contains(nisn))) {
          continue;
        }

        final String nama =
            (uData['nama_lengkap'] ?? uData['nama'] ?? 'Siswa')
                .toString()
                .trim();

        final Map<String, dynamic> alpaPayload = <String, dynamic>{
          'sessionId': sessionDocId,
          'session_id': sessionDocId,
          'userId': studentUid,
          'uid': studentUid,
          'siswa_id': studentUid,
          'userName': nama,
          'nama_lengkap': nama,
          'nama': nama,
          'nisn': nisn,
          'nisn_nip': nisn,
          'nis_nip': nisn,
          'kelas': kelasTerpilih,
          'mataPelajaran': teacherMapel,
          'mapel': teacherMapel,
          'mata_pelajaran': teacherMapel,
          'pertemuanKe': pertemuanKe,
          'pertemuan_ke': pertemuanKe,
          'tanggalKey': todayKey,
          'status': 'Alpa',
          'auto_alpa': true,
          'metode_presensi': 'auto_alpa',
          'jarak_meter': '-',
          'persentase': 0,
          'catatan_guru': 'Tidak melakukan presensi hingga sesi ditutup',
          'waktuPresensi': FieldValue.serverTimestamp(),
          'waktu_absen': FieldValue.serverTimestamp(),
        };

        await db
            .collection('sessions')
            .doc(sessionDocId)
            .collection('presensi')
            .doc(studentUid)
            .set(alpaPayload, SetOptions(merge: true))
            .timeout(const Duration(seconds: 3));

        await db
            .collection('attendance_records')
            .doc('alpa_${sessionDocId}_$studentUid')
            .set(alpaPayload, SetOptions(merge: true))
            .timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      // Tetap selesaikan penutupan sesi meskipun koneksi lambat
    }
  }

  Future<void> _toggleClassSession({
    required String teacherName,
    required String nipGuru,
    required String teacherMapel,
    required String kelasTerpilih,
    required bool currentlyOpen,
    required String? existingActiveSessionId,
    required int targetPertemuan,
    required String scheduledHari,
    required TimeOfDay effectiveStartTime,
    required TimeOfDay effectiveEndTime,
  }) async {
    if (kelasTerpilih.trim().isEmpty || kelasTerpilih == '-') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: redDanger,
          content: Text('Pilih kelas mengajar terlebih dahulu.'),
        ),
      );
      return;
    }

    // Cek Kalender Akademik: beri peringatan ramah bila Guru membuka sesi di Hari Libur Resmi
    if (!currentlyOpen) {
      try {
        final List<AcademicCalendarEvent> calEvents =
            await AcademicCalendarService.fetchEventsOnce();
        final AcademicCalendarEvent? holiday =
            AcademicCalendarService.findEventForDate(
          AcademicCalendarService.nowWita(),
          calEvents,
          alreadyWita: true,
        );
        if (holiday != null && holiday.isHoliday && mounted) {
          final bool? proceed = await showDialog<bool>(
            context: context,
            builder: (BuildContext ctx) => AlertDialog(
              title: const Text('Konfirmasi Hari Libur Sekolah'),
              content: Text(
                'Hari ini tercatat pada Kalender Akademik sebagai "${holiday.title}". '
                'Apakah Anda tetap ingin membuka sesi presensi $teacherMapel ($kelasTerpilih)?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: navyDark),
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('Tetap Buka Sesi'),
                ),
              ],
            ),
          );
          if (proceed != true) return;
        }
      } catch (_) {}
    }

    setState(() {
      _isUpdatingSession = true;
    });

    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String jamMulaiHHmm = _formatHHmm(effectiveStartTime);
    final String jamSelesaiHHmm = _formatHHmm(effectiveEndTime);
    final String waktuMulaiStr = _formatTimeOfDay(effectiveStartTime);
    final String waktuTutupStr = _formatTimeOfDay(effectiveEndTime);
    final String todayKey = _todayWitaKey();
    final String normClass = _normalizeClassName(kelasTerpilih);
    final bool nextOpen = !currentlyOpen;
    bool reusedExistingSession = false;
    bool reopenedSameDaySession = false;
    int effectivePertemuan = targetPertemuan;

    try {
      if (nextOpen) {
        // Aturan 1 Hari = 1 Pertemuan:
        // Cek apakah kelas & mapel ini sudah pernah membuka sesi pada tanggal hari ini (baik aktif maupun ditutup).
        // Jika sudah ada sesi hari ini yang ditutup, buka kembali dokumen sesi & pertemuan yang SAMA
        // tanpa meloncat ke pertemuan selanjutnya.
        String targetSessionDocId = '';
        String closedSameDayDocId = '';
        int closedSameDayPertemuan = 0;
        DateTime closedSameDayTime = DateTime.fromMillisecondsSinceEpoch(0);

        final QuerySnapshot<Map<String, dynamic>> existingSessions =
            await FirebaseFirestore.instance
                .collection('sessions')
                .where('tanggalKey', isEqualTo: todayKey)
                .get()
                .timeout(const Duration(seconds: 4));

        for (final doc in existingSessions.docs) {
          final Map<String, dynamic> sData = doc.data();
          final String sClass =
              _normalizeClassName((sData['kelas'] ?? '').toString());
          final String sMapel = (sData['mataPelajaran'] ??
                  sData['mapel'] ??
                  sData['mata_pelajaran'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
          if (sClass != normClass ||
              sMapel != teacherMapel.trim().toLowerCase()) {
            continue;
          }
          final int docPertemuan = _parseSafeInt(
            sData['pertemuanKe'] ?? sData['pertemuan_ke'],
            fallback: 0,
          );
          if (_isSessionDocActive(sData)) {
            targetSessionDocId = doc.id;
            if (docPertemuan > 0) effectivePertemuan = docPertemuan;
            reusedExistingSession = true;
            break;
          } else {
            final dynamic ts = sData['reopenedAt'] ??
                sData['openedAt'] ??
                sData['waktu_buka'] ??
                sData['closedAt'] ??
                sData['created_at'];
            final DateTime docTime = ts is Timestamp
                ? ts.toDate()
                : DateTime.fromMillisecondsSinceEpoch(0);
            if (closedSameDayDocId.isEmpty ||
                docTime.isAfter(closedSameDayTime) ||
                (docTime.isAtSameMomentAs(closedSameDayTime) &&
                    docPertemuan >= closedSameDayPertemuan)) {
              closedSameDayDocId = doc.id;
              closedSameDayPertemuan = docPertemuan;
              closedSameDayTime = docTime;
            }
          }
        }

        if (targetSessionDocId.isEmpty && closedSameDayDocId.isNotEmpty) {
          // Buka kembali sesi hari ini pada pertemuan yang sama
          targetSessionDocId = closedSameDayDocId;
          if (closedSameDayPertemuan > 0) {
            effectivePertemuan = closedSameDayPertemuan;
          }
          reopenedSameDaySession = true;

          // Bersihkan Alpa otomatis sementara agar siswa yang belum absen dapat melakukan presensi
          await _clearAutoAlpaOnSessionReopen(targetSessionDocId);

          await FirebaseFirestore.instance
              .collection('sessions')
              .doc(targetSessionDocId)
              .set({
            'session_id': targetSessionDocId,
            'kelas': kelasTerpilih,
            'kelasNormalized': normClass,
            'mataPelajaran': teacherMapel,
            'mapel': teacherMapel,
            'mata_pelajaran': teacherMapel,
            'guruId': currentUser?.uid ?? '-',
            'guru_id': currentUser?.uid ?? '-',
            'id_guru': currentUser?.uid ?? '-',
            'guruName': teacherName,
            'nama_guru': teacherName,
            'nip': nipGuru,
            'tanggalKey': todayKey,
            'hari': scheduledHari,
            'jamMulai': jamMulaiHHmm,
            'jamSelesai': jamSelesaiHHmm,
            'waktu_mulai': waktuMulaiStr,
            'waktu_tutup': waktuTutupStr,
            'pertemuanKe': effectivePertemuan,
            'pertemuan_ke': effectivePertemuan,
            'semester': 'Semester $_selectedSemester',
            'status': 'aktif',
            'status_sesi': 'aktif',
            'isActive': true,
            'reopenedAt': FieldValue.serverTimestamp(),
            'waktu_buka': FieldValue.serverTimestamp(),
            'lokasi_pusat': '$schoolLat, $schoolLng',
            'radius_meter': SecuritySettingsService.cached.schoolRadiusMeters,
          }, SetOptions(merge: true)).timeout(const Duration(seconds: 4));

          await NotificationService.sendSessionOpenedNotification(
            kelas: kelasTerpilih,
            mataPelajaran: teacherMapel,
            guruName: teacherName,
            sessionId: targetSessionDocId,
            pertemuanKe: effectivePertemuan,
          );

          await FirebaseFirestore.instance.collection('audit_logs').add({
            'action':
                'Membuka kembali sesi $teacherMapel ($kelasTerpilih • Pertemuan $effectivePertemuan)',
            'actor_name': teacherName,
            'actor_role': 'Guru',
            'kelas': kelasTerpilih,
            'mataPelajaran': teacherMapel,
            'pertemuan': effectivePertemuan,
            'category': 'Sesi',
            'badge': 'Sesi',
            'timestamp': FieldValue.serverTimestamp(),
          }).timeout(const Duration(seconds: 3));
        } else if (targetSessionDocId.isEmpty) {
          final String sanitizedClass = kelasTerpilih
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '_');
          final String sanitizedMapel = teacherMapel
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '_');
          targetSessionDocId =
              'sesi_${sanitizedClass}_${sanitizedMapel}_${todayKey}_p$effectivePertemuan';

          final DocumentReference<Map<String, dynamic>> sessionRef =
              FirebaseFirestore.instance
                  .collection('sessions')
                  .doc(targetSessionDocId);

          await sessionRef.set({
            'session_id': targetSessionDocId,
            'kelas': kelasTerpilih,
            'kelasNormalized': normClass,
            'mataPelajaran': teacherMapel,
            'mapel': teacherMapel,
            'mata_pelajaran': teacherMapel,
            'guruId': currentUser?.uid ?? '-',
            'guru_id': currentUser?.uid ?? '-',
            'id_guru': currentUser?.uid ?? '-',
            'guruName': teacherName,
            'nama_guru': teacherName,
            'nip': nipGuru,
            'tanggalKey': todayKey,
            'hari': scheduledHari,
            'jamMulai': jamMulaiHHmm,
            'jamSelesai': jamSelesaiHHmm,
            'waktu_mulai': waktuMulaiStr,
            'waktu_tutup': waktuTutupStr,
            'pertemuanKe': effectivePertemuan,
            'pertemuan_ke': effectivePertemuan,
            'semester': 'Semester $_selectedSemester',
            'status': 'aktif',
            'status_sesi': 'aktif',
            'isActive': true,
            'openedAt': FieldValue.serverTimestamp(),
            'waktu_buka': FieldValue.serverTimestamp(),
            'lokasi_pusat': '$schoolLat, $schoolLng',
            'radius_meter': SecuritySettingsService.cached.schoolRadiusMeters,
            'created_at': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true)).timeout(const Duration(seconds: 4));

          // Kirim notifikasi real-time ke seluruh siswa di kelas tersebut
          await NotificationService.sendSessionOpenedNotification(
            kelas: kelasTerpilih,
            mataPelajaran: teacherMapel,
            guruName: teacherName,
            sessionId: targetSessionDocId,
            pertemuanKe: effectivePertemuan,
          );

          await FirebaseFirestore.instance.collection('audit_logs').add({
            'action':
                'Membuka sesi $teacherMapel ($kelasTerpilih • Pertemuan $effectivePertemuan)',
            'actor_name': teacherName,
            'actor_role': 'Guru',
            'kelas': kelasTerpilih,
            'mataPelajaran': teacherMapel,
            'pertemuan': effectivePertemuan,
            'category': 'Sesi',
            'badge': 'Sesi',
            'timestamp': FieldValue.serverTimestamp(),
          }).timeout(const Duration(seconds: 3));
        }

        // Sinkronisasi otomatis pengajuan Izin/Sakit harian siswa kelas ini ke sesi aktif
        await _syncDailyLeavesIntoSession(
          sessionDocId: targetSessionDocId,
          kelasTerpilih: kelasTerpilih,
          teacherMapel: teacherMapel,
        );
      } else {
        final String targetDocId =
            (existingActiveSessionId != null && existingActiveSessionId.isNotEmpty)
                ? existingActiveSessionId
                : _sessionDocIdForClass(kelasTerpilih);

        // 1. Pastikan siswa dengan izin/sakit harian tetap tercatat Izin/Sakit (bukan Alpa)
        await _syncDailyLeavesIntoSession(
          sessionDocId: targetDocId,
          kelasTerpilih: kelasTerpilih,
          teacherMapel: teacherMapel,
        );

        // 2. Catat Alpa otomatis untuk siswa Aktif yang belum presensi & tidak Izin/Sakit hari ini
        await _markAbsentStudentsAsAlpa(
          sessionDocId: targetDocId,
          kelasTerpilih: kelasTerpilih,
          teacherMapel: teacherMapel,
          pertemuanKe: targetPertemuan,
        );

        // 3. Perbarui dokumen sesi menjadi selesai
        await FirebaseFirestore.instance
            .collection('sessions')
            .doc(targetDocId)
            .set({
          'status': 'selesai',
          'status_sesi': 'ditutup',
          'isActive': false,
          'closedAt': FieldValue.serverTimestamp(),
          'closed_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 4));

        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action':
              'Menutup sesi $teacherMapel ($kelasTerpilih • Pertemuan $targetPertemuan)',
          'actor_name': teacherName,
          'actor_role': 'Guru',
          'kelas': kelasTerpilih,
          'mataPelajaran': teacherMapel,
          'pertemuan': targetPertemuan,
          'category': 'Sesi',
          'badge': 'Sesi',
          'timestamp': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 3));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUpdatingSession = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: redDanger,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Gagal memperbarui status sesi ke server. Periksa koneksi internet lalu coba lagi. ($e)',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
      return;
    }

    if (!mounted) return;

    setState(() {
      _isUpdatingSession = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: nextOpen ? greenSuccess : navyDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Text(
          nextOpen
              ? (reusedExistingSession
                  ? 'Menampilkan sesi aktif $teacherMapel ($kelasTerpilih • Pertemuan $effectivePertemuan) hari ini.'
                  : reopenedSameDaySession
                      ? 'Sesi Pertemuan $effectivePertemuan hari ini ($kelasTerpilih) dibuka kembali. Data siswa yang sudah hadir tetap tersimpan.'
                      : 'Sesi $teacherMapel ($kelasTerpilih • Pertemuan $effectivePertemuan) dibuka ($waktuMulaiStr - $waktuTutupStr) & notifikasi dikirim ke siswa.')
              : 'Sesi $teacherMapel ($kelasTerpilih • Pertemuan $effectivePertemuan) ditutup. Siswa yang tidak hadir dicatat Alpa.',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );

    // Tawarkan pengisian Jurnal Mengajar & Berita Acara langsung setelah menutup sesi
    if (!nextOpen && mounted) {
      final String closedSessionId =
          (existingActiveSessionId != null && existingActiveSessionId.isNotEmpty)
              ? existingActiveSessionId
              : _sessionDocIdForClass(kelasTerpilih);
      int jHadir = 0;
      int jIzin = 0;
      int jSakit = 0;
      int jAlpa = 0;
      try {
        final QuerySnapshot<Map<String, dynamic>> presSnap =
            await FirebaseFirestore.instance
                .collection('sessions')
                .doc(closedSessionId)
                .collection('presensi')
                .get()
                .timeout(const Duration(seconds: 4));
        for (final QueryDocumentSnapshot<Map<String, dynamic>> pDoc
            in presSnap.docs) {
          final String st =
              (pDoc.data()['status'] ?? '').toString().trim().toLowerCase();
          if (st == 'hadir' || st == 'terlambat') {
            jHadir++;
          } else if (st == 'izin') {
            jIzin++;
          } else if (st == 'sakit') {
            jSakit++;
          } else if (st == 'alpa' || st == 'alpha') {
            jAlpa++;
          }
        }
      } catch (_) {}
      if (!mounted) return;
      await showTeachingJournalDialog(
        context: context,
        sessionId: closedSessionId,
        scheduleId: '',
        teacherUid: currentUser?.uid ?? '',
        teacherName: teacherName,
        className: kelasTerpilih,
        subject: teacherMapel,
        pertemuanKe: targetPertemuan,
        hadirCount: jHadir,
        izinCount: jIzin,
        sakitCount: jSakit,
        alpaCount: jAlpa,
      );
    }
  }

  String _buildOverrideKey({
    required String activeClass,
    required String teacherMapel,
    required String dateKey,
    required int pertemuan,
    required String nisn,
  }) =>
      '${_normalizeClassName(activeClass)}|${teacherMapel.trim().toLowerCase()}|$dateKey|p$pertemuan|$nisn';

  Future<void> _updateStudentStatusQuickly({
    required Map item,
    required String newStatus,
    required String teacherMapel,
    required String activeClass,
    String? customNote,
  }) async {
    final String docId = (item['docId'] ?? '').toString();
    final String nisn = (item['nisn'] ?? '-').toString();
    final String nama = (item['nama'] ?? 'Siswa').toString();
    final String catatanText =
        customNote ?? (item['catatan'] ?? '').toString();

    final String normalizedNewStatus = _normalizeStatusDisplay(newStatus);
    final DateTime nowWita =
        DateTime.now().toUtc().add(const Duration(hours: 8));
    final String nowClockWita =
        '${nowWita.hour.toString().padLeft(2, '0')}:${nowWita.minute.toString().padLeft(2, '0')} WITA';
    final String rekapDateKey = _formatDateKey(_selectedRekapDate);
    final int resolvedPct = normalizedNewStatus == 'Alpa' ? 0 : 100;
    final String overrideKey = _buildOverrideKey(
      activeClass: activeClass,
      teacherMapel: teacherMapel,
      dateKey: rekapDateKey,
      pertemuan: _selectedPertemuan,
      nisn: nisn,
    );

    setState(() {
      _localRekapOverrides[overrideKey] = {
        'status': normalizedNewStatus,
        'catatan': catatanText,
        'persentase': resolvedPct,
        'waktu': normalizedNewStatus == 'Hadir'
            ? (item['waktu'] != '-' &&
                    (item['waktu'] ?? '').toString().trim().isNotEmpty
                ? item['waktu']
                : nowClockWita)
            : '-',
      };
    });

    try {
      final String sanitizedClass = _normalizeClassName(activeClass)
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]'), '_');
      final String sanitizedMapel = teacherMapel
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]'), '_');
      final String sessionDocId =
          'sesi_${sanitizedClass}_${sanitizedMapel}_${rekapDateKey}_p$_selectedPertemuan';
      final String studentUid = (item['uid'] ?? docId).toString().trim();
      final String presensiDocId = studentUid.isNotEmpty
          ? studentUid
          : 'rekap_${sanitizedClass}_$nisn';
      final String targetRecordId =
          'koreksi_${sessionDocId}_$presensiDocId';

      final Map<String, dynamic> payload = {
        'sessionId': sessionDocId,
        'session_id': sessionDocId,
        if (studentUid.isNotEmpty) ...{
          'siswa_id': studentUid,
          'userId': studentUid,
          'uid': studentUid,
        },
        'nama_lengkap': nama,
        'nama': nama,
        'nisn_nip': nisn,
        'nis_nip': nisn,
        'nisn': nisn,
        'kelas': activeClass,
        'mapel': teacherMapel,
        'mataPelajaran': teacherMapel,
        'mata_pelajaran': teacherMapel,
        'pertemuan_ke': _selectedPertemuan,
        'pertemuanKe': _selectedPertemuan,
        'tanggalKey': rekapDateKey,
        'tanggal_key': rekapDateKey,
        'status': normalizedNewStatus,
        'catatan_guru': catatanText,
        'persentase': resolvedPct,
        'dikoreksi_oleh_guru': true,
        'waktu_koreksi': FieldValue.serverTimestamp(),
        'waktu_absen': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance
          .collection('sessions')
          .doc(sessionDocId)
          .collection('presensi')
          .doc(presensiDocId)
          .set(payload, SetOptions(merge: true))
          .timeout(const Duration(seconds: 3));

      await FirebaseFirestore.instance
          .collection('attendance_records')
          .doc(targetRecordId)
          .set(payload, SetOptions(merge: true))
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Perubahan lokal tetap tersimpan di layar meskipun sedang luring
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: greenSuccess,
        content: Text(
          'Status kehadiran $nama ($nisn) diperbarui menjadi $normalizedNewStatus.',
        ),
      ),
    );
  }

  Future<void> _showManualOverrideSheet(
    Map item,
    String teacherMapel,
    String activeClass,
  ) async {
    final String nama = (item['nama'] ?? 'Siswa').toString();
    final String nisn = (item['nisn'] ?? '-').toString();
    final String kelas = (item['kelas'] ?? activeClass).toString();
    String initialStatus = _normalizeStatusDisplay(
      (item['status'] ?? 'Hadir').toString(),
    );
    if (initialStatus != 'Hadir' &&
        initialStatus != 'Izin' &&
        initialStatus != 'Sakit' &&
        initialStatus != 'Alpa') {
      initialStatus = 'Hadir';
    }

    final ({String status, String note})? result =
        await Navigator.of(context, rootNavigator: true)
            .push<({String status, String note})>(
      MaterialPageRoute<({String status, String note})>(
        builder: (_) => _ManualAttendanceOverridePage(
          studentName: nama,
          studentNisn: nisn,
          studentClass: kelas,
          teacherMapel: teacherMapel,
          initialStatus: initialStatus,
          initialNote: (item['catatan'] ?? '').toString(),
        ),
      ),
    );

    if (result == null) return;

    await _updateStudentStatusQuickly(
      item: item,
      newStatus: result.status,
      teacherMapel: teacherMapel,
      activeClass: activeClass,
      customNote: result.note,
    );
  }

  String _sanitizeFileNamePart(String input) {
    final String cleaned = input
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'Data' : cleaned;
  }

  Future<void> _exportAttendanceReport({
    required String teacherName,
    required String teacherMapel,
    required String activeClass,
    required List<Map<String, dynamic>> students,
  }) async {
    if (_isExporting) return;

    if (students.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: redDanger,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Belum ada data kehadiran siswa untuk diekspor.',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
      return;
    }

    final ReportExportFormat? format =
        await ReportExportService.showExportFormatSheet(
      context,
      title: 'Ekspor Rekap $teacherMapel ($activeClass)',
    );
    if (format == null || !mounted) return;

    _isExporting = true;

    try {
      final String tanggalSesi = _formatDateIndonesia(_selectedRekapDate);
      final List<Map<String, dynamic>> sortedStudents =
          List<Map<String, dynamic>>.from(students)
            ..sort(
              (a, b) => (a['nama'] ?? '')
                  .toString()
                  .toLowerCase()
                  .compareTo((b['nama'] ?? '').toString().toLowerCase()),
            );

      final String safeMapel = _sanitizeFileNamePart(teacherMapel);
      final String safeClass = _sanitizeFileNamePart(activeClass);
      late final String fileName;

      if (format == ReportExportFormat.pdf ||
          format == ReportExportFormat.excel) {
        final List<AttendanceDetailReportRow> detailRows = sortedStudents
            .map((Map<String, dynamic> student) {
          final String normStatus =
              _normalizeStatusDisplay((student['status'] ?? 'Hadir').toString());
          return AttendanceDetailReportRow(
            studentName: (student['nama'] ?? 'Siswa').toString(),
            nisn: (student['nisn'] ?? '-').toString(),
            kelas: activeClass,
            mapel: teacherMapel,
            status: normStatus,
            isLate: student['is_late'] == true || student['terlambat'] == true,
            lateMinutes: student['terlambat_menit'] is num
                ? (student['terlambat_menit'] as num).round()
                : 0,
            timeDisplay: (student['waktu'] ?? '-').toString(),
            dateDisplay: tanggalSesi,
          );
        }).toList();

        if (format == ReportExportFormat.pdf) {
          fileName =
              'Laporan_${safeMapel}_${safeClass}_Pertemuan_$_selectedPertemuan.pdf';
          final Uint8List pdfBytes =
              await ReportExportService.generateOfficialAttendancePdfBytes(
            reportTitle: 'Laporan Rekapitulasi Kehadiran Siswa',
            scopeLabel: '$activeClass • Pertemuan Ke-$_selectedPertemuan',
            periodLabel: tanggalSesi,
            subjectLabel: teacherMapel,
            teacherOrActorName: teacherName,
            signerRoleLabel: 'Guru Mata Pelajaran',
            detailRows: detailRows,
          );
          if (!mounted) return;
          await ReportExportService.shareBinaryReport(
            context: context,
            fileName: fileName,
            bytes: pdfBytes,
            mimeType: 'application/pdf',
            subject: 'Laporan Kehadiran $teacherMapel - $activeClass',
            text:
                'Laporan Resmi PDF Kehadiran $teacherMapel ($activeClass • Pertemuan ke-$_selectedPertemuan • $tanggalSesi)',
          );
        } else {
          fileName =
              'Rekap_${safeMapel}_${safeClass}_Pertemuan_$_selectedPertemuan.xlsx';
          final Uint8List xlsxBytes =
              ReportExportService.generateAttendanceExcelBytes(
            reportTitle: 'Rekap Kehadiran $teacherMapel',
            scopeLabel: '$activeClass (Pertemuan $_selectedPertemuan)',
            periodLabel: tanggalSesi,
            teacherOrActorName: teacherName,
            detailRows: detailRows,
          );
          if (!mounted) return;
          await ReportExportService.shareBinaryReport(
            context: context,
            fileName: fileName,
            bytes: xlsxBytes,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            subject: 'Rekap Excel $teacherMapel - $activeClass',
            text:
                'Rekap Excel Kehadiran $teacherMapel ($activeClass • Pertemuan ke-$_selectedPertemuan • $tanggalSesi)',
          );
        }
      } else {
        final List<List<dynamic>> rows = <List<dynamic>>[
          ['LAPORAN REKAPITULASI KEHADIRAN SISWA'],
          ['Nama Sekolah', 'SMA Negeri 2 Tondano'],
          ['Nama Guru', teacherName],
          ['Mata Pelajaran', teacherMapel],
          ['Kelas Mengajar', activeClass],
          ['Pertemuan Ke-', _selectedPertemuan],
          ['Tanggal Sesi', tanggalSesi],
          <dynamic>[],
          ['No', 'Nama Siswa', 'NISN', 'Status Kehadiran', 'Jam Presensi WITA'],
        ];

        for (int i = 0; i < sortedStudents.length; i++) {
          final Map<String, dynamic> student = sortedStudents[i];
          rows.add([
            i + 1,
            (student['nama'] ?? 'Siswa').toString(),
            (student['nisn'] ?? '-').toString(),
            _normalizeStatusDisplay((student['status'] ?? 'Hadir').toString()),
            (student['waktu'] ?? '-').toString(),
          ]);
        }

        final String csvContent = Csv(addBom: true).encode(rows);
        fileName =
            'Rekap_${safeMapel}_${safeClass}_Pertemuan_$_selectedPertemuan.csv';

        final XFile exportFile = await buildCsvExportXFile(
          fileName: fileName,
          csvContent: csvContent,
        );

        if (!mounted) return;
        final RenderBox? renderBox = context.findRenderObject() as RenderBox?;
        final Rect? shareOrigin = renderBox != null
            ? (renderBox.localToGlobal(Offset.zero) & renderBox.size)
            : null;

        await SharePlus.instance.share(
          ShareParams(
            files: <XFile>[exportFile],
            subject: 'Laporan Kehadiran $teacherMapel - $activeClass',
            text:
                'Laporan Rekapitulasi Kehadiran $teacherMapel ($activeClass • Pertemuan ke-$_selectedPertemuan • $tanggalSesi)',
            sharePositionOrigin: shareOrigin,
          ),
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Laporan "$fileName" berhasil diekspor dan siap dibagikan.',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: redDanger,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Gagal mengekspor laporan kehadiran: $e',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } finally {
      _isExporting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _userDocStream,
      builder: (context, userSnapshot) {
        final String fallbackEmailUser =
            currentUser?.email?.split('@').first ?? 'Guru';
        String teacherName = fallbackEmailUser.isNotEmpty
            ? fallbackEmailUser[0].toUpperCase() +
                fallbackEmailUser.substring(1)
            : 'Guru SMA Negeri 2 Tondano';
        String nipGuru = '';
        String userWaliKelas = '';
        List<String> userPrimarySubjects = <String>[];

        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final Map<String, dynamic>? rawUser = userSnapshot.data!.data();
          if (rawUser != null) {
            final String dbNama =
                (rawUser['nama_lengkap'] ?? '').toString().trim();
            final String dbNip =
                (rawUser['nisn_nip'] ?? rawUser['nis_nip'] ?? '')
                    .toString()
                    .trim();
            final String dbMapel =
                (rawUser['mapel'] ?? rawUser['mata_pelajaran'] ?? '')
                    .toString()
                    .trim();

            if (dbNama.isNotEmpty && !dbNama.contains('@')) {
              teacherName = dbNama;
            }
            if (dbNip.isNotEmpty && dbNip != '-') {
              nipGuru = dbNip;
            }
            userWaliKelas = ClassService.normalizeWaliKelasValue(
              rawUser['wali_kelas'] ?? rawUser['waliKelas'],
            );

            final dynamic rawMapelAmpu = rawUser['mapel_ampu'];
            if (rawMapelAmpu is Iterable) {
              final List<String> parsedSubjects = rawMapelAmpu
                  .map((e) => e.toString().trim())
                  .where((e) => e.isNotEmpty && e != '-')
                  .toSet()
                  .toList();
              if (parsedSubjects.isNotEmpty) {
                userPrimarySubjects = parsedSubjects;
              }
            } else if (dbMapel.isNotEmpty && dbMapel != '-') {
              final List<String> parsedSubjects = dbMapel
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty && e != '-')
                  .toSet()
                  .toList();
              if (parsedSubjects.isNotEmpty) {
                userPrimarySubjects = parsedSubjects;
              }
            }
          }
        }

        final String teacherUid = currentUser?.uid ?? '';

        return StreamBuilder<List<SchoolClass>>(
          stream: _classesStream,
          builder: (context, classesSnapshot) {
            String waliKelas = userWaliKelas;
            if (waliKelas.isEmpty &&
                teacherUid.isNotEmpty &&
                classesSnapshot.hasData) {
              for (final SchoolClass c in classesSnapshot.data!) {
                if (c.waliKelasId.trim() == teacherUid) {
                  waliKelas = ClassService.normalizeWaliKelasValue(c.nama);
                  break;
                }
              }
            }

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _schedulesStream,
              builder: (context, schedulesSnapshot) {
                final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                    allScheduleDocs = schedulesSnapshot.data?.docs ?? const [];

                // Single Source of Truth: daftar kelas & mapel mengajar diturunkan langsung dari `schedules`
                final ({
                  int sessionCount,
                  List<String> classes,
                  List<String> subjects,
                }) teachingSummary =
                    ClassService.extractTeacherTeachingSummaryFromDocs(
                  scheduleDocs: allScheduleDocs,
                  teacherUid: teacherUid,
                  teacherName: teacherName,
                );

                final List<String> teacherClasses = teachingSummary.classes;
                final List<String> teacherSubjects =
                    teachingSummary.subjects.isNotEmpty
                        ? teachingSummary.subjects
                        : (userPrimarySubjects.isNotEmpty
                            ? userPrimarySubjects
                            : <String>['Mata Pelajaran']);

            final ClassLevelFilter effectiveClassLevel =
                _selectedClassLevel != ClassLevelFilter.all &&
                        ClassLevelFilterHelper.filterClasses(
                          teacherClasses,
                          _selectedClassLevel,
                        ).isNotEmpty
                    ? _selectedClassLevel
                    : ClassLevelFilter.all;

            final List<String> filteredTeacherClasses =
                ClassLevelFilterHelper.filterClasses(
              teacherClasses,
              effectiveClassLevel,
            );

            final String activeClass = filteredTeacherClasses.isEmpty
                ? '-'
                : (_selectedClass != null &&
                        filteredTeacherClasses.contains(_selectedClass))
                    ? _selectedClass!
                    : filteredTeacherClasses.first;

            void handleClassLevelChanged(ClassLevelFilter nextLevel) {
              setState(() {
                _selectedClassLevel = nextLevel;
                final List<String> nextClasses =
                    ClassLevelFilterHelper.filterClasses(
                  teacherClasses,
                  nextLevel,
                );
                if (nextClasses.isNotEmpty &&
                    (_selectedClass == null ||
                        !nextClasses.contains(_selectedClass))) {
                  _selectedClass = nextClasses.first;
                  _selectedMapel = null;
                }
              });
            }

            final List<Map<String, dynamic>> teacherSchedules =
                _collectTeacherSchedules(
              scheduleDocs: allScheduleDocs,
              teacherUid: teacherUid,
              teacherName: teacherName,
            );

            final DateTime nowDate = DateTime.now();
            final String actualTodayName = _dayNameFromWeekday(nowDate.weekday);
            final bool isWeekendToday =
                nowDate.weekday == DateTime.saturday ||
                    nowDate.weekday == DateTime.sunday;

            final Map<String, dynamic>? todayClassSchedule = isWeekendToday
                ? null
                : _findTodayScheduleForClass(
                    teacherSchedules: teacherSchedules,
                    className: activeClass,
                    todayName: actualTodayName,
                  );
            final Map<String, dynamic>? nextClassSchedule =
                todayClassSchedule == null
                    ? _findNextUpcomingScheduleForClass(
                        teacherSchedules: teacherSchedules,
                        className: activeClass,
                        todayWeekday: nowDate.weekday,
                      )
                    : null;
            final Map<String, dynamic>? referenceClassSchedule =
                todayClassSchedule ??
                    _findAnyTeacherScheduleForClass(
                      teacherSchedules: teacherSchedules,
                      className: activeClass,
                    );

            final String scheduledMapelForClass =
                (referenceClassSchedule?['mataPelajaran'] ??
                        referenceClassSchedule?['mapel'] ??
                        referenceClassSchedule?['mata_pelajaran'] ??
                        '')
                    .toString()
                    .trim();

            final String activeMapel = (_selectedMapel != null &&
                    teacherSubjects.contains(_selectedMapel))
                ? _selectedMapel!
                : (scheduledMapelForClass.isNotEmpty
                    ? scheduledMapelForClass
                    : teacherSubjects.first);

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _studentsStream,
              builder: (context, studentsSnapshot) {
                final Map<String, DateTime?> inactiveSinceByKey =
                    <String, DateTime?>{};

                if (studentsSnapshot.hasData) {
                  for (final doc in studentsSnapshot.data!.docs) {
                    final Map<String, dynamic> uData = doc.data();
                    final String rawStatus =
                        (uData['status_akun'] ?? uData['status'] ?? 'Aktif')
                            .toString()
                            .trim()
                            .toLowerCase();
                    final bool isInactive = rawStatus == 'lulus' ||
                        rawStatus == 'nonaktif' ||
                        rawStatus == 'non-aktif' ||
                        rawStatus == 'tidak aktif';
                    if (!isInactive) continue;

                    final dynamic updatedRaw = uData['status_updated_at'];
                    final DateTime? updatedAt =
                        updatedRaw is Timestamp ? updatedRaw.toDate() : null;

                    inactiveSinceByKey[doc.id] = updatedAt;
                    final String uidField =
                        (uData['uid'] ?? '').toString().trim();
                    if (uidField.isNotEmpty) {
                      inactiveSinceByKey[uidField] = updatedAt;
                    }
                    final String nisnField =
                        (uData['nisn_nip'] ?? uData['nis_nip'] ?? '')
                            .toString()
                            .trim();
                    if (nisnField.isNotEmpty && nisnField != '-') {
                      inactiveSinceByKey[nisnField] = updatedAt;
                    }
                  }
                }

                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _leaveStream,
                  builder: (context, leaveSnapshot) {
                    final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                        dailyLeaveDocs = leaveSnapshot.data?.docs ?? const [];

                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _sessionsStream,
                      builder: (context, allSessionsSnapshot) {
                        final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                            allSessionDocs =
                            allSessionsSnapshot.data?.docs ?? const [];

                        final String cleanWaliShell =
                            ClassService.normalizeWaliKelasValue(waliKelas);
                        final String? waliSidebarBadge =
                            cleanWaliShell.isNotEmpty
                                ? 'Wali ${ClassLevelFilterHelper.shortClassLabel(cleanWaliShell)}'
                                : null;
                        final String activeShellTitle = _currentIndex == 1
                            ? 'Rekap Kelas'
                            : _currentIndex == 2
                                ? 'Profil'
                                : 'Beranda';

                        final List<VeloraCommandItem> teacherCommandItems =
                            <VeloraCommandItem>[
                          VeloraCommandItem(
                            title: 'Check-In Harian & Dinas Luar Guru',
                            subtitle:
                                'Catat kehadiran harian pendidik atau lapor Dinas Luar',
                            category: 'Harian',
                            icon: Icons.how_to_reg_rounded,
                            tone: Velora3DIconTone.success,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => TeacherDailyCheckInScreen(
                                  teacherUid: currentUser?.uid ?? '',
                                  teacherName: teacherName,
                                  nip: nipGuru,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Jurnal Mengajar & Berita Acara',
                            subtitle:
                                'Catat materi KBM dan ekspor Berita Acara PDF resmi',
                            category: 'Akademik',
                            icon: Icons.menu_book_rounded,
                            tone: Velora3DIconTone.primary,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => TeacherJournalScreen(
                                  teacherUid: currentUser?.uid ?? '',
                                  teacherName: teacherName,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Presensi Gerbang & Meja Piket',
                            subtitle:
                                'Scan QR Kartu Pelajar siswa & pantau kedatangan hari ini',
                            category: 'Piket',
                            icon: Icons.sensor_door_rounded,
                            tone: Velora3DIconTone.success,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const GateAttendanceScreen(piketMode: true),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Dispensasi & Digital Gate Pass',
                            subtitle:
                                'Setujui izin keluar sementara siswa saat jam KBM',
                            category: 'Piket',
                            icon: Icons.directions_walk_rounded,
                            tone: Velora3DIconTone.warning,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const GatePassScreen(staffMode: true),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Verifikasi Koreksi Kehadiran Siswa',
                            subtitle:
                                'Tinjau & setujui sanggahan Alpa/Terlambat siswa',
                            category: 'Akademik',
                            icon: Icons.edit_calendar_rounded,
                            tone: Velora3DIconTone.info,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AttendanceDisputeScreen(
                                  staffMode: true,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Buku Poin Tata Tertib & Prestasi',
                            subtitle:
                                'Catat pelanggaran atau apresiasi prestasi peserta didik',
                            category: 'Kesiswaan',
                            icon: Icons.gavel_rounded,
                            tone: Velora3DIconTone.danger,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const DisciplinePointsScreen(
                                  staffMode: true,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Presensi Upacara & Ekstrakurikuler',
                            subtitle:
                                'Scan QR Kartu Pelajar untuk kegiatan non-KBM',
                            category: 'Kesiswaan',
                            icon: Icons.flag_rounded,
                            tone: Velora3DIconTone.primary,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SchoolEventsScreen(),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Rekap Kehadiran e-Rapor / Dapodik',
                            subtitle:
                                'Ekspor S/I/A semester per kelas format e-Rapor',
                            category: 'Akademik',
                            icon: Icons.table_chart_rounded,
                            tone: Velora3DIconTone.success,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => EraporExportScreen(
                                  initialClass: cleanWaliShell.isNotEmpty
                                      ? cleanWaliShell
                                      : activeClass,
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Verifikasi Keaslian Dokumen PDF',
                            subtitle:
                                'Scan QR stempel surat/laporan resmi sekolah',
                            category: 'Keamanan',
                            icon: Icons.verified_user_rounded,
                            tone: Velora3DIconTone.neutral,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const DocumentVerifyScreen(),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Jadwal Mengajar Saya',
                            subtitle:
                                'Lihat daftar jadwal mengajar mingguan per kelas',
                            category: 'Akademik',
                            icon: Icons.calendar_month_outlined,
                            onSelect: () async {
                              final String? pickedClass = await Navigator.of(
                                context,
                                rootNavigator: true,
                              ).push<String>(
                                MaterialPageRoute<String>(
                                  builder: (_) => TeacherSchedulesScreen(
                                    teacherUid: currentUser?.uid ?? '',
                                    teacherName: teacherName,
                                    activeClass: activeClass,
                                  ),
                                ),
                              );
                              if (pickedClass != null &&
                                  pickedClass.trim().isNotEmpty &&
                                  mounted) {
                                setState(() {
                                  _selectedClassLevel = ClassLevelFilter.all;
                                  _selectedClass = pickedClass.trim();
                                  _selectedMapel = null;
                                  _currentIndex = 0;
                                });
                              }
                            },
                          ),
                          VeloraCommandItem(
                            title: 'Analitik & Pembinaan Dini (EWS)',
                            subtitle:
                                'Lihat siswa rawan, tindak lanjut & cetak Surat Panggilan PDF',
                            category: 'Pembinaan',
                            icon: Icons.analytics_outlined,
                            tone: Velora3DIconTone.warning,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AttendanceAnalyticsScreen(
                                  actorRole: 'guru',
                                  actorName: teacherName,
                                  allowedClasses: cleanWaliShell.isNotEmpty
                                      ? <String>{cleanWaliShell}
                                      : teacherClasses.toSet(),
                                ),
                              ),
                            ),
                          ),
                          VeloraCommandItem(
                            title: 'Pengaturan Akun & Ubah Kata Sandi',
                            subtitle:
                                'Keamanan akun, panduan penggunaan & bantuan',
                            category: 'Akun',
                            icon: Icons.settings_outlined,
                            onSelect: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SettingsMenuScreen(
                                  role: 'guru',
                                  uid: currentUser?.uid,
                                  nama: teacherName,
                                  idNumber: nipGuru,
                                  extraInfo: activeMapel,
                                ),
                              ),
                            ),
                          ),
                        ];

                        final List<VeloraSidebarShortcutSection>
                            teacherSidebarSections =
                            <VeloraSidebarShortcutSection>[
                          VeloraSidebarShortcutSection(
                            title: 'HARIAN & PIKET',
                            items: <VeloraSidebarShortcutItem>[
                              VeloraSidebarShortcutItem(
                                label: 'Check-In Guru',
                                icon: Icons.how_to_reg_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => TeacherDailyCheckInScreen(
                                      teacherUid: currentUser?.uid ?? '',
                                      teacherName: teacherName,
                                      nip: nipGuru,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Jurnal Mengajar',
                                icon: Icons.menu_book_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => TeacherJournalScreen(
                                      teacherUid: currentUser?.uid ?? '',
                                      teacherName: teacherName,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Piket Gerbang',
                                icon: Icons.sensor_door_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const GateAttendanceScreen(
                                      piketMode: true,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Dispensasi Keluar',
                                icon: Icons.directions_walk_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const GatePassScreen(staffMode: true),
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
                                    builder: (_) =>
                                        const AttendanceDisputeScreen(
                                      staffMode: true,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          VeloraSidebarShortcutSection(
                            title: 'KESISWAAN & RAPOR',
                            items: <VeloraSidebarShortcutItem>[
                              VeloraSidebarShortcutItem(
                                label: 'Poin & Prestasi',
                                icon: Icons.gavel_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const DisciplinePointsScreen(
                                      staffMode: true,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Upacara & Ekskul',
                                icon: Icons.flag_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const SchoolEventsScreen(),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Rekap e-Rapor',
                                icon: Icons.table_chart_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => EraporExportScreen(
                                      initialClass: cleanWaliShell.isNotEmpty
                                          ? cleanWaliShell
                                          : activeClass,
                                    ),
                                  ),
                                ),
                              ),
                              VeloraSidebarShortcutItem(
                                label: 'Analitik & EWS',
                                icon: Icons.analytics_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AttendanceAnalyticsScreen(
                                      actorRole: 'guru',
                                      actorName: teacherName,
                                      allowedClasses: cleanWaliShell.isNotEmpty
                                          ? <String>{cleanWaliShell}
                                          : teacherClasses.toSet(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ];

                        return VeloraResponsiveShell(
                          selectedIndex: _currentIndex,
                          onSelectedIndexChanged: (index) {
                            setState(() {
                              _currentIndex = index;
                            });
                          },
                          sidebarSections: teacherSidebarSections,
                          backgroundColor: bgSoft,
                          userName: teacherName,
                          roleBadge: 'Guru',
                          secondaryRoleBadge: waliSidebarBadge,
                          onProfileTap: () =>
                              setState(() => _currentIndex = 2),
                          activePageTitle: activeShellTitle,
                          activePageSubtitle: 'SMA Negeri 2 Tondano',
                          commandItems: teacherCommandItems,
                          includeDirectorySearch: true,
                          mobileAppBar: _buildMockupAppBar(
                            teacherName: teacherName,
                            nipGuru: nipGuru,
                            teacherMapel: activeMapel,
                            currentUser: currentUser,
                          ),
                          desktopTopBarActions: <Widget>[
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: navyDark,
                                side: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () async {
                                final String? pickedClass =
                                    await Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push<String>(
                                  MaterialPageRoute<String>(
                                    builder: (_) => TeacherSchedulesScreen(
                                      teacherUid: currentUser?.uid ?? '',
                                      teacherName: teacherName,
                                      activeClass: activeClass,
                                    ),
                                  ),
                                );
                                if (pickedClass != null &&
                                    pickedClass.trim().isNotEmpty &&
                                    mounted) {
                                  setState(() {
                                    _selectedClass = pickedClass.trim();
                                    _currentIndex = 0;
                                  });
                                }
                              },
                              icon: const Icon(
                                Icons.calendar_month_outlined,
                                size: 17,
                              ),
                              label: Text(
                                'Jadwal',
                                style: AppTypography.subtitle(
                                  fontSize: 12.5,
                                  color: navyDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: 'Pengaturan',
                              icon: const Icon(
                                Icons.settings_outlined,
                                color: navyDark,
                                size: 21,
                              ),
                                              onPressed: () {
                                Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SettingsMenuScreen(
                                      role: 'guru',
                                      uid: currentUser?.uid,
                                      nama: teacherName,
                                      idNumber: nipGuru,
                                      extraInfo: activeMapel,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                          navItems: const <VeloraShellNavItem>[
                            VeloraShellNavItem(
                              label: 'Beranda',
                              description:
                                  'Kontrol sesi presensi & layanan harian guru',
                              icon: Icons.home_outlined,
                              activeIcon: Icons.home_rounded,
                            ),
                            VeloraShellNavItem(
                              label: 'Rekap Kelas',
                              shortLabel: 'Rekap',
                              description:
                                  'Rekap kehadiran kelas & pemantauan wali kelas',
                              icon: Icons.assignment_outlined,
                              activeIcon: Icons.assignment_rounded,
                            ),
                            VeloraShellNavItem(
                              label: 'Profil',
                              description:
                                  'Biodata pendidik & pengaturan keamanan akun',
                              icon: Icons.person_outline_rounded,
                              activeIcon: Icons.person_rounded,
                            ),
                          ],
                          body: _currentIndex == 1
                              ? _buildRekapKelasView(
                                  teacherName: teacherName,
                                  teacherMapel: activeMapel,
                                  allTeacherClasses: teacherClasses,
                                  teacherClasses: filteredTeacherClasses,
                                  activeClassLevel: effectiveClassLevel,
                                  onClassLevelChanged: handleClassLevelChanged,
                                  activeClass: activeClass,
                                  waliKelas: waliKelas,
                                  allStudentDocs:
                                      studentsSnapshot.data?.docs ?? const [],
                                  inactiveSinceByKey: inactiveSinceByKey,
                                  dailyLeaveDocs: dailyLeaveDocs,
                                  allSessionDocs: allSessionDocs,
                                )
                              : _currentIndex == 2
                                  ? _buildProfilGuruView(
                                      teacherName: teacherName,
                                      nipGuru: nipGuru,
                                      waliKelas: waliKelas,
                                      teacherSubjects: teacherSubjects,
                                      currentUser: currentUser,
                                    )
                                  : _buildBerandaGuruView(
                                      teacherName: teacherName,
                                      nipGuru: nipGuru,
                                      waliKelas: waliKelas,
                                      teacherMapel: activeMapel,
                                      teacherSubjects: teacherSubjects,
                                      allTeacherClasses: teacherClasses,
                                      teacherClasses: filteredTeacherClasses,
                                      activeClassLevel: effectiveClassLevel,
                                      onClassLevelChanged:
                                          handleClassLevelChanged,
                                      activeClass: activeClass,
                                      currentUser: currentUser,
                                      inactiveSinceByKey: inactiveSinceByKey,
                                      dailyLeaveDocs: dailyLeaveDocs,
                                      actualTodayName: actualTodayName,
                                      isWeekendToday: isWeekendToday,
                                      todayClassSchedule: todayClassSchedule,
                                      nextClassSchedule: nextClassSchedule,
                                      teacherSchedules: teacherSchedules,
                                      allSessionDocs: allSessionDocs,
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
      },
    );
  }

  PreferredSizeWidget _buildMockupAppBar({
    required String teacherName,
    required String nipGuru,
    required String teacherMapel,
    required User? currentUser,
  }) {
    if (_currentIndex == 1) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: AppTypography.buildAppBarTitle(
          title: 'Rekap Kelas',
          subtitle: 'SMA Negeri 2 Tondano',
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
                    role: 'guru',
                    uid: currentUser?.uid,
                    nama: teacherName,
                    idNumber: nipGuru,
                    extraInfo: teacherMapel,
                  ),
                ),
              );
            },
          ),
        ],
      );
    }

    // Tab 0 — Header Beranda seragam dengan seluruh role
    return AppBar(
      backgroundColor: navyDark,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      centerTitle: false,
      title: AppTypography.buildAppBarTitle(
        title: 'Beranda',
        subtitle: 'SMA Negeri 2 Tondano',
      ),
    );
  }

  bool _isInactiveStudentKey(
    String docId,
    String nisn,
    Map<String, DateTime?> inactiveSinceByKey,
  ) {
    return inactiveSinceByKey.containsKey(docId) ||
        (nisn.isNotEmpty && nisn != '-' && inactiveSinceByKey.containsKey(nisn));
  }

  bool _shouldPreserveHistoricalRecord({
    required String docId,
    required String nisn,
    required dynamic waktuAbsen,
    required Map<String, DateTime?> inactiveSinceByKey,
  }) {
    if (!_isInactiveStudentKey(docId, nisn, inactiveSinceByKey)) {
      return true;
    }
    if (waktuAbsen is! Timestamp) return false;
    final DateTime recordTime = waktuAbsen.toDate();
    final DateTime? inactiveSince =
        inactiveSinceByKey[docId] ?? inactiveSinceByKey[nisn];
    if (inactiveSince != null) {
      return recordTime.isBefore(inactiveSince);
    }
    final DateTime now = DateTime.now();
    final DateTime startOfToday = DateTime(now.year, now.month, now.day);
    return recordTime.isBefore(startOfToday);
  }

  // ==================== TAB 0: BERANDA GURU ====================
  Widget _buildBerandaGuruView({
    required String teacherName,
    required String nipGuru,
    required String waliKelas,
    required String teacherMapel,
    required List<String> teacherSubjects,
    required List<String> allTeacherClasses,
    required List<String> teacherClasses,
    required ClassLevelFilter activeClassLevel,
    required ValueChanged<ClassLevelFilter> onClassLevelChanged,
    required String activeClass,
    required User? currentUser,
    required Map<String, DateTime?> inactiveSinceByKey,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> dailyLeaveDocs,
    required String actualTodayName,
    required bool isWeekendToday,
    required Map<String, dynamic>? todayClassSchedule,
    required Map<String, dynamic>? nextClassSchedule,
    required List<Map<String, dynamic>> teacherSchedules,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allSessionDocs,
  }) {
    final String todayKey = _todayWitaKey();
    final String activeNormClass = _normalizeClassName(activeClass);
    final String activeMapelLower = teacherMapel.trim().toLowerCase();

    // Kumpulkan seluruh sesi untuk kelas & mapel aktif agar penentuan nomor pertemuan
    // mengikuti aturan 1 hari = 1 pertemuan (buka-tutup di hari yang sama tetap di pertemuan itu).
    final List<({String id, Map<String, dynamic> data})> matchingSessions =
        <({String id, Map<String, dynamic> data})>[];
    for (final sDoc in allSessionDocs) {
      final Map<String, dynamic> sData = sDoc.data();
      final String sClass =
          _normalizeClassName((sData['kelas'] ?? '').toString());
      if (sClass != activeNormClass || activeNormClass.isEmpty) continue;

      final String sMapel = (sData['mataPelajaran'] ??
              sData['mapel'] ??
              sData['mata_pelajaran'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (sMapel.isNotEmpty &&
          activeMapelLower.isNotEmpty &&
          sMapel != activeMapelLower) {
        continue;
      }
      matchingSessions.add((id: sDoc.id, data: sData));
    }

    final ({
      int pertemuanKe,
      String? activeTodaySessionId,
      String? reusableTodaySessionId,
    }) dailyMeeting = TeacherDashboardScreen.resolveDailySessionMeeting(
      matchingSessions: matchingSessions,
      todayKey: todayKey,
    );

    final bool isSessionOpen = dailyMeeting.activeTodaySessionId != null;
    final bool hasScheduleToday = todayClassSchedule != null;
    final int dynamicPertemuan = dailyMeeting.pertemuanKe;
    final QueryDocumentSnapshot<Map<String, dynamic>>? activeSessionTodayDoc =
        dailyMeeting.activeTodaySessionId == null
            ? null
            : allSessionDocs
                .where((d) => d.id == dailyMeeting.activeTodaySessionId)
                .firstOrNull;

    final TimeOfDay scheduleStart = _parseTimeOfDayString(
          (todayClassSchedule?['jamMulai'] ??
                  todayClassSchedule?['jam_mulai'] ??
                  todayClassSchedule?['waktu_mulai'] ??
                  '')
              .toString(),
        ) ??
        _startTime;
    final TimeOfDay scheduleEnd = _parseTimeOfDayString(
          (todayClassSchedule?['jamSelesai'] ??
                  todayClassSchedule?['jam_selesai'] ??
                  todayClassSchedule?['waktu_tutup'] ??
                  todayClassSchedule?['waktu_selesai'] ??
                  '')
              .toString(),
        ) ??
        _endTime;

    final TimeOfDay effectiveStartTime =
        _customStartTimesByClass[activeClass] ?? scheduleStart;
    final TimeOfDay effectiveEndTime =
        _customEndTimesByClass[activeClass] ?? scheduleEnd;

    final String liveSessionDocId = dailyMeeting.activeTodaySessionId ??
        dailyMeeting.reusableTodaySessionId ??
        _sessionDocIdForClass(activeClass);

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: activeClass != '-' ? _presensiStreamFor(liveSessionDocId) : null,
      builder: (context, snapshot) {
        final Map<String, Map<String, dynamic>> mergedRecords =
            <String, Map<String, dynamic>>{};

        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          for (final doc in snapshot.data!.docs) {
            final Map<String, dynamic> rawData = doc.data();
            final String itemClass = (rawData['kelas'] ?? '').toString();
            if (itemClass.isEmpty ||
                _normalizeClassName(itemClass) == activeNormClass) {
              final String nisn = (rawData['nisn_nip'] ??
                      rawData['nis_nip'] ??
                      rawData['nisn'] ??
                      '-')
                  .toString();
              final String studentUid = (rawData['userId'] ??
                      rawData['uid'] ??
                      rawData['siswa_id'] ??
                      doc.id)
                  .toString()
                  .trim();
              // Pada sesi kelas aktif, hanya tampilkan siswa berstatus Aktif
              if (_isInactiveStudentKey(
                    studentUid,
                    nisn,
                    inactiveSinceByKey,
                  ) ||
                  _isInactiveStudentKey(
                    doc.id,
                    nisn,
                    inactiveSinceByKey,
                  )) {
                continue;
              }
              final Map<String, dynamic>? override =
                  _localRekapOverrides[nisn];
              final String dedupKey = nisn != '-' && nisn.isNotEmpty
                  ? nisn
                  : studentUid;
              mergedRecords[dedupKey] = {
                'docId': doc.id,
                'uid': studentUid,
                'nama': (rawData['userName'] ??
                        rawData['nama_lengkap'] ??
                        rawData['nama'] ??
                        'Siswa')
                    .toString(),
                'nisn': nisn,
                'kelas': activeClass,
                'status': _normalizeStatusDisplay(
                  (override?['status'] ?? rawData['status'] ?? 'Hadir')
                      .toString(),
                ),
                'waktu': _formatTimestamp(
                  rawData['waktuPresensi'] ?? rawData['waktu_absen'],
                ),
                'waktuFull': _formatFullTimestamp(
                  rawData['waktuPresensi'] ?? rawData['waktu_absen'],
                ),
                'jarak': (rawData['jarak_meter'] ?? '-').toString(),
                'persentase': _parseSafeInt(
                  override?['persentase'] ?? rawData['persentase'],
                  fallback: 100,
                ),
                'catatan': (override?['catatan'] ??
                        rawData['catatan_guru'] ??
                        rawData['alasan'] ??
                        '')
                    .toString(),
              };
            }
          }
        }

        // Sinkronisasi otomatis siswa berstatus Izin/Sakit harian/mapel cocok hari ini pada kelas ini
        for (final leaveDoc in dailyLeaveDocs) {
          final Map<String, dynamic> lData = leaveDoc.data();
          final String verifLower = (lData['status_verifikasi'] ??
                  lData['statusVerifikasi'] ??
                  lData['status_pengajuan'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
          if (verifLower == 'ditolak') continue;
          if (_extractLeaveDateKey(lData) != todayKey) continue;
          final String lClass = _normalizeClassName(
            (lData['kelas'] ?? lData['kelasNormalized'] ?? '').toString(),
          );
          if (lClass != activeNormClass || activeNormClass.isEmpty) continue;
          final bool isFullDayLeave = lData['pengajuan_harian'] != false;
          if (!isFullDayLeave) {
            final String leaveMapel = (lData['mataPelajaran'] ??
                    lData['mata_pelajaran'] ??
                    lData['mapel'] ??
                    '')
                .toString()
                .trim()
                .toLowerCase();
            if (leaveMapel.isNotEmpty &&
                leaveMapel != teacherMapel.trim().toLowerCase()) {
              continue;
            }
          }

          final String studentUid =
              (lData['userId'] ?? lData['siswa_id'] ?? leaveDoc.id)
                  .toString()
                  .trim();
          final String nisn = (lData['nisn'] ??
                  lData['nisn_nip'] ??
                  lData['nis_nip'] ??
                  '-')
              .toString()
              .trim();
          if (_isInactiveStudentKey(studentUid, nisn, inactiveSinceByKey)) {
            continue;
          }

          final String dedupKey = nisn != '-' && nisn.isNotEmpty
              ? nisn
              : studentUid;
          final Map<String, dynamic>? existing = mergedRecords[dedupKey];
          final Map<String, dynamic>? override = _localRekapOverrides[
              _buildOverrideKey(
                activeClass: activeClass,
                teacherMapel: teacherMapel,
                dateKey: todayKey,
                pertemuan: _selectedPertemuan,
                nisn: nisn,
              )];
          final String leaveStatus = _normalizeStatusDisplay(
            (lData['jenis'] ?? lData['status'] ?? 'Izin').toString(),
          );

          if (existing == null || existing['status'] == 'Alpa') {
            mergedRecords[dedupKey] = {
              'docId': studentUid,
              'uid': studentUid,
              'nama': (lData['userName'] ??
                      lData['nama_lengkap'] ??
                      lData['nama'] ??
                      'Siswa')
                  .toString(),
              'nisn': nisn,
              'kelas': activeClass,
              'status': _normalizeStatusDisplay(
                (override?['status'] ?? leaveStatus).toString(),
              ),
              'waktu': _formatTimestamp(
                lData['waktu_absen'] ?? lData['createdAt'],
              ),
              'waktuFull': _formatFullTimestamp(
                lData['waktu_absen'] ?? lData['createdAt'],
              ),
              'jarak': '-',
              'persentase': 100,
              'catatan': (override?['catatan'] ??
                      lData['alasan'] ??
                      lData['keterangan'] ??
                      '')
                  .toString(),
            };
          }
        }

        final List<Map<String, dynamic>> sessionRecords =
            mergedRecords.values.toList();
        final bool isDesktop = ResponsiveLayout.isDesktop(context);
        final double hPad = ResponsiveLayout.horizontalPadding(context);
        final String cleanWali = ClassService.normalizeWaliKelasValue(waliKelas);

        final Widget identityCard = _buildTeacherIdentityCard(
          teacherName: teacherName,
          nipGuru: nipGuru,
          waliKelas: waliKelas,
          teacherMapel: teacherMapel,
          teacherSubjects: teacherSubjects,
          allTeacherClasses: allTeacherClasses,
          teacherClasses: teacherClasses,
          activeClassLevel: activeClassLevel,
          onClassLevelChanged: onClassLevelChanged,
          activeClass: activeClass,
        );

        final Widget sessionControlCard = _buildSessionControlCard(
          teacherName: teacherName,
          nipGuru: nipGuru,
          teacherMapel: teacherMapel,
          activeClass: activeClass,
          isSessionOpen: isSessionOpen,
          hasScheduleToday: hasScheduleToday,
          isWeekendToday: isWeekendToday,
          existingActiveSessionId: activeSessionTodayDoc?.id,
          pertemuanKe: dynamicPertemuan,
          todayName: actualTodayName,
          effectiveStartTime: effectiveStartTime,
          effectiveEndTime: effectiveEndTime,
        );

        final Widget todayScheduleCard = _buildTodayScheduleCard(
          teacherUid: currentUser?.uid ?? '',
          teacherName: teacherName,
          teacherMapel: teacherMapel,
          activeClass: activeClass,
          isSessionOpen: isSessionOpen,
          isWeekendToday: isWeekendToday,
          todayName: actualTodayName,
          todayClassSchedule: todayClassSchedule,
          nextClassSchedule: nextClassSchedule,
          effectiveStartTime: effectiveStartTime,
          effectiveEndTime: effectiveEndTime,
        );

        final Widget recentActivitiesCard = _buildRecentTeacherActivitiesCard(
          sessionRecords: sessionRecords,
          teacherMapel: teacherMapel,
          activeClass: activeClass,
          currentUser: currentUser,
          isSessionOpen: isSessionOpen,
          effectiveStartTime: effectiveStartTime,
        );

        return ResponsivePageContainer(
          type: ResponsivePageWidth.wide,
          maxWidthOverride: isDesktop ? 1180 : null,
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isDesktop ? hPad : 14.0,
              vertical: isDesktop ? 20.0 : 14.0,
            ),
            child: isDesktop
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AcademicCalendarBanner(),
                      _buildSubstituteAssignmentsBanner(
                        teacherUid: currentUser?.uid ?? '',
                        teacherName: teacherName,
                        nipGuru: nipGuru,
                      ),
                      identityCard,
                      const SizedBox(height: 14),
                      _buildTeacherQuickToolsRow(
                        teacherUid: currentUser?.uid ?? '',
                        teacherName: teacherName,
                        nipGuru: nipGuru,
                        defaultClass: cleanWali.isNotEmpty ? cleanWali : activeClass,
                        primaryOnly: true,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                sessionControlCard,
                                const SizedBox(height: 14),
                                if (isSessionOpen) ...[
                                  _buildLiveSessionStudentsCard(
                                    sessionRecords: sessionRecords,
                                    teacherMapel: teacherMapel,
                                    activeClass: activeClass,
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                todayScheduleCard,
                              ],
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Ringkasan KPI Mengajar Desktop
                                Row(
                                  children: [
                                    Expanded(
                                      child: DesktopKpiCard(
                                        label: 'Jadwal Mengajar',
                                        value: '${teacherSchedules.length}',
                                        subtitle: 'Sesi / minggu',
                                        icon: Icons.calendar_month_outlined,
                                        iconColor: brightBlue,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: DesktopKpiCard(
                                        label: 'Kelas Diampu',
                                        value: '${allTeacherClasses.length}',
                                        subtitle: activeClass != '-'
                                            ? 'Aktif: $activeClass'
                                            : 'Pilih kelas',
                                        icon: Icons.class_outlined,
                                        iconColor: const Color(0xFF0F766E),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: DesktopKpiCard(
                                        label: 'Pertemuan Ke',
                                        value: '$dynamicPertemuan',
                                        subtitle: isSessionOpen
                                            ? 'Sesi sedang dibuka'
                                            : 'Sesi belum dibuka',
                                        icon: Icons.play_lesson_outlined,
                                        iconColor: isSessionOpen
                                            ? greenSuccess
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: DesktopKpiCard(
                                        label: 'Tercatat Sesi Ini',
                                        value: '${sessionRecords.length}',
                                        subtitle: activeClass != '-'
                                            ? activeClass
                                            : 'Belum ada sesi',
                                        icon: Icons.how_to_reg_outlined,
                                        iconColor: navyDark,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                _buildAnnouncementsSection(),
                                if (cleanWali.isNotEmpty) ...[
                                  VeloraFadeSlideIn.stagger(
                                    index: 2,
                                    child: VeloraInteractiveCard.menuTile(
                                      icon: Icons.school_outlined,
                                      tone: Velora3DIconTone.primary,
                                      title: 'Pemantauan Wali Kelas',
                                      subtitle:
                                          'Buka rekap kehadiran & EWS $cleanWali',
                                      compact: true,
                                      onTap: () {
                                        setState(() {
                                          _isViewingWaliKelasTab = true;
                                          _currentIndex = 1;
                                        });
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                recentActivitiesCard,
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AcademicCalendarBanner(),
                      _buildSubstituteAssignmentsBanner(
                        teacherUid: currentUser?.uid ?? '',
                        teacherName: teacherName,
                        nipGuru: nipGuru,
                      ),
                      identityCard,
                      const SizedBox(height: 12),
                      _buildTeacherQuickToolsRow(
                        teacherUid: currentUser?.uid ?? '',
                        teacherName: teacherName,
                        nipGuru: nipGuru,
                        defaultClass: cleanWali.isNotEmpty ? cleanWali : activeClass,
                      ),
                      const SizedBox(height: 12),
                      _buildAnnouncementsSection(),
                      sessionControlCard,
                      const SizedBox(height: 12),
                      if (isSessionOpen) ...[
                        _buildLiveSessionStudentsCard(
                          sessionRecords: sessionRecords,
                          teacherMapel: teacherMapel,
                          activeClass: activeClass,
                        ),
                        const SizedBox(height: 12),
                      ],
                      todayScheduleCard,
                      const SizedBox(height: 12),
                      recentActivitiesCard,
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _buildTeacherQuickToolsRow({
    required String teacherUid,
    required String teacherName,
    required String nipGuru,
    required String defaultClass,
    bool primaryOnly = false,
  }) {
    Widget chipBtn({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: navyDark,
          side: const BorderSide(color: Color(0xFFE2E8F0)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 15),
        label: Text(
          label,
          style: AppTypography.subtitle(fontSize: 12.5, color: navyDark),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chipBtn(
          icon: Icons.how_to_reg_outlined,
          label: 'Check-In Guru',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => TeacherDailyCheckInScreen(
                teacherUid: teacherUid,
                teacherName: teacherName,
                nip: nipGuru,
              ),
            ),
          ),
        ),
        chipBtn(
          icon: Icons.menu_book_outlined,
          label: 'Jurnal Mengajar',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => TeacherJournalScreen(
                teacherUid: teacherUid,
                teacherName: teacherName,
              ),
            ),
          ),
        ),
        chipBtn(
          icon: Icons.sensor_door_outlined,
          label: 'Piket Gerbang',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const GateAttendanceScreen(piketMode: true),
            ),
          ),
        ),
        if (!primaryOnly) ...[
        chipBtn(
          icon: Icons.directions_walk_rounded,
          label: 'Gate Pass',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const GatePassScreen(staffMode: true),
            ),
          ),
        ),
        chipBtn(
          icon: Icons.edit_calendar_rounded,
          label: 'Koreksi Absen',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const AttendanceDisputeScreen(staffMode: true),
            ),
          ),
        ),
        chipBtn(
          icon: Icons.gavel_rounded,
          label: 'Poin & Prestasi',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const DisciplinePointsScreen(staffMode: true),
            ),
          ),
        ),
        chipBtn(
          icon: Icons.flag_rounded,
          label: 'Upacara & Ekskul',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const SchoolEventsScreen(),
            ),
          ),
        ),
        chipBtn(
          icon: Icons.table_chart_rounded,
          label: 'Rekap e-Rapor',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => EraporExportScreen(initialClass: defaultClass),
            ),
          ),
        ),
        chipBtn(
          icon: Icons.verified_user_outlined,
          label: 'Cek Dokumen',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const DocumentVerifyScreen(),
            ),
          ),
        ),
        ],
      ],
    );
  }

  Widget _buildSubstituteAssignmentsBanner({
    required String teacherUid,
    required String teacherName,
    required String nipGuru,
  }) {
    if (teacherUid.trim().isEmpty) return const SizedBox.shrink();
    return StreamBuilder<List<SubstituteAssignment>>(
      stream: SubstituteTeacherService.streamTodaySubstitutionsForTeacher(
        teacherUid,
      ),
      builder: (
        BuildContext context,
        AsyncSnapshot<List<SubstituteAssignment>> snap,
      ) {
        final List<SubstituteAssignment> items =
            snap.data ?? const <SubstituteAssignment>[];
        if (items.isEmpty) return const SizedBox.shrink();

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Velora3DIconBadge(
                    icon: Icons.swap_horiz_rounded,
                    tone: Velora3DIconTone.info,
                    size: Velora3DIconSize.medium,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Penugasan Guru Pengganti Hari Ini (${items.length})',
                      style: AppTypography.cardTitle(
                        fontSize: 14,
                        color: navyDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...items.map(
                (sub) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${sub.subject} • ${sub.className} (${sub.timeRange})',
                              style: AppTypography.cardTitle(
                                fontSize: 13.5,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                            Text(
                              'Menggantikan ${sub.originalTeacherName} • ${sub.reason}',
                              style: AppTypography.supporting(
                                fontSize: 12,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: navyDark,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        onPressed: _isUpdatingSession
                            ? null
                            : () {
                                TimeOfDay subStart = _startTime;
                                TimeOfDay subEnd = _endTime;
                                final List<String> rangeParts =
                                    sub.timeRange.split('-');
                                if (rangeParts.length >= 2) {
                                  final TimeOfDay? parsedStart =
                                      _parseTimeOfDayString(
                                    rangeParts[0].trim(),
                                  );
                                  final TimeOfDay? parsedEnd =
                                      _parseTimeOfDayString(
                                    rangeParts[1].trim(),
                                  );
                                  if (parsedStart != null) {
                                    subStart = parsedStart;
                                  }
                                  if (parsedEnd != null) {
                                    subEnd = parsedEnd;
                                  }
                                }
                                _toggleClassSession(
                                  teacherName: '$teacherName (Pengganti)',
                                  nipGuru: nipGuru,
                                  teacherMapel: sub.subject,
                                  kelasTerpilih: sub.className,
                                  currentlyOpen: false,
                                  existingActiveSessionId: null,
                                  targetPertemuan: 1,
                                  scheduledHari: sub.dayName,
                                  effectiveStartTime: subStart,
                                  effectiveEndTime: subEnd,
                                );
                              },
                        child: const Text('Buka Sesi'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLiveSessionStudentsCard({
    required List<Map<String, dynamic>> sessionRecords,
    required String teacherMapel,
    required String activeClass,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: greenSuccess.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.people_alt_rounded,
                size: 18,
                color: greenSuccess,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Kehadiran Siswa Live',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: navyDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1F7EE),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${sessionRecords.length} Tercatat',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: greenSuccess,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (sessionRecords.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: bgSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Menunggu siswa melakukan presensi pada sesi aktif ini...',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
            )
          else
            ...sessionRecords.take(8).map((item) {
              return _buildMockupRekapStudentCard(
                item: item,
                teacherMapel: teacherMapel,
                activeClass: activeClass,
              );
            }),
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
              return target == 'semua' || target == 'guru';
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
            const SizedBox(height: 10),
            ...docs.map((doc) {
              final data = doc.data();
              final title = data['title'] ?? 'Pengumuman';
              final message = data['message'] ?? '';
              
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFFEDD5)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.campaign_rounded, color: Color(0xFFF97316), size: 24),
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
                              color: Color(0xFFC2410C),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            message,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF9A3412),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _buildTeacherIdentityCard({
    required String teacherName,
    required String nipGuru,
    required String waliKelas,
    required String teacherMapel,
    required List<String> teacherSubjects,
    required List<String> allTeacherClasses,
    required List<String> teacherClasses,
    required ClassLevelFilter activeClassLevel,
    required ValueChanged<ClassLevelFilter> onClassLevelChanged,
    required String activeClass,
  }) {
    final bool hasMultipleSubjects = teacherSubjects.length > 1;
    final bool showLevelFilter =
        ClassLevelFilterHelper.availableLevels(allTeacherClasses).length > 1;
    final String cleanWali = ClassService.normalizeWaliKelasValue(waliKelas);
    final String waliShortLabel = cleanWali.isNotEmpty
        ? 'Wali Kelas ${ClassLevelFilterHelper.shortClassLabel(cleanWali)}'
        : '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: navyDark.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Stack(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFEAF2FF),
                      border: Border.all(
                        color: brightBlue.withValues(alpha: 0.25),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.co_present_rounded,
                      size: 28,
                      color: brightBlue,
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: brightBlue,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _getDynamicGreeting(),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      teacherName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: navyDark,
                        height: 1.2,
                      ),
                    ),
                    if (nipGuru.trim().isNotEmpty && nipGuru.trim() != '-') ...[
                      const SizedBox(height: 2),
                      Text(
                        'NIP: ${nipGuru.trim()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.clockStatus(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: brightBlue,
                        ),
                      ),
                    ],
                    if (waliShortLabel.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFC7D2FE)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.school_outlined,
                              size: 12.5,
                              color: Color(0xFF1E40AF),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              waliShortLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.subtitle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF1E40AF),
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Baris Filter 1: Mata Pelajaran (Read-only info jika 1 mapel; Dropdown jika >1 mapel)
          if (hasMultipleSubjects)
            _buildFilterCardDropdown(
              label: 'Mata Pelajaran',
              value: teacherMapel,
              items: teacherSubjects,
              onChanged: (val) {
                if (val != null) setState(() => _selectedMapel = val);
              },
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.menu_book_rounded,
                    size: 15,
                    color: brightBlue,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Mata Pelajaran: ',
                    style: AppTypography.supporting(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: AppTypography.inkMuted,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      teacherMapel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.dataValue(
                        fontSize: 13.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (showLevelFilter) ...[
            const SizedBox(height: 10),
            ClassLevelSegmentedFilter(
              classes: allTeacherClasses,
              selectedLevel: activeClassLevel,
              onChanged: onClassLevelChanged,
            ),
          ],
          const SizedBox(height: 8),
          // Baris Filter 2: Semester & Kelas Ampu (Lebar proporsional agar tidak terpotong)
          Row(
            children: [
              Expanded(
                flex: 4,
                child: _buildFilterCardDropdown(
                  label: 'Semester',
                  value: _selectedSemester,
                  items: _semesterList,
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedSemester = val);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 6,
                child: _buildFilterCardDropdown(
                  label: 'Kelas Mengajar',
                  value: teacherClasses.isEmpty
                      ? 'Belum ada jadwal'
                      : activeClass,
                  items: teacherClasses,
                  onChanged: (val) {
                    if (val != null && teacherClasses.contains(val)) {
                      setState(() {
                        _selectedClass = val;
                        _selectedMapel = null;
                      });
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTodayScheduleCard({
    required String teacherUid,
    required String teacherName,
    required String teacherMapel,
    required String activeClass,
    required bool isSessionOpen,
    required bool isWeekendToday,
    required String todayName,
    required Map<String, dynamic>? todayClassSchedule,
    required Map<String, dynamic>? nextClassSchedule,
    required TimeOfDay effectiveStartTime,
    required TimeOfDay effectiveEndTime,
  }) {
    final bool hasScheduleToday = todayClassSchedule != null;
    final String todayRuang = (todayClassSchedule?['ruangan'] ??
            todayClassSchedule?['ruang'] ??
            activeClass)
        .toString()
        .trim();
    final String todayKategoriRaw = (todayClassSchedule?['kategori_jadwal'] ??
            todayClassSchedule?['kategoriJadwal'] ??
            '')
        .toString()
        .trim();
    final String todayCategoryLabel = ScheduleFormatHelper.resolveCategoryLabel(
      kategoriJadwal: todayKategoriRaw,
      ruangan: todayRuang,
    );
    final bool isTodayMapil = todayCategoryLabel == 'Mapel Pilihan';
    final String todayCleanRoom = ScheduleFormatHelper.formatCleanRoomName(
      todayRuang,
      fallbackKelas: activeClass,
    );
    final String nextHari = (nextClassSchedule?['hari'] ?? '').toString().trim();
    final String nextRange = nextClassSchedule != null
        ? _formatScheduleRangeText(nextClassSchedule)
        : '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.event_note_rounded,
                      size: 18,
                      color: navyDark,
                    ),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Jadwal Mengajar Hari Ini',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _openAllTeacherSchedulesPage(
                  teacherUid: teacherUid,
                  teacherName: teacherName,
                  activeClass: activeClass,
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Semua Jadwal',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: brightBlue,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: brightBlue,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!hasScheduleToday)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bgSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.event_busy_rounded,
                      size: 18,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isWeekendToday
                              ? 'Hari libur sekolah (Sabtu/Minggu) • Tidak ada sesi terjadwal'
                              : 'Tidak ada jadwal mengajar untuk $activeClass hari ini.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: navyDark,
                            height: 1.3,
                          ),
                        ),
                        if (nextHari.isNotEmpty && nextRange != '-') ...[
                          const SizedBox(height: 4),
                          Text(
                            'Jadwal berikutnya: $nextHari, $nextRange',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bgSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: brightBlue,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '$todayName, ${_formatHHmm(effectiveStartTime)} - ${_formatHHmm(effectiveEndTime)} WITA',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.tabularNumStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF475569),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isSessionOpen
                              ? const Color(0xFFE1F7EE)
                              : const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 12,
                              color: isSessionOpen ? greenSuccess : brightBlue,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isSessionOpen ? 'Aktif' : 'Terjadwal',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color:
                                    isSessionOpen ? greenSuccess : brightBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.menu_book_rounded,
                          color: brightBlue,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              teacherMapel,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: navyDark,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF2FF),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    activeClass,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: brightBlue,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isTodayMapil
                                        ? const Color(0xFFEEF2FF)
                                        : const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    todayCategoryLabel,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: isTodayMapil
                                          ? const Color(0xFF4338CA)
                                          : const Color(0xFF0F766E),
                                    ),
                                  ),
                                ),
                                Text(
                                  todayCleanRoom,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSessionControlCard({
    required String teacherName,
    required String nipGuru,
    required String teacherMapel,
    required String activeClass,
    required bool isSessionOpen,
    required bool hasScheduleToday,
    required bool isWeekendToday,
    required String? existingActiveSessionId,
    required int pertemuanKe,
    required String todayName,
    required TimeOfDay effectiveStartTime,
    required TimeOfDay effectiveEndTime,
  }) {
    final SecuritySettings secSettings = _securitySettings;
    final bool canInteractSession = isSessionOpen || hasScheduleToday;
    final Color statusBadgeBg = isSessionOpen
        ? const Color(0xFFE1F7EE)
        : hasScheduleToday
            ? const Color(0xFFFEE2E2)
            : const Color(0xFFF1F5F9);
    final Color statusBadgeFg = isSessionOpen
        ? greenSuccess
        : hasScheduleToday
            ? redDanger
            : const Color(0xFF64748B);
    final String statusBadgeLabel = isSessionOpen
        ? 'SESI DIBUKA'
        : hasScheduleToday
            ? 'BELUM DIBUKA'
            : 'TIDAK ADA JADWAL';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSessionOpen
              ? greenSuccess.withValues(alpha: 0.45)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Text(
                  'Kontrol Sesi Presensi',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: navyDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: statusBadgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusBadgeLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusBadgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '$teacherMapel • $activeClass',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: navyDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            canInteractSession
                ? '$todayName • Pertemuan $pertemuanKe • Semester $_selectedSemester'
                : isWeekendToday
                    ? 'Hari libur sekolah (Sabtu/Minggu) • Tidak ada sesi terjadwal'
                    : '$todayName • Tidak ada jadwal hari ini • Semester $_selectedSemester',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: canInteractSession
                      ? () => _pickSessionTime(
                            isStart: true,
                            activeClass: activeClass,
                            currentValue: effectiveStartTime,
                          )
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: bgSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Color(0xFFEAF2FF),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.access_time_rounded,
                            size: 15,
                            color: canInteractSession
                                ? brightBlue
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Waktu Mulai',
                                style: AppTypography.supporting(
                                  fontSize: 10.5,
                                  color: AppTypography.inkMuted,
                                  height: 1.2,
                                ),
                              ),
                              Text(
                                canInteractSession
                                    ? _formatTimeOfDay(effectiveStartTime)
                                    : '--:-- WITA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.clockStatus(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: canInteractSession
                                      ? navyDark
                                      : AppTypography.inkHint,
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
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: canInteractSession
                      ? () => _pickSessionTime(
                            isStart: false,
                            activeClass: activeClass,
                            currentValue: effectiveEndTime,
                          )
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: bgSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Color(0xFFFEE2E2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.timer_off_outlined,
                            size: 15,
                            color: canInteractSession
                                ? redDanger
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Waktu Tutup',
                                style: AppTypography.supporting(
                                  fontSize: 10.5,
                                  color: AppTypography.inkMuted,
                                  height: 1.2,
                                ),
                              ),
                              Text(
                                canInteractSession
                                    ? _formatTimeOfDay(effectiveEndTime)
                                    : '--:-- WITA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.clockStatus(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: canInteractSession
                                      ? navyDark
                                      : AppTypography.inkHint,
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
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF).withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: brightBlue.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: navyDark,
                  size: 17,
                ),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(
                      'SMA Negeri 2 Tondano • Radius ${secSettings.schoolRadiusMeters.round()} m (Akurasi <= ${secSettings.maxGpsAccuracyMeters.round()} m)',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.clockStatus(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppTypography.inkSecondary,
                        height: 1.3,
                      ),
                    ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isSessionOpen ? redDanger : navyDark,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFCBD5E1),
                disabledForegroundColor: const Color(0xFF64748B),
                minimumSize: const Size(0, 46),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: (_isUpdatingSession || !canInteractSession)
                  ? null
                  : () => _toggleClassSession(
                        teacherName: teacherName,
                        nipGuru: nipGuru,
                        teacherMapel: teacherMapel,
                        kelasTerpilih: activeClass,
                        currentlyOpen: isSessionOpen,
                        existingActiveSessionId: existingActiveSessionId,
                        targetPertemuan: pertemuanKe,
                        scheduledHari: todayName,
                        effectiveStartTime: effectiveStartTime,
                        effectiveEndTime: effectiveEndTime,
                      ),
              icon: _isUpdatingSession
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.2,
                      ),
                    )
                  : Icon(
                      isSessionOpen
                          ? Icons.stop_circle_rounded
                          : hasScheduleToday
                              ? Icons.play_circle_fill_rounded
                              : Icons.lock_clock_rounded,
                      size: 20,
                    ),
              label: Text(
                isSessionOpen ? 'TUTUP SESI' : 'BUKA SESI',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: navyDark,
                backgroundColor: const Color(0xFFF8FAFC),
                side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: (activeClass.trim().isEmpty ||
                      activeClass.trim() == '-' ||
                      activeClass.toLowerCase().contains('belum ada jadwal'))
                  ? null
                  : () {
                final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
                final bool hasLiveSession = isSessionOpen &&
                    existingActiveSessionId != null &&
                    existingActiveSessionId.trim().isNotEmpty;
                final String targetSessionId = hasLiveSession
                    ? existingActiveSessionId.trim()
                    : EmergencyQrService.buildOfflineSessionId(
                        kelas: activeClass,
                        mataPelajaran: teacherMapel,
                      );
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TeacherEmergencyQrScreen(
                      sessionId: targetSessionId,
                      kelas: activeClass,
                      mataPelajaran: teacherMapel,
                      guruUid: uid,
                      guruNama: teacherName,
                      isSessionOnline: hasLiveSession,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.qr_code_2_rounded, size: 19),
              label: Text(
                'QR Presensi Darurat (Online / Offline)',
                style: AppTypography.button(
                  fontSize: 13,
                  color: navyDark,
                ),
              ),
            ),
          ),
          if (!isSessionOpen && !hasScheduleToday) ...[
            const SizedBox(height: 8),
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
                    'Tombol presensi hanya aktif saat terdapat jadwal mengajar hari ini.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentTeacherActivitiesCard({
    required List<Map<String, dynamic>> sessionRecords,
    required String teacherMapel,
    required String activeClass,
    required User? currentUser,
    required bool isSessionOpen,
    required TimeOfDay effectiveStartTime,
  }) {
    final List<Map<String, dynamic>> activities = [];

    // 1. Jika sesi sedang dibuka, tampilkan aktivitas sesi aktif
    if (isSessionOpen) {
      activities.add({
        'title': 'Sesi presensi dibuka ($activeClass)',
        'subtitle':
            '${_formatDateIndonesia(DateTime.now())} • ${_formatTimeOfDay(effectiveStartTime)}',
        'badge': 'Aktif',
        'badgeColor': brightBlue,
        'badgeBg': const Color(0xFFEAF2FF),
        'icon': Icons.fact_check_rounded,
      });
    }

    // 2. Masukkan aktivitas presensi siswa nyata dari Firestore
    for (final rec in sessionRecords.take(3)) {
      final String nama = (rec['nama'] ?? 'Siswa').toString();
      final String status =
          _normalizeStatusDisplay((rec['status'] ?? 'Hadir').toString());
      activities.add({
        'title': status == 'Izin' || status == 'Sakit'
            ? '$nama tercatat $status'
            : '$nama melakukan presensi',
        'subtitle': (rec['waktuFull'] ?? '-').toString(),
        'badge': status,
        'badgeColor': status == 'Hadir'
            ? greenSuccess
            : status == 'Alpa'
                ? redDanger
                : status == 'Izin'
                    ? brightBlue
                    : orangeWarning,
        'badgeBg': status == 'Hadir'
            ? const Color(0xFFE1F7EE)
            : status == 'Alpa'
                ? const Color(0xFFFEE2E2)
                : status == 'Izin'
                    ? const Color(0xFFEAF2FF)
                    : const Color(0xFFFFFBEB),
        'icon': Icons.how_to_reg_rounded,
      });
    }

    // 3. Tambahkan aktivitas masuk nyata Guru dari metadata FirebaseAuth
    if (currentUser != null) {
      activities.add({
        'title': 'Masuk ke sistem',
        'subtitle': _formatDateTimeWita(currentUser.metadata.lastSignInTime),
        'badge': 'Berhasil',
        'badgeColor': greenSuccess,
        'badgeBg': const Color(0xFFE1F7EE),
        'icon': Icons.person_pin_rounded,
      });
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Aktivitas Terbaru',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: navyDark,
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _currentIndex = 1),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Lihat Semua',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: brightBlue,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: brightBlue,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...activities.take(3).map((act) {
            final IconData safeIcon = act['icon'] is IconData
                ? act['icon'] as IconData
                : Icons.info_outline_rounded;
            final Color safeBadgeBg = act['badgeBg'] is Color
                ? act['badgeBg'] as Color
                : const Color(0xFFEAF2FF);
            final Color safeBadgeColor = act['badgeColor'] is Color
                ? act['badgeColor'] as Color
                : brightBlue;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: const Color(0xFFEAF2FF),
                    child: Icon(
                      safeIcon,
                      color: brightBlue,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (act['title'] ?? '-').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: navyDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (act['subtitle'] ?? '-').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: safeBadgeBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      (act['badge'] ?? '-').toString(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: safeBadgeColor,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ==================== TAB 1: REKAP KELAS & PEMANTAUAN WALI KELAS ====================
  Widget _buildRekapModeSwitcher({required String waliKelas}) {
    final String shortWali = ClassLevelFilterHelper.shortClassLabel(waliKelas);

    Widget buildTab({
      required String label,
      required IconData icon,
      required bool isSelected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: isSelected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
              boxShadow: isSelected
                  ? const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x140F172A),
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 14.5,
                    color: isSelected ? navyDark : AppTypography.inkMuted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    maxLines: 1,
                    style: AppTypography.subtitle(
                      fontSize: 12,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected ? navyDark : AppTypography.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      child: Container(
        height: 36,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            buildTab(
              label: 'Kelas Mengajar',
              icon: Icons.assignment_outlined,
              isSelected: !_isViewingWaliKelasTab,
              onTap: () {
                if (!_isViewingWaliKelasTab) return;
                setState(() => _isViewingWaliKelasTab = false);
              },
            ),
            buildTab(
              label: 'Kelas Perwalian ($shortWali)',
              icon: Icons.school_outlined,
              isSelected: _isViewingWaliKelasTab,
              onTap: () {
                if (_isViewingWaliKelasTab) return;
                setState(() => _isViewingWaliKelasTab = true);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRekapKelasView({
    required String teacherName,
    required String teacherMapel,
    required List<String> allTeacherClasses,
    required List<String> teacherClasses,
    required ClassLevelFilter activeClassLevel,
    required ValueChanged<ClassLevelFilter> onClassLevelChanged,
    required String activeClass,
    required String waliKelas,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allStudentDocs,
    required Map<String, DateTime?> inactiveSinceByKey,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> dailyLeaveDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allSessionDocs,
  }) {
    final String cleanWali = ClassService.normalizeWaliKelasValue(waliKelas);
    final bool hasWaliRole = cleanWali.isNotEmpty;
    final bool showWaliMonitoring = hasWaliRole && _isViewingWaliKelasTab;

    Widget buildBody() {
      if (showWaliMonitoring) {
        return _buildWaliKelasMonitoringView(
          waliKelas: cleanWali,
          allStudentDocs: allStudentDocs,
        );
      }

      return _buildTeachingRekapContent(
        teacherName: teacherName,
        teacherMapel: teacherMapel,
        allTeacherClasses: allTeacherClasses,
        teacherClasses: teacherClasses,
        activeClassLevel: activeClassLevel,
        onClassLevelChanged: onClassLevelChanged,
        activeClass: activeClass,
        inactiveSinceByKey: inactiveSinceByKey,
        dailyLeaveDocs: dailyLeaveDocs,
        allSessionDocs: allSessionDocs,
      );
    }

    if (!hasWaliRole) {
      return ResponsivePageContainer(
        type: ResponsivePageWidth.wide,
        child: buildBody(),
      );
    }

    return ResponsivePageContainer(
      type: ResponsivePageWidth.wide,
      child: Column(
        children: [
          _buildRekapModeSwitcher(waliKelas: cleanWali),
          Expanded(child: buildBody()),
        ],
      ),
    );
  }

  Widget _buildWaliKelasMonitoringView({
    required String waliKelas,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allStudentDocs,
  }) {
    final String targetNormClass = _normalizeClassName(waliKelas);

    // Kumpulkan seluruh siswa Aktif pada kelas perwalian ini
    final List<({String uid, String nama, String nisn})> activeHomeroomStudents =
        <({String uid, String nama, String nisn})>[];
    final Map<String, String> uidByAltUid = <String, String>{};
    final Map<String, String> uidByNisn = <String, String>{};

    for (final doc in allStudentDocs) {
      final Map<String, dynamic> uData = doc.data();
      final String rawStatus =
          (uData['status_akun'] ?? uData['status'] ?? 'Aktif')
              .toString()
              .trim()
              .toLowerCase();
      if (rawStatus == 'lulus' ||
          rawStatus == 'nonaktif' ||
          rawStatus == 'non-aktif' ||
          rawStatus == 'tidak aktif') {
        continue;
      }
      final String sClass = _normalizeClassName(
        (uData['kelas'] ?? uData['className'] ?? uData['class'] ?? '')
            .toString(),
      );
      if (sClass != targetNormClass || targetNormClass.isEmpty) continue;

      final String nama =
          (uData['nama_lengkap'] ?? uData['nama'] ?? 'Siswa').toString().trim();
      final String nisn =
          (uData['nisn_nip'] ?? uData['nis_nip'] ?? uData['nisn'] ?? '-')
              .toString()
              .trim();
      final String uid = doc.id;
      activeHomeroomStudents.add((
        uid: uid,
        nama: nama.isNotEmpty ? nama : 'Siswa',
        nisn: nisn.isNotEmpty ? nisn : '-',
      ));
      uidByAltUid[uid] = uid;
      final String altUid = (uData['uid'] ?? '').toString().trim();
      if (altUid.isNotEmpty) uidByAltUid[altUid] = uid;
      if (nisn.isNotEmpty && nisn != '-') {
        uidByNisn[nisn] = uid;
      }
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _attendanceRecordsStream,
      builder: (context, attSnap) {
        if (attSnap.connectionState == ConnectionState.waiting &&
            !attSnap.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: navyDark),
          );
        }

        // Agregasi kehadiran lintas mata pelajaran per siswa kelas perwalian
        final Map<String, List<Map<String, dynamic>>> recordsByUid =
            <String, List<Map<String, dynamic>>>{
          for (final s in activeHomeroomStudents) s.uid: <Map<String, dynamic>>[],
        };

        final List<QueryDocumentSnapshot<Map<String, dynamic>>> attDocs =
            attSnap.data?.docs ?? const [];
        for (final doc in attDocs) {
          final Map<String, dynamic> raw = doc.data();
          final String recUid =
              (raw['siswa_id'] ?? raw['userId'] ?? raw['uid'] ?? '')
                  .toString()
                  .trim();
          final String recNisn =
              (raw['nisn'] ?? raw['nisn_nip'] ?? raw['nis_nip'] ?? '')
                  .toString()
                  .trim();

          final String? matchedUid = uidByAltUid[recUid] ??
              (recNisn.isNotEmpty ? uidByNisn[recNisn] : null);
          if (matchedUid == null || !recordsByUid.containsKey(matchedUid)) {
            continue;
          }

          final String status = _normalizeStatusDisplay(
            (raw['status'] ?? raw['jenis'] ?? 'Hadir').toString(),
          );
          final String mapel = (raw['mataPelajaran'] ??
                  raw['mata_pelajaran'] ??
                  raw['mapel'] ??
                  (raw['pengajuan_harian'] == true
                      ? 'Izin Harian'
                      : 'Mata Pelajaran'))
              .toString()
              .trim();
          final dynamic ts =
              raw['waktu_absen'] ?? raw['waktuPresensi'] ?? raw['createdAt'];
          final DateTime sortTime = ts is Timestamp
              ? ts.toDate()
              : (ts is DateTime ? ts : DateTime.fromMillisecondsSinceEpoch(0));

          recordsByUid[matchedUid]!.add(<String, dynamic>{
            'status': status,
            'mapel': mapel.isNotEmpty ? mapel : 'Mata Pelajaran',
            'sortTime': sortTime,
            'tanggalLabel': (raw['tanggalLabel'] ?? '').toString().trim(),
            'catatan':
                (raw['alasan'] ?? raw['catatan_guru'] ?? '').toString().trim(),
          });
        }

        int totalHadirAll = 0;
        int totalAlpaAll = 0;
        int warningCount = 0;
        int safeCount = 0;
        int noDataCount = 0;
        double sumPctWithData = 0.0;
        int studentsWithData = 0;

        final List<Map<String, dynamic>> studentSummaries =
            <Map<String, dynamic>>[];

        for (final s in activeHomeroomStudents) {
          final List<Map<String, dynamic>> recs =
              recordsByUid[s.uid] ?? const <Map<String, dynamic>>[];
          recs.sort((a, b) {
            final DateTime dtA = a['sortTime'] as DateTime;
            final DateTime dtB = b['sortTime'] as DateTime;
            return dtB.compareTo(dtA);
          });

          int h = 0;
          int iz = 0;
          int sk = 0;
          int al = 0;
          for (final r in recs) {
            final String st = (r['status'] ?? '').toString().toLowerCase();
            if (st == 'hadir') {
              h++;
            } else if (st == 'izin') {
              iz++;
            } else if (st == 'sakit') {
              sk++;
            } else if (st == 'alpa' || st == 'alpha') {
              al++;
            }
          }

          final int total = recs.length;
          final double pct = total > 0 ? _safePercentage(h, total) : -1.0;
          final bool isWarning = total > 0 && pct < 75.0;

          totalHadirAll += h;
          totalAlpaAll += al;
          if (total == 0) {
            noDataCount++;
          } else {
            studentsWithData++;
            sumPctWithData += pct;
            if (isWarning) {
              warningCount++;
            } else {
              safeCount++;
            }
          }

          studentSummaries.add(<String, dynamic>{
            'uid': s.uid,
            'nama': s.nama,
            'nisn': s.nisn,
            'hadir': h,
            'izin': iz,
            'sakit': sk,
            'alpa': al,
            'total': total,
            'pct': pct,
            'isWarning': isWarning,
            'records': recs,
          });
        }

        // Prioritaskan siswa dengan peringatan dini (< 75%) di bagian paling atas
        studentSummaries.sort((a, b) {
          final bool aWarn = a['isWarning'] == true;
          final bool bWarn = b['isWarning'] == true;
          if (aWarn != bWarn) return aWarn ? -1 : 1;
          if (aWarn && bWarn) {
            final int pctCmp =
                (a['pct'] as double).compareTo(b['pct'] as double);
            if (pctCmp != 0) return pctCmp;
          }
          return (a['nama'] as String)
              .toLowerCase()
              .compareTo((b['nama'] as String).toLowerCase());
        });

        final double avgClassPct =
            studentsWithData > 0 ? (sumPctWithData / studentsWithData) : 0.0;

        final String query = _waliSearchQuery.trim().toLowerCase();
        final List<Map<String, dynamic>> filtered = studentSummaries.where((s) {
          final int total = s['total'] as int;
          final bool isWarn = s['isWarning'] == true;
          if (_selectedWaliFilter == 'Peringatan' && !isWarn) return false;
          if (_selectedWaliFilter == 'Aman' && (total == 0 || isWarn)) {
            return false;
          }
          if (_selectedWaliFilter == 'Belum' && total > 0) return false;

          if (query.isEmpty) return true;
          final String nama = (s['nama'] as String).toLowerCase();
          final String nisn = (s['nisn'] as String).toLowerCase();
          return nama.contains(query) || nisn.contains(query);
        }).toList();

        Widget buildMetricTile({
          required String label,
          required String value,
          required Color bg,
          required Color border,
          required Color valueColor,
        }) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: AppTypography.clockStatus(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: valueColor,
                      letterSpacing: -0.3,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.subtitle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: valueColor.withValues(alpha: 0.9),
                    height: 1.15,
                  ),
                ),
              ],
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. HEADER MODE PANTAU KELAS PERWALIAN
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
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(
                            Icons.school_outlined,
                            size: 20,
                            color: Color(0xFF1E40AF),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Kelas Perwalian • $waliKelas',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.primaryInfo(
                                  fontSize: 14.5,
                                  color: navyDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Lintas mata pelajaran • ${activeHomeroomStudents.length} siswa aktif',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.clockStatus(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Text(
                            'Mode Pantau',
                            style: AppTypography.subtitle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppTypography.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (ResponsiveLayout.isDesktop(context))
                      Row(
                        children: [
                          Expanded(
                            child: DesktopKpiCard(
                              label: 'Rata-rata Kelas',
                              value: studentsWithData > 0
                                  ? '${avgClassPct.toStringAsFixed(1)}%'
                                  : '—',
                              icon: Icons.analytics_outlined,
                              iconColor: navyDark,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DesktopKpiCard(
                              label: 'EWS <75%',
                              value: '$warningCount',
                              icon: Icons.warning_amber_rounded,
                              iconColor:
                                  warningCount > 0 ? redDanger : greenSuccess,
                              valueColor:
                                  warningCount > 0 ? redDanger : greenSuccess,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DesktopKpiCard(
                              label: 'Total Hadir',
                              value: '$totalHadirAll',
                              icon: Icons.check_circle_outline_rounded,
                              iconColor: const Color(0xFF15803D),
                              valueColor: const Color(0xFF15803D),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DesktopKpiCard(
                              label: 'Total Alpa',
                              value: '$totalAlpaAll',
                              icon: Icons.cancel_outlined,
                              iconColor: redDanger,
                              valueColor: redDanger,
                            ),
                          ),
                        ],
                      )
                    else
                      ResponsiveFourCardGrid(
                      spacing: 8,
                      children: [
                        buildMetricTile(
                          label: 'Rata-rata',
                          value: studentsWithData > 0
                              ? '${avgClassPct.toStringAsFixed(1)}%'
                              : '—',
                          bg: const Color(0xFFF8FAFC),
                          border: const Color(0xFFE2E8F0),
                          valueColor: navyDark,
                        ),
                        buildMetricTile(
                          label: 'EWS <75%',
                          value: '$warningCount',
                          bg: warningCount > 0
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFF0FDF4),
                          border: warningCount > 0
                              ? const Color(0xFFFECACA)
                              : const Color(0xFFBBF7D0),
                          valueColor:
                              warningCount > 0 ? redDanger : greenSuccess,
                        ),
                        buildMetricTile(
                          label: 'Total Hadir',
                          value: '$totalHadirAll',
                          bg: const Color(0xFFF0FDF4),
                          border: const Color(0xFFDCFCE7),
                          valueColor: const Color(0xFF15803D),
                        ),
                        buildMetricTile(
                          label: 'Total Alpa',
                          value: '$totalAlpaAll',
                          bg: const Color(0xFFFEF2F2),
                          border: const Color(0xFFFEE2E2),
                          valueColor: redDanger,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. PENCARIAN & FILTER EWS
              TextField(
                controller: _waliSearchController,
                focusNode: _waliSearchFocusNode,
                textInputAction: TextInputAction.search,
                onChanged: (val) => setState(() => _waliSearchQuery = val),
                onSubmitted: (_) => _waliSearchFocusNode.unfocus(),
                style: AppTypography.body(fontSize: 13.5, color: navyDark),
                decoration: InputDecoration(
                  hintText: 'Cari nama atau NISN siswa perwalian...',
                  hintStyle: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkHint,
                  ),
                  prefixIcon: IconButton(
                    tooltip: 'Fokus pencarian',
                    onPressed: () => _waliSearchFocusNode.requestFocus(),
                    icon: const Icon(
                      Icons.search_rounded,
                      color: AppTypography.inkMuted,
                      size: 19,
                    ),
                  ),
                  suffixIcon: _waliSearchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Hapus pencarian',
                                      onPressed: () {
                            _waliSearchController.clear();
                            setState(() => _waliSearchQuery = '');
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppTypography.inkMuted,
                            size: 18,
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: brightBlue,
                      width: 1.3,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <(String key, String label)>[
                    ('Semua', 'Semua (${studentSummaries.length})'),
                    ('Peringatan', 'Peringatan <75% ($warningCount)'),
                    ('Aman', 'Aman ≥75% ($safeCount)'),
                    ('Belum', 'Belum Ada Data ($noDataCount)'),
                  ].map((item) {
                    final bool isSelected = _selectedWaliFilter == item.$1;
                    final bool isWarnChip =
                        item.$1 == 'Peringatan' && warningCount > 0;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(item.$2),
                        selected: isSelected,
                        showCheckmark: false,
                        onSelected: (_) =>
                            setState(() => _selectedWaliFilter = item.$1),
                        selectedColor: isWarnChip ? redDanger : navyDark,
                        backgroundColor: Colors.white,
                        labelStyle: AppTypography.clockStatus(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : (isWarnChip ? redDanger : navyDark),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: isSelected
                                ? (isWarnChip ? redDanger : navyDark)
                                : (isWarnChip
                                    ? const Color(0xFFFECACA)
                                    : const Color(0xFFE2E8F0)),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),

              // 3. DAFTAR SISWA PERWALIAN (Clean List)
              if (activeHomeroomStudents.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.people_outline_rounded,
                        size: 36,
                        color: AppTypography.inkHint,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Belum ada siswa aktif terdaftar di $waliKelas.',
                        textAlign: TextAlign.center,
                        style: AppTypography.supporting(fontSize: 13),
                      ),
                    ],
                  ),
                )
              else if (filtered.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Tidak ada siswa yang sesuai dengan filter atau pencarian.',
                        textAlign: TextAlign.center,
                        style: AppTypography.supporting(fontSize: 12.5),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: navyDark,
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                                  onPressed: () {
                          _waliSearchController.clear();
                          _waliSearchFocusNode.unfocus();
                          setState(() {
                            _waliSearchQuery = '';
                            _selectedWaliFilter = 'Semua';
                          });
                        },
                        icon: const Icon(Icons.restart_alt_rounded, size: 16),
                        label: Text(
                          'Reset Filter',
                          style: AppTypography.button(
                            fontSize: 12.5,
                            color: navyDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (ResponsiveLayout.isDesktop(context))
                DesktopDataTableCard(
                  columns: const <DesktopTableColumn>[
                    DesktopTableColumn(label: 'Nama Siswa', flex: 28),
                    DesktopTableColumn(label: 'NISN', flex: 16),
                    DesktopTableColumn(label: 'Kehadiran', flex: 12),
                    DesktopTableColumn(label: 'H / I / S / A', flex: 20),
                    DesktopTableColumn(label: 'Status EWS', flex: 14),
                    DesktopTableColumn(
                      label: 'Aksi',
                      fixedWidth: 84,
                      alignment: Alignment.centerRight,
                    ),
                  ],
                  rows: filtered.map((Map<String, dynamic> st) {
                    final String nama = st['nama'] as String;
                    final String nisn = st['nisn'] as String;
                    final int h = st['hadir'] as int;
                    final int iz = st['izin'] as int;
                    final int sk = st['sakit'] as int;
                    final int al = st['alpa'] as int;
                    final int total = st['total'] as int;
                    final double pct = st['pct'] as double;
                    final bool isWarn = st['isWarning'] == true;
                    final String pctLabel =
                        total > 0 ? '${pct.toStringAsFixed(0)}%' : '—';
                    final DesktopStatusDot ewsDot = total == 0
                        ? DesktopStatusDot.inactive(label: 'Belum Ada Sesi')
                        : isWarn
                            ? const DesktopStatusDot(
                                label: 'Rawan (<75%)',
                                color: Color(0xFFEF4444),
                                textColor: Color(0xFF991B1B),
                              )
                            : pct < 85.0
                                ? const DesktopStatusDot(
                                    label: 'Waspada',
                                    color: Color(0xFFF59E0B),
                                    textColor: Color(0xFF92400E),
                                  )
                                : DesktopStatusDot.active(label: 'Aman');

                    return DesktopTableRowData(
                      onTap: () => _showWaliStudentBreakdownSheet(
                        waliKelas: waliKelas,
                        student: st,
                      ),
                      cells: <Widget>[
                        Text(
                          nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.dataValue(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        Text(
                          nisn,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.dataValue(
                            fontSize: 12.5,
                            color: AppTypography.inkSecondary,
                          ),
                        ),
                        Text(
                          pctLabel,
                          style: AppTypography.dataValue(
                            fontSize: 13,
                            color: isWarn ? redDanger : navyDark,
                          ),
                        ),
                        Text(
                          '${h}H • ${iz}I • ${sk}S • ${al}A',
                          style: AppTypography.supporting(
                            fontSize: 12.5,
                            color: AppTypography.inkSecondary,
                          ),
                        ),
                        ewsDot,
                        DesktopGhostAction(
                          label: 'Detail',
                          onPressed: () => _showWaliStudentBreakdownSheet(
                            waliKelas: waliKelas,
                            student: st,
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                )
              else
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: List<Widget>.generate(filtered.length, (int i) {
                      final Map<String, dynamic> st = filtered[i];
                      final String nama = st['nama'] as String;
                      final String nisn = st['nisn'] as String;
                      final int h = st['hadir'] as int;
                      final int iz = st['izin'] as int;
                      final int sk = st['sakit'] as int;
                      final int al = st['alpa'] as int;
                      final int total = st['total'] as int;
                      final double pct = st['pct'] as double;
                      final bool isWarn = st['isWarning'] == true;
                      final String pctLabel =
                          total > 0 ? '${pct.toStringAsFixed(0)}%' : '—';
                      final Color pctColor = total == 0
                          ? AppTypography.inkMuted
                          : (isWarn
                              ? redDanger
                              : (pct < 85.0
                                  ? orangeWarning
                                  : const Color(0xFF15803D)));
                      final String initial = nama.trim().isNotEmpty
                          ? nama.trim()[0].toUpperCase()
                          : 'S';

                      return Column(
                        children: [
                          if (i > 0)
                            const Divider(
                              height: 1,
                              thickness: 0.8,
                              color: Color(0xFFF1F5F9),
                            ),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => _showWaliStudentBreakdownSheet(
                                waliKelas: waliKelas,
                                student: st,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isWarn
                                            ? const Color(0xFFFEF2F2)
                                            : const Color(0xFFEAF2FF),
                                        border: Border.all(
                                          color: isWarn
                                              ? const Color(0xFFFECACA)
                                              : const Color(0xFFBFDBFE),
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          initial,
                                          style: AppTypography.primaryInfo(
                                            fontSize: 14,
                                            color: isWarn
                                                ? redDanger
                                                : brightBlue,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            nama,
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
                                            'NISN $nisn • H $h • I $iz • S $sk • A $al',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.clockStatus(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w400,
                                              color: AppTypography.inkMuted,
                                              height: 1.25,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          pctLabel,
                                          style: AppTypography.clockStatus(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: pctColor,
                                          ),
                                        ),
                                        if (isWarn) ...[
                                          const SizedBox(height: 2),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEF2F2),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                color: const Color(0xFFFECACA),
                                              ),
                                            ),
                                            child: Text(
                                              'Peringatan',
                                              style: AppTypography.subtitle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: redDanger,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: AppTypography.inkHint,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _showWaliStudentBreakdownSheet({
    required String waliKelas,
    required Map<String, dynamic> student,
  }) {
    final String nama = (student['nama'] ?? 'Siswa').toString();
    final String nisn = (student['nisn'] ?? '-').toString();
    final int total = (student['total'] as int?) ?? 0;
    final double pct = (student['pct'] as double?) ?? -1.0;
    final bool isWarn = student['isWarning'] == true;
    final List<Map<String, dynamic>> recs =
        (student['records'] as List<Map<String, dynamic>>?) ??
            const <Map<String, dynamic>>[];

    // Ringkasan per mata pelajaran (lintas guru)
    final Map<String, ({int hadir, int total})> bySubject =
        <String, ({int hadir, int total})>{};
    for (final r in recs) {
      final String m = (r['mapel'] ?? 'Mata Pelajaran').toString();
      final bool isHadir =
          (r['status'] ?? '').toString().toLowerCase() == 'hadir';
      final ({int hadir, int total}) prev =
          bySubject[m] ?? (hadir: 0, total: 0);
      bySubject[m] = (
        hadir: prev.hadir + (isHadir ? 1 : 0),
        total: prev.total + 1,
      );
    }
    final List<MapEntry<String, ({int hadir, int total})>> subjectEntries =
        bySubject.entries.toList()
          ..sort(
            (a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()),
          );

    showVeloraAdaptiveModal<void>(
      context: context,
      maxWidth: 520,
      maxHeightFactor: 0.82,
      builder: (BuildContext ctx) {
        return ColoredBox(
          color: Colors.white,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const VeloraModalDragHandle(
                    mobileMargin: EdgeInsets.only(bottom: 10),
                    desktopTopSpacing: 6,
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nama,
                              style: AppTypography.primaryInfo(
                                fontSize: 16,
                                color: navyDark,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'NISN $nisn • $waliKelas',
                              style: AppTypography.clockStatus(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isWarn
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isWarn
                                ? const Color(0xFFFECACA)
                                : const Color(0xFFBBF7D0),
                          ),
                        ),
                        child: Text(
                          total > 0 ? '${pct.toStringAsFixed(1)}%' : 'Belum ada data',
                          style: AppTypography.clockStatus(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isWarn ? redDanger : const Color(0xFF15803D),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'RINGKASAN LINTAS MATA PELAJARAN (MODE PANTAU)',
                    style: AppTypography.groupLabel(fontSize: 10.5),
                  ),
                  const SizedBox(height: 8),
                  if (subjectEntries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Belum ada catatan kehadiran siswa ini di mata pelajaran mana pun.',
                        style: AppTypography.supporting(fontSize: 12.5),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: subjectEntries.length,
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          thickness: 0.8,
                          color: Color(0xFFF1F5F9),
                        ),
                        itemBuilder: (_, int idx) {
                          final entry = subjectEntries[idx];
                          final double sPct = _safePercentage(
                            entry.value.hadir,
                            entry.value.total,
                          );
                          final bool sWarn = sPct < 75.0;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: navyDark,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${entry.value.hadir}/${entry.value.total}',
                                  style: AppTypography.clockStatus(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 44,
                                  child: Text(
                                    '${sPct.round()}%',
                                    textAlign: TextAlign.right,
                                    style: AppTypography.clockStatus(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: sWarn
                                          ? redDanger
                                          : const Color(0xFF15803D),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFF1F5F9),
                        foregroundColor: navyDark,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(
                        'Tutup',
                        style: AppTypography.button(
                          fontSize: 13.5,
                          color: navyDark,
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

  Widget _buildTeachingRekapContent({
    required String teacherName,
    required String teacherMapel,
    required List<String> allTeacherClasses,
    required List<String> teacherClasses,
    required ClassLevelFilter activeClassLevel,
    required ValueChanged<ClassLevelFilter> onClassLevelChanged,
    required String activeClass,
    required Map<String, DateTime?> inactiveSinceByKey,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> dailyLeaveDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allSessionDocs,
  }) {
    final String selectedDateKey = _formatDateKey(_selectedRekapDate);
    final String activeNormClass = _normalizeClassName(activeClass);
    final String activeMapelLower = teacherMapel.trim().toLowerCase();

    // Cari dokumen sesi yang cocok untuk kelas, mapel, dan pertemuan/tanggal terpilih
    String sessionDocId = _sessionDocIdForClass(activeClass);
    for (final sDoc in allSessionDocs) {
      final Map<String, dynamic> sData = sDoc.data();
      final String sClass =
          _normalizeClassName((sData['kelas'] ?? '').toString());
      if (sClass != activeNormClass || activeNormClass.isEmpty) continue;

      final String sMapel = (sData['mataPelajaran'] ??
              sData['mapel'] ??
              sData['mata_pelajaran'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (sMapel.isNotEmpty &&
          activeMapelLower.isNotEmpty &&
          sMapel != activeMapelLower) {
        continue;
      }

      final int sPertemuan = _parseSafeInt(
        sData['pertemuanKe'] ?? sData['pertemuan_ke'],
        fallback: -1,
      );
      final String sDateKey = (sData['tanggalKey'] ?? '').toString().trim();
      if (sPertemuan == _selectedPertemuan) {
        sessionDocId = sDoc.id;
        if (sDateKey == selectedDateKey) break;
      }
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _presensiStreamFor(sessionDocId),
      builder: (context, subSnapshot) {
        final Map<String, Map<String, dynamic>> mergedByNisn = {};

        if (subSnapshot.hasData && subSnapshot.data!.docs.isNotEmpty) {
          for (final doc in subSnapshot.data!.docs) {
            final Map<String, dynamic> raw = doc.data();
            final String nisn = (raw['nisn_nip'] ??
                    raw['nis_nip'] ??
                    raw['nisn'] ??
                    doc.id)
                .toString();
            final String studentUid =
                (raw['uid'] ?? raw['siswa_id'] ?? doc.id).toString().trim();
            final bool keepRecord = _shouldPreserveHistoricalRecord(
              docId: studentUid,
              nisn: nisn,
              waktuAbsen: raw['waktu_absen'],
              inactiveSinceByKey: inactiveSinceByKey,
            );
            if (!keepRecord) continue;

            final Map<String, dynamic>? override = _localRekapOverrides[
                _buildOverrideKey(
                  activeClass: activeClass,
                  teacherMapel: teacherMapel,
                  dateKey: selectedDateKey,
                  pertemuan: _selectedPertemuan,
                  nisn: nisn,
                )];
            final int pct = _parseSafeInt(
              override?['persentase'] ?? raw['persentase'],
              fallback: 100,
            );
            final bool isLateRec = raw['is_late'] == true ||
                raw['isLate'] == true ||
                raw['terlambat'] == true ||
                (raw['status'] ?? '').toString().trim().toLowerCase() ==
                    'terlambat';
            final int lateMinutes = raw['terlambat_menit'] is num
                ? (raw['terlambat_menit'] as num).toInt()
                : 0;
            mergedByNisn[nisn] = {
              'docId': doc.id,
              'uid': studentUid,
              'nama': (raw['nama_lengkap'] ??
                      raw['nama'] ??
                      'Siswa SMA Negeri 2 Tondano')
                  .toString(),
              'nisn': nisn,
              'kelas': (raw['kelas'] ?? activeClass).toString(),
              'status': _normalizeStatusDisplay(
                (override?['status'] ?? raw['status'] ?? 'Hadir').toString(),
              ),
              'is_late': isLateRec,
              'terlambat': isLateRec,
              'terlambat_menit': lateMinutes,
              'waktu': (override?['waktu'] ??
                      _formatTimestamp(raw['waktu_absen']))
                  .toString(),
              'jarak': (raw['jarak_meter'] ?? '-').toString(),
              'persentase': pct,
              'catatan': (override?['catatan'] ??
                      raw['catatan_guru'] ??
                      raw['alasan'] ??
                      '')
                  .toString(),
            };
          }
        }

        // Sinkronisasi otomatis pengajuan Izin/Sakit harian/mapel cocok pada tanggal terpilih
        for (final leaveDoc in dailyLeaveDocs) {
          final Map<String, dynamic> lData = leaveDoc.data();
          final String verifLower = (lData['status_verifikasi'] ??
                  lData['statusVerifikasi'] ??
                  lData['status_pengajuan'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
          if (verifLower == 'ditolak') continue;
          if (_extractLeaveDateKey(lData) != selectedDateKey) continue;
          final String lClass = _normalizeClassName(
            (lData['kelas'] ?? lData['kelasNormalized'] ?? '').toString(),
          );
          if (lClass != activeNormClass) continue;
          final bool isFullDayLeave = lData['pengajuan_harian'] != false;
          if (!isFullDayLeave) {
            final String leaveMapel = (lData['mataPelajaran'] ??
                    lData['mata_pelajaran'] ??
                    lData['mapel'] ??
                    '')
                .toString()
                .trim()
                .toLowerCase();
            if (leaveMapel.isNotEmpty &&
                leaveMapel != teacherMapel.trim().toLowerCase()) {
              continue;
            }
          }

          final String studentUid =
              (lData['userId'] ?? lData['siswa_id'] ?? leaveDoc.id)
                  .toString()
                  .trim();
          final String nisn = (lData['nisn'] ??
                  lData['nisn_nip'] ??
                  lData['nis_nip'] ??
                  studentUid)
              .toString()
              .trim();
          final bool keepLeave = _shouldPreserveHistoricalRecord(
            docId: studentUid,
            nisn: nisn,
            waktuAbsen: lData['waktu_absen'] ?? lData['createdAt'],
            inactiveSinceByKey: inactiveSinceByKey,
          );
          if (!keepLeave) continue;

          final Map<String, dynamic>? existing = mergedByNisn[nisn];
          final Map<String, dynamic>? override = _localRekapOverrides[
              _buildOverrideKey(
                activeClass: activeClass,
                teacherMapel: teacherMapel,
                dateKey: selectedDateKey,
                pertemuan: _selectedPertemuan,
                nisn: nisn,
              )];
          final String leaveStatus = _normalizeStatusDisplay(
            (lData['jenis'] ?? lData['status'] ?? 'Izin').toString(),
          );

          if (existing == null || existing['status'] == 'Alpa') {
            mergedByNisn[nisn] = {
              'docId': studentUid,
              'uid': studentUid,
              'nama': (lData['userName'] ??
                      lData['nama_lengkap'] ??
                      lData['nama'] ??
                      'Siswa SMA Negeri 2 Tondano')
                  .toString(),
              'nisn': nisn,
              'kelas': activeClass,
              'status': _normalizeStatusDisplay(
                (override?['status'] ?? leaveStatus).toString(),
              ),
              'waktu': (override?['waktu'] ??
                      _formatTimestamp(
                        lData['waktu_absen'] ?? lData['createdAt'],
                      ))
                  .toString(),
              'jarak': '-',
              'persentase': 100,
              'catatan': (override?['catatan'] ??
                      lData['alasan'] ??
                      lData['keterangan'] ??
                      '')
                  .toString(),
            };
          }
        }

        final List<Map<String, dynamic>> allStudents =
            mergedByNisn.values.toList();

        int totalSiswa = allStudents.length;
        int hadirCount = 0;
        int izinCount = 0;
        int sakitCount = 0;
        int alpaCount = 0;

        for (final s in allStudents) {
          final String st = (s['status'] ?? 'Hadir').toString();
          final String stLower = st.toLowerCase();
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

        final double kehadiranPct = _safePercentage(hadirCount, totalSiswa);

        // Filter berdasarkan Status Aktif (Kartu KPI / Chip) & Pencarian Nama/NISN
        final String query = _searchQuery.trim().toLowerCase();
        final List<Map<String, dynamic>> filteredStudents =
            allStudents.where((s) {
          final String stLower =
              (s['status'] ?? 'Hadir').toString().toLowerCase();
          if (_selectedRekapChip == 'Hadir' && stLower != 'hadir') return false;
          if (_selectedRekapChip == 'Izin' && stLower != 'izin') return false;
          if (_selectedRekapChip == 'Sakit' && stLower != 'sakit') return false;
          if (_selectedRekapChip == 'Alpa' &&
              stLower != 'alpha' &&
              stLower != 'alpa') {
            return false;
          }

          if (query.isEmpty) return true;
          final String nama = (s['nama'] ?? '').toString().toLowerCase();
          final String nisn = (s['nisn'] ?? '').toString().toLowerCase();
          return nama.contains(query) || nisn.contains(query);
        }).toList();

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 0. FILTER TINGKAT KELAS KOMPAK (Hanya tampil jika guru mengajar > 1 tingkat)
              if (ClassLevelFilterHelper.availableLevels(allTeacherClasses)
                      .length >
                  1) ...[
                ClassLevelSegmentedFilter(
                  classes: allTeacherClasses,
                  selectedLevel: activeClassLevel,
                  onChanged: onClassLevelChanged,
                ),
                const SizedBox(height: 10),
              ],
              // 1. FILTER 3 KOLOM PROPORSIONAL (Kelas, Pertemuan, Tanggal)
              Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: _buildFilterCardDropdown(
                      label: 'Kelas',
                      value: teacherClasses.isEmpty
                          ? 'Belum ada jadwal'
                          : activeClass,
                      items: teacherClasses,
                      onChanged: (val) {
                        if (val != null && teacherClasses.contains(val)) {
                          setState(() => _selectedClass = val);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: _buildFilterCardDropdown(
                      label: 'Pertemuan',
                      value: '$_selectedPertemuan',
                      items: _pertemuanList.map((e) => '$e').toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(
                            () => _selectedPertemuan = int.tryParse(val) ?? 1,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 4,
                    child: InkWell(
                      onTap: _pickRekapDate,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Tanggal',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(height: 3),
                            SizedBox(
                              height: 20,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        _formatDateIndonesia(
                                          _selectedRekapDate,
                                        ),
                                        maxLines: 1,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: navyDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: navyDark,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 2. 5 KARTU FILTER STATUS RAMPING INTERAKTIF (Total, Hadir, Izin, Sakit, Alpa)
              Row(
                children: [
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Total',
                      count: totalSiswa,
                      icon: Icons.menu_book_rounded,
                      bgColor: navyDark,
                      textColor: Colors.white,
                      iconColor: Colors.white,
                      isSelected: _selectedRekapChip == 'Semua',
                      isDarkFill: true,
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Semua'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Hadir',
                      count: hadirCount,
                      icon: Icons.check_circle_rounded,
                      bgColor: const Color(0xFFE8F8F0),
                      textColor: greenSuccess,
                      iconColor: greenSuccess,
                      isSelected: _selectedRekapChip == 'Hadir',
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Hadir'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Izin',
                      count: izinCount,
                      icon: Icons.assignment_rounded,
                      bgColor: const Color(0xFFEAF2FF),
                      textColor: brightBlue,
                      iconColor: brightBlue,
                      isSelected: _selectedRekapChip == 'Izin',
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Izin'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Sakit',
                      count: sakitCount,
                      icon: Icons.favorite_rounded,
                      bgColor: const Color(0xFFFFFBEB),
                      textColor: orangeWarning,
                      iconColor: orangeWarning,
                      isSelected: _selectedRekapChip == 'Sakit',
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Sakit'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Alpa',
                      count: alpaCount,
                      icon: Icons.close_rounded,
                      bgColor: const Color(0xFFFEF2F2),
                      textColor: redDanger,
                      iconColor: redDanger,
                      isSelected: _selectedRekapChip == 'Alpa',
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Alpa'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 3. KARTU RINGKASAN PERSENTASE KEHADIRAN RAMPING
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: _safeProgress(kehadiranPct),
                            strokeWidth: 6.5,
                            backgroundColor: const Color(0xFFE2E8F0),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              greenSuccess,
                            ),
                          ),
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(5),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${kehadiranPct.toStringAsFixed(1)}%',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: navyDark,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$hadirCount / $totalSiswa',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: navyDark,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Flexible(
                                child: Text(
                                  'Siswa Hadir',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                totalSiswa > 0
                                    ? Icons.trending_up_rounded
                                    : Icons.info_outline_rounded,
                                size: 14,
                                color: totalSiswa > 0
                                    ? greenSuccess
                                    : const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  totalSiswa > 0
                                      ? 'Kehadiran • $teacherMapel ($activeClass)'
                                      : 'Belum ada data presensi masuk',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: totalSiswa > 0
                                        ? greenSuccess
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // 4. PENCARIAN & FILTER CHIP (Semua, Hadir, Izin, Sakit, Alpa)
              TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                textInputAction: TextInputAction.search,
                onChanged: (val) => setState(() => _searchQuery = val),
                onSubmitted: (_) => _searchFocusNode.unfocus(),
                style: AppTypography.body(fontSize: 13.5, color: navyDark),
                decoration: InputDecoration(
                  hintText: 'Cari nama atau NISN siswa...',
                  hintStyle: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkHint,
                  ),
                  prefixIcon: IconButton(
                    tooltip: 'Fokus pencarian',
                    onPressed: () => _searchFocusNode.requestFocus(),
                    icon: const Icon(
                      Icons.search_rounded,
                      color: AppTypography.inkMuted,
                      size: 19,
                    ),
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Hapus pencarian',
                                      onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppTypography.inkMuted,
                            size: 18,
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: brightBlue,
                      width: 1.3,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ['Semua', 'Hadir', 'Izin', 'Sakit', 'Alpa']
                      .map((chipLabel) {
                    final bool isSelected = _selectedRekapChip == chipLabel;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(chipLabel),
                        selected: isSelected,
                        showCheckmark: false,
                        onSelected: (_) =>
                            setState(() => _selectedRekapChip = chipLabel),
                        selectedColor: brightBlue,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : navyDark,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: isSelected
                                ? brightBlue
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),

              // 5. DAFTAR SISWA REAL-TIME DARI FIRESTORE (Aman dari Unbounded Height & Overflow)
              filteredStudents.isEmpty
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.fact_check_outlined,
                            size: 40,
                            color: AppTypography.inkHint,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            allStudents.isNotEmpty
                                ? 'Tidak ada siswa dengan status "$_selectedRekapChip" yang sesuai filter.'
                                : 'Belum ada data kehadiran siswa untuk $activeClass pada Pertemuan $_selectedPertemuan.',
                            textAlign: TextAlign.center,
                            style: AppTypography.cardTitle(
                              fontSize: 14,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            allStudents.isNotEmpty
                                ? 'Pilih kategori lain atau ubah kata kunci pencarian untuk melihat daftar siswa.'
                                : 'Data siswa akan tampil otomatis secara langsung saat sesi $teacherMapel dibuka dan siswa melakukan presensi.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          if (allStudents.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: navyDark,
                                side: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                                              onPressed: () {
                                _searchController.clear();
                                _searchFocusNode.unfocus();
                                setState(() {
                                  _searchQuery = '';
                                  _selectedRekapChip = 'Semua';
                                });
                              },
                              icon: const Icon(
                                Icons.restart_alt_rounded,
                                size: 16,
                              ),
                              label: Text(
                                'Reset Filter',
                                style: AppTypography.button(
                                  fontSize: 12.5,
                                  color: navyDark,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : ResponsiveLayout.isDesktop(context)
                      ? _buildDesktopRekapTable(
                          students: filteredStudents,
                          teacherMapel: teacherMapel,
                          activeClass: activeClass,
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filteredStudents.length,
                          itemBuilder: (context, index) {
                            final Map<String, dynamic> item =
                                filteredStudents[index];
                            return _buildMockupRekapStudentCard(
                              item: item,
                              teacherMapel: teacherMapel,
                              activeClass: activeClass,
                            );
                          },
                        ),
              const SizedBox(height: 14),

              // 6. TOMBOL EKSPOR LAPORAN KEHADIRAN & ANALITIK
              if (ResponsiveLayout.isDesktop(context))
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: brightBlue,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => _exportAttendanceReport(
                            teacherName: teacherName,
                            teacherMapel: teacherMapel,
                            activeClass: activeClass,
                            students: allStudents,
                          ),
                          icon: const Icon(
                            Icons.download_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: const Text(
                            'EKSPOR LAPORAN KEHADIRAN',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: navyDark,
                            backgroundColor: Colors.white,
                            side: const BorderSide(
                              color: Color(0xFFCBD5E1),
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                                      onPressed: () {
                            final Set<String> scopeClasses = allTeacherClasses
                                .where((String c) => c.trim().isNotEmpty)
                                .toSet();
                            if (scopeClasses.isEmpty &&
                                activeClass.trim().isNotEmpty) {
                              scopeClasses.add(activeClass);
                            }
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AttendanceAnalyticsScreen(
                                  actorRole: 'guru',
                                  actorName: teacherName,
                                  allowedClasses: scopeClasses.isNotEmpty
                                      ? scopeClasses
                                      : null,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.analytics_outlined, size: 18),
                          label: Text(
                            'Analitik & Early Warning Kelas',
                            style: AppTypography.button(
                              fontSize: 12.5,
                              color: navyDark,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else ...[
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: brightBlue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => _exportAttendanceReport(
                      teacherName: teacherName,
                      teacherMapel: teacherMapel,
                      activeClass: activeClass,
                      students: allStudents,
                    ),
                    icon: const Icon(
                      Icons.download_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    label: const Text(
                      'EKSPOR LAPORAN KEHADIRAN',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: navyDark,
                      backgroundColor: Colors.white,
                      side: const BorderSide(
                        color: Color(0xFFCBD5E1),
                        width: 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                          onPressed: () {
                      final Set<String> scopeClasses = allTeacherClasses
                          .where((String c) => c.trim().isNotEmpty)
                          .toSet();
                      if (scopeClasses.isEmpty &&
                          activeClass.trim().isNotEmpty) {
                        scopeClasses.add(activeClass);
                      }
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AttendanceAnalyticsScreen(
                            actorRole: 'guru',
                            actorName: teacherName,
                            allowedClasses:
                                scopeClasses.isNotEmpty ? scopeClasses : null,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.analytics_outlined, size: 18),
                    label: Text(
                      'Analitik & Early Warning Kelas',
                      style: AppTypography.button(
                        fontSize: 12.5,
                        color: navyDark,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterCardDropdown({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    final List<String> safeItems = items.toSet().toList();
    if (safeItems.isEmpty) {
      safeItems.add(value);
    }
    final String safeValue =
        safeItems.contains(value) ? value : safeItems.first;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: 20,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: safeValue,
                isExpanded: true,
                isDense: true,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: navyDark,
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: navyDark,
                ),
                items: safeItems.map((item) {
                  return DropdownMenuItem<String>(
                    value: item,
                    child: Text(item, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRekapKpiBox({
    required String label,
    required int count,
    required IconData icon,
    required Color bgColor,
    required Color textColor,
    required Color iconColor,
    required bool isSelected,
    required VoidCallback onTap,
    bool isDarkFill = false,
  }) {
    final Color activeBorderColor = isDarkFill ? brightBlue : navyDark;
    final Color idleBorderColor = isDarkFill
        ? navyDark
        : textColor.withValues(alpha: 0.22);

    return Material(
      color: bgColor,
      elevation: isSelected ? 3 : 0,
      shadowColor: navyDark.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? activeBorderColor : idleBorderColor,
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  count.toString(),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight:
                      isSelected ? FontWeight.bold : FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopRekapTable({
    required List<Map<String, dynamic>> students,
    required String teacherMapel,
    required String activeClass,
  }) {
    return DesktopDataTableCard(
      columns: const <DesktopTableColumn>[
        DesktopTableColumn(label: 'Nama Siswa', flex: 30),
        DesktopTableColumn(label: 'NISN', flex: 18),
        DesktopTableColumn(label: 'Waktu & Jarak', flex: 20),
        DesktopTableColumn(label: 'Status', flex: 16),
        DesktopTableColumn(
          label: 'Aksi',
          fixedWidth: 148,
          alignment: Alignment.centerRight,
        ),
      ],
      rows: students.map((Map<String, dynamic> item) {
        final String nama = (item['nama'] ?? 'Siswa').toString();
        final String nisn = (item['nisn'] ?? '-').toString();
        final String kelas = (item['kelas'] ?? activeClass).toString();
        final String status =
            _normalizeStatusDisplay((item['status'] ?? 'Hadir').toString());
        final String waktu = (item['waktu'] ?? '-').toString();
        final String jarak = (item['jarak'] ?? '-').toString();

        return DesktopTableRowData(
          onTap: () => StudentAttendanceHistorySheet.show(
            context,
            studentUid: (item['uid'] ?? item['docId'] ?? '').toString().trim(),
            studentName: nama,
            studentNisn: nisn,
            studentClass: kelas,
            teacherMapel: teacherMapel,
            onEditStatus: () =>
                _showManualOverrideSheet(item, teacherMapel, activeClass),
          ),
          cells: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.dataValue(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppTypography.inkHeading,
                  ),
                ),
                Text(
                  kelas,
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
              nisn,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.dataValue(
                fontSize: 12.5,
                color: AppTypography.inkSecondary,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  waktu,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.dataValue(
                    fontSize: 12.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
                if (jarak.isNotEmpty && jarak != '-')
                  Text(
                    jarak,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.supporting(
                      fontSize: 11.5,
                      color: AppTypography.inkMuted,
                    ),
                  ),
              ],
            ),
            DesktopStatusDot.attendance(status),
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                DesktopGhostAction(
                  label: 'Detail',
                  color: navyDark,
                  onPressed: () => StudentAttendanceHistorySheet.show(
                    context,
                    studentUid:
                        (item['uid'] ?? item['docId'] ?? '').toString().trim(),
                    studentName: nama,
                    studentNisn: nisn,
                    studentClass: kelas,
                    teacherMapel: teacherMapel,
                    onEditStatus: () =>
                        _showManualOverrideSheet(item, teacherMapel, activeClass),
                  ),
                ),
                DesktopGhostAction(
                  label: 'Ubah',
                  color: brightBlue,
                  onPressed: () =>
                      _showManualOverrideSheet(item, teacherMapel, activeClass),
                ),
              ],
            ),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildMockupRekapStudentCard({
    required Map<String, dynamic> item,
    required String teacherMapel,
    required String activeClass,
  }) {
    final String nama = (item['nama'] ?? 'Siswa').toString();
    final String nisn = (item['nisn'] ?? '-').toString();
    final String kelas = (item['kelas'] ?? activeClass).toString();
    final String status =
        _normalizeStatusDisplay((item['status'] ?? 'Hadir').toString());
    final String waktu = (item['waktu'] ?? '-').toString();
    final String jarak = (item['jarak'] ?? '-').toString();

    Color statusColor = greenSuccess;
    Color statusBg = const Color(0xFFE1F7EE);
    if (status == 'Izin') {
      statusColor = brightBlue;
      statusBg = const Color(0xFFEAF2FF);
    } else if (status == 'Sakit') {
      statusColor = orangeWarning;
      statusBg = const Color(0xFFFFFBEB);
    } else if (status == 'Alpa') {
      statusColor = redDanger;
      statusBg = const Color(0xFFFEF2F2);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => StudentAttendanceHistorySheet.show(
            context,
            studentUid: (item['uid'] ?? item['docId'] ?? '').toString().trim(),
            studentName: nama,
            studentNisn: nisn,
            studentClass: kelas,
            teacherMapel: teacherMapel,
            onEditStatus: () =>
                _showManualOverrideSheet(item, teacherMapel, activeClass),
          ),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: statusBg,
                  child: Text(
                    nama.isNotEmpty ? nama[0].toUpperCase() : 'S',
                    style: AppTypography.primaryInfo(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.primaryInfo(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTypography.inkHeading,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'NISN: $nisn',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.clockStatus(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                      Text(
                        kelas,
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
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      waktu,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    Text(
                      jarak,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF64748B),
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 2: PROFIL GURU (DATA PRIBADI SERAGAM) ====================
  Widget _buildProfilGuruView({
    required String teacherName,
    required String nipGuru,
    required String waliKelas,
    required List<String> teacherSubjects,
    required User? currentUser,
  }) {
    final String email = currentUser?.email ?? '-';
    final String trimmedNip = nipGuru.trim();
    final bool hasValidNip = trimmedNip.isNotEmpty && trimmedNip != '-';
    final String cleanWali = ClassService.normalizeWaliKelasValue(waliKelas);
    final String? waliBadgeLabel = cleanWali.isNotEmpty
        ? 'Wali Kelas ${ClassLevelFilterHelper.shortClassLabel(cleanWali)}'
        : null;
    final String mapelDisplay = teacherSubjects.isNotEmpty
        ? teacherSubjects.join(', ')
        : '-';

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final Widget identityCard = ProfileSharedWidgets.buildIdentityCard(
      namaLengkap: teacherName,
      roleLabel: 'Pendidik / Guru',
      roleIcon: Icons.co_present_outlined,
      roleBadgeBg: const Color(0xFFE6F7F5),
      roleBadgeTextColor: const Color(0xFF0F766E),
      idLine: hasValidNip ? 'NIP: $trimmedNip' : email,
      secondaryBadgeLabel: waliBadgeLabel,
      secondaryBadgeIcon: Icons.class_outlined,
      secondaryBadgeBg: const Color(0xFFE8F1FD),
      secondaryBadgeTextColor: const Color(0xFF1554B5),
    );
    final Widget accountInfoCard = ProfileSharedWidgets.buildAccountInfoCard(
      title: 'Informasi Pribadi & Penugasan',
      subtitle: 'Identitas pendidik & mata pelajaran SMA Negeri 2 Tondano',
      rows: [
        ProfileSharedWidgets.buildInfoRow(
          icon: Icons.badge_outlined,
          label: 'NIP',
          value: hasValidNip ? trimmedNip : 'Belum diatur',
          isMutedValue: !hasValidNip,
          isNumericOrCode: hasValidNip,
        ),
        if (cleanWali.isNotEmpty)
          ProfileSharedWidgets.buildInfoRow(
            icon: Icons.school_outlined,
            label: 'Wali Kelas',
            value: cleanWali,
          ),
        ProfileSharedWidgets.buildInfoRow(
          icon: Icons.menu_book_outlined,
          label: 'Mata Pelajaran',
          value: mapelDisplay,
        ),
        ProfileSharedWidgets.buildInfoRow(
          icon: Icons.email_outlined,
          label: 'Email Terdaftar',
          value: email,
        ),
        ProfileSharedWidgets.buildInfoRow(
          icon: Icons.devices_outlined,
          label: 'Status Perangkat',
          trailingWidget: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 3,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Text(
              'Multiperangkat Aktif',
              style: AppTypography.subtitle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF047857),
                height: 1.2,
              ),
            ),
          ),
        ),
      ],
    );

    return ResponsivePageContainer(
      type: ResponsivePageWidth.form,
      maxWidthOverride: 780,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: isDesktop ? 28.0 : 16.0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            identityCard,
            const SizedBox(height: 18),
            accountInfoCard,
            ProfileSharedWidgets.buildCopyrightFooter(),
          ],
        ),
      ),
    );
  }
}

class _ManualAttendanceOverridePage extends StatefulWidget {
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String teacherMapel;
  final String initialStatus;
  final String initialNote;

  const _ManualAttendanceOverridePage({
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
    required this.teacherMapel,
    required this.initialStatus,
    required this.initialNote,
  });

  @override
  State<_ManualAttendanceOverridePage> createState() =>
      _ManualAttendanceOverridePageState();
}

class _ManualAttendanceOverridePageState
    extends State<_ManualAttendanceOverridePage> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _orangeWarning = Color(0xFFF59E0B);
  static const Color _redDanger = Color(0xFFDC2626);

  late String _selectedStatus;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.initialStatus;
    _noteController = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String initialChar = widget.studentName.trim().isNotEmpty
        ? widget.studentName.trim()[0].toUpperCase()
        : 'S';

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    void handleSubmitStatus() {
      FocusScope.of(context).unfocus();
      Navigator.of(context).pop((
        status: _selectedStatus,
        note: _noteController.text.trim(),
      ));
    }

    final Widget saveButton = SizedBox(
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
        onPressed: handleSubmitStatus,
        icon: const Icon(Icons.save_outlined, size: 18),
        label: Text(
          'Simpan Perubahan',
          style: AppTypography.button(fontSize: 14, color: Colors.white),
        ),
      ),
    );

    final Widget studentIdentityCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 22 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isDesktop) ...[
            Text('IDENTITAS SISWA', style: AppTypography.groupLabel()),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: const Color(0xFFEAF2FF),
                child: Text(
                  initialChar,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: _navyDark,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.studentName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardTitle(
                        fontSize: 15,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'NISN: ${widget.studentNisn} • ${widget.studentClass}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
          if (isDesktop) ...[
            const SizedBox(height: 16),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  'Mata Pelajaran',
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    widget.teacherMapel,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.dataValue(
                      fontSize: 13,
                      color: AppTypography.inkHeading,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Status Baru',
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
                const Spacer(),
                DesktopStatusDot.attendance(_selectedStatus),
              ],
            ),
          ],
        ],
      ),
    );

    final Widget statusFormCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 26 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pilih Status Kehadiran',
            style: AppTypography.sectionTitle(
              fontSize: isDesktop ? 15.5 : 14,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: const ['Hadir', 'Izin', 'Sakit', 'Alpa'].map((status) {
              final bool isSelected = _selectedStatus == status;
              Color chipColor = _greenSuccess;
              if (status == 'Izin') {
                chipColor = _brightBlue;
              } else if (status == 'Sakit') {
                chipColor = _orangeWarning;
              } else if (status == 'Alpa') {
                chipColor = _redDanger;
              }

              return ChoiceChip(
                label: Text(
                  status,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : _navyDark,
                  ),
                ),
                selected: isSelected,
                showCheckmark: false,
                selectedColor: chipColor,
                backgroundColor: const Color(0xFFF8FAFC),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: isSelected ? chipColor : const Color(0xFFCBD5E1),
                  ),
                ),
                onSelected: (_) {
                  setState(() => _selectedStatus = status);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          Text(
            'Catatan Guru / Keterangan Surat Izin',
            style: AppTypography.subtitle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _noteController,
            maxLines: 4,
            minLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Tambahkan catatan kehadiran (opsional)...',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _navyDark, width: 1.5),
              ),
            ),
          ),
          if (isDesktop)
            VeloraFormActionFooter(
              helperNote:
                  'Perubahan status akan langsung memperbarui rekap kehadiran kelas.',
              onCancel: () => Navigator.of(context).pop(),
              primaryAction: saveButton,
            ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: 'Ubah Status Kehadiran',
        subtitle: '${widget.studentClass} • ${widget.teacherMapel}',
        desktopActions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTypography.inkSecondary,
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'Batal',
              style: AppTypography.subtitle(
                fontSize: 13.5,
                color: AppTypography.inkSecondary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          saveButton,
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: isDesktop ? 24 : 16,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(flex: 7, child: statusFormCard),
                    const SizedBox(width: 24),
                    Expanded(flex: 5, child: studentIdentityCard),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    studentIdentityCard,
                    const SizedBox(height: 14),
                    statusFormCard,
                  ],
                ),
        ),
      ),
      bottomNavigationBar: isDesktop
          ? null
          : VeloraFormBottomBar(
              child: SizedBox(width: double.infinity, child: saveButton),
            ),
    );
  }
}
