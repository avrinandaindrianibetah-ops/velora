import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../widgets/common/responsive_container.dart';
import '../shared/settings_menu_screen.dart';
import 'admin_activity_screen.dart';
import 'admin_attendance_monitor_screen.dart';
import 'admin_classes_screen.dart';
import 'admin_devices_screen.dart';
import 'admin_issue_reports_screen.dart';
import 'admin_profile_screen.dart';
import 'admin_schedules_screen.dart';
import 'admin_users_screen.dart';
import 'security_settings_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);

  int _currentIndex = 0;

  void _switchToTab(int index) {
    if (!mounted) return;
    setState(() {
      _currentIndex = index;
    });
  }

  String _getAppBarTitle() {
    switch (_currentIndex) {
      case 1:
        return 'Pengguna';
      case 2:
        return 'Perangkat';
      case 3:
        return 'Aktivitas & Catatan Audit';
      case 4:
        return 'Profil';
      default:
        return 'Beranda';
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = <Widget>[
      AdminHomeTab(onNavigateTab: _switchToTab),
      const AdminUsersScreen(),
      const AdminDevicesScreen(),
      const AdminActivityScreen(),
      const AdminProfileScreen(),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FC),
      appBar: AppBar(
        backgroundColor: _navyPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _getAppBarTitle(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.headingStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            Text(
              'SMA Negeri 2 Tondano',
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
          if (_currentIndex == 2)
            IconButton(
              tooltip: 'Segarkan Data Perangkat',
              icon: const Icon(
                Icons.refresh_rounded,
                color: Colors.white,
                size: 22,
              ),
              onPressed: () => setState(() {}),
            ),
          if (_currentIndex == 3)
            IconButton(
              tooltip: 'Kelola Riwayat Audit',
              icon: const Icon(
                Icons.more_vert_rounded,
                color: Colors.white,
                size: 22,
              ),
              onPressed: () =>
                  AdminActivityScreen.showManageAuditHistorySheet(context),
            ),
          if (_currentIndex == 4)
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
                    builder: (_) => const SettingsMenuScreen(role: 'admin'),
                  ),
                );
              },
            ),
        ],
      ),
      body: ResponsiveContainer(
        child: IndexedStack(
          index: _currentIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: _navyPrimary,
        unselectedItemColor: const Color(0xFF64748B),
        selectedLabelStyle: AppTypography.bodyStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: _navyPrimary,
          height: 1.2,
        ),
        unselectedLabelStyle: AppTypography.bodyStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF64748B),
          height: 1.2,
        ),
        onTap: _switchToTab,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_alt_outlined),
            activeIcon: Icon(Icons.people_alt_rounded),
            label: 'Pengguna',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.devices_outlined),
            activeIcon: Icon(Icons.devices_rounded),
            label: 'Perangkat',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_rounded),
            label: 'Aktivitas',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline_rounded),
            activeIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}

// ==========================================
// KONTEN TAB 0: BERANDA ADMIN (CLEAN LIST)
// ==========================================
class AdminHomeTab extends StatefulWidget {
  final ValueChanged<int> onNavigateTab;

  const AdminHomeTab({super.key, required this.onNavigateTab});

  @override
  State<AdminHomeTab> createState() => _AdminHomeTabState();
}

class _AdminHomeTabState extends State<AdminHomeTab> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _navyGradEnd = Color(0xFF163A70);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _cardBorder = Color(0xFFE2E8F0);
  static const Color _dividerColor = Color(0xFFE8EEF5);
  static const Color _softIconBg = Color(0xFFEFF6FF);

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _usersSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _attendanceSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _leaveSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sessionsSub;
  StreamSubscription<List<SchoolClass>>? _classesSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _schedulesSub;
  StreamSubscription<SecuritySettings>? _securitySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _issuesSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _auditSub;

  int _activeSiswaCount = 0;
  int _activeGuruCount = 0;
  int _todayActiveSessionsCount = 0;

  int _hadirToday = 0;
  int _izinSakitToday = 0;
  int _alpaToday = 0;

  int _activeClassesCount = 0;
  int _activeSchedulesCount = 0;
  int _pendingIssuesCount = 0;
  SecuritySettings _securitySettings = SecuritySettingsService.cached;

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestAttendanceDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestLeaveDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestAuditDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

  bool _hasLoadedUsers = false;
  bool _hasLoadedSessions = false;
  bool _hasLoadedClasses = false;
  bool _hasLoadedSchedules = false;
  bool _hasLoadedIssues = false;

  DateTime _lastSyncedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _bindRealtimeStreams();
  }

  @override
  void dispose() {
    _usersSub?.cancel();
    _attendanceSub?.cancel();
    _leaveSub?.cancel();
    _sessionsSub?.cancel();
    _classesSub?.cancel();
    _schedulesSub?.cancel();
    _securitySub?.cancel();
    _issuesSub?.cancel();
    _auditSub?.cancel();
    super.dispose();
  }

  void _bindRealtimeStreams() {
    _usersSub = _db.collection('users').snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        final ({int siswa, int guru}) counts = _computeUserCounts(snap.docs);
        setState(() {
          _activeSiswaCount = counts.siswa;
          _activeGuruCount = counts.guru;
          _hasLoadedUsers = true;
          _lastSyncedAt = DateTime.now();
        });
      },
      onError: (_) {},
    );

    _attendanceSub = _db
        .collection('attendance_records')
        .orderBy('waktu_absen', descending: true)
        .limit(300)
        .snapshots()
        .listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        final DateTime now = DateTime.now();
        final ({int hadir, int izinSakit, int alpa}) summary =
            _computeTodayAttendance(snap.docs, _latestLeaveDocs, now);
        setState(() {
          _latestAttendanceDocs = snap.docs;
          _hadirToday = summary.hadir;
          _izinSakitToday = summary.izinSakit;
          _alpaToday = summary.alpa;
          _lastSyncedAt = now;
        });
      },
      onError: (_) {},
    );

    _leaveSub = _db.collection('izin').limit(200).snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        final DateTime now = DateTime.now();
        final ({int hadir, int izinSakit, int alpa}) summary =
            _computeTodayAttendance(_latestAttendanceDocs, snap.docs, now);
        setState(() {
          _latestLeaveDocs = snap.docs;
          _hadirToday = summary.hadir;
          _izinSakitToday = summary.izinSakit;
          _alpaToday = summary.alpa;
          _lastSyncedAt = now;
        });
      },
      onError: (_) {},
    );

    _sessionsSub = _db.collection('sessions').snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        final int activeSessions =
            _computeTodayActiveSessions(snap.docs, DateTime.now());
        setState(() {
          _todayActiveSessionsCount = activeSessions;
          _hasLoadedSessions = true;
          _lastSyncedAt = DateTime.now();
        });
      },
      onError: (_) {},
    );

    _classesSub = ClassService.streamClasses().listen(
      (List<SchoolClass> classes) {
        if (!mounted) return;
        setState(() {
          _activeClassesCount = classes.length;
          _hasLoadedClasses = true;
          _lastSyncedAt = DateTime.now();
        });
      },
      onError: (_) {},
    );

    _schedulesSub = _db.collection('schedules').snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() {
          _activeSchedulesCount = snap.docs.length;
          _hasLoadedSchedules = true;
          _lastSyncedAt = DateTime.now();
        });
      },
      onError: (_) {},
    );

    _securitySub = SecuritySettingsService.watchSettings().listen(
      (SecuritySettings settings) {
        if (!mounted) return;
        setState(() {
          _securitySettings = settings;
          _lastSyncedAt = DateTime.now();
        });
      },
      onError: (_) {},
    );

    _issuesSub = _db.collection('issue_reports').limit(100).snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        final int pending = _computePendingIssues(snap.docs);
        setState(() {
          _pendingIssuesCount = pending;
          _hasLoadedIssues = true;
          _lastSyncedAt = DateTime.now();
        });
      },
      onError: (_) {},
    );

    _auditSub = _db
        .collection('audit_logs')
        .orderBy('timestamp', descending: true)
        .limit(5)
        .snapshots()
        .listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() {
          _latestAuditDocs = snap.docs;
          _lastSyncedAt = DateTime.now();
        });
      },
      onError: (_) {},
    );
  }

  Future<void> _handleRefresh() async {
    const Duration timeout = Duration(seconds: 5);
    QuerySnapshot<Map<String, dynamic>>? usersSnap;
    QuerySnapshot<Map<String, dynamic>>? attendanceSnap;
    QuerySnapshot<Map<String, dynamic>>? leaveSnap;
    QuerySnapshot<Map<String, dynamic>>? sessionsSnap;
    List<SchoolClass>? classesList;
    QuerySnapshot<Map<String, dynamic>>? schedulesSnap;
    SecuritySettings? freshSettings;
    QuerySnapshot<Map<String, dynamic>>? issuesSnap;
    QuerySnapshot<Map<String, dynamic>>? auditSnap;

    Future<void> safeRun(Future<void> Function() task) async {
      try {
        await task();
      } catch (_) {}
    }

    await Future.wait<void>(<Future<void>>[
      safeRun(() async {
        usersSnap = await _db.collection('users').get().timeout(timeout);
      }),
      safeRun(() async {
        attendanceSnap = await _db
            .collection('attendance_records')
            .orderBy('waktu_absen', descending: true)
            .limit(300)
            .get()
            .timeout(timeout);
      }),
      safeRun(() async {
        leaveSnap =
            await _db.collection('izin').limit(200).get().timeout(timeout);
      }),
      safeRun(() async {
        sessionsSnap = await _db.collection('sessions').get().timeout(timeout);
      }),
      safeRun(() async {
        classesList = await ClassService.fetchClassesOnce();
      }),
      safeRun(() async {
        schedulesSnap =
            await _db.collection('schedules').get().timeout(timeout);
      }),
      safeRun(() async {
        freshSettings =
            await SecuritySettingsService.fetchSettings(timeout: timeout);
      }),
      safeRun(() async {
        issuesSnap = await _db
            .collection('issue_reports')
            .limit(100)
            .get()
            .timeout(timeout);
      }),
      safeRun(() async {
        auditSnap = await _db
            .collection('audit_logs')
            .orderBy('timestamp', descending: true)
            .limit(5)
            .get()
            .timeout(timeout);
      }),
    ]);

    if (!mounted) return;
    final DateTime now = DateTime.now();
    setState(() {
      if (usersSnap != null) {
        final ({int siswa, int guru}) counts =
            _computeUserCounts(usersSnap!.docs);
        _activeSiswaCount = counts.siswa;
        _activeGuruCount = counts.guru;
        _hasLoadedUsers = true;
      }
      if (attendanceSnap != null) {
        _latestAttendanceDocs = attendanceSnap!.docs;
      }
      if (leaveSnap != null) {
        _latestLeaveDocs = leaveSnap!.docs;
      }
      if (attendanceSnap != null || leaveSnap != null) {
        final ({int hadir, int izinSakit, int alpa}) summary =
            _computeTodayAttendance(
          _latestAttendanceDocs,
          _latestLeaveDocs,
          now,
        );
        _hadirToday = summary.hadir;
        _izinSakitToday = summary.izinSakit;
        _alpaToday = summary.alpa;
      }
      if (sessionsSnap != null) {
        _todayActiveSessionsCount =
            _computeTodayActiveSessions(sessionsSnap!.docs, now);
        _hasLoadedSessions = true;
      }
      if (classesList != null) {
        _activeClassesCount = classesList!.length;
        _hasLoadedClasses = true;
      }
      if (schedulesSnap != null) {
        _activeSchedulesCount = schedulesSnap!.docs.length;
        _hasLoadedSchedules = true;
      }
      if (freshSettings != null) {
        _securitySettings = freshSettings!;
      }
      if (issuesSnap != null) {
        _pendingIssuesCount = _computePendingIssues(issuesSnap!.docs);
        _hasLoadedIssues = true;
      }
      if (auditSnap != null) {
        _latestAuditDocs = auditSnap!.docs;
      }
      _lastSyncedAt = now;
    });
  }

  void _openAttendanceMonitor({String? initialStatusFilter}) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminAttendanceMonitorScreen(
          initialStatusFilter: initialStatusFilter,
        ),
      ),
    );
  }

  String _extractAccountStatusLower(Map<String, dynamic> data) {
    return (data['status_akun'] ??
            data['status'] ??
            data['account_status'] ??
            'aktif')
        .toString()
        .toLowerCase()
        .trim();
  }

  ({int siswa, int guru}) _computeUserCounts(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    int siswa = 0;
    int guru = 0;
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in docs) {
      final Map<String, dynamic> u = doc.data();
      final String role = (u['role'] ?? '').toString().toLowerCase().trim();
      final String st = _extractAccountStatusLower(u);
      final bool isActive = st != 'lulus' && st != 'nonaktif';
      if (!isActive) continue;
      if (role == 'siswa') {
        siswa++;
      } else if (role == 'guru') {
        guru++;
      }
    }
    return (siswa: siswa, guru: guru);
  }

  String _formatDateKey(DateTime dt) {
    final String y = dt.year.toString().padLeft(4, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  bool _isSameCalendarDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _isDocFromToday(Map<String, dynamic> data, DateTime now) {
    final String todayKey = _formatDateKey(now);
    final String docKey = (data['tanggalKey'] ?? '').toString().trim();
    if (docKey.isNotEmpty) return docKey == todayKey;

    final dynamic ts = data['waktu_absen'] ??
        data['waktuPresensi'] ??
        data['createdAt'] ??
        data['created_at'];
    if (ts is Timestamp) return _isSameCalendarDay(ts.toDate(), now);
    if (ts is DateTime) return _isSameCalendarDay(ts, now);
    return false;
  }

  String _extractStudentKey(Map<String, dynamic> raw, String docId) {
    final String uid =
        (raw['siswa_id'] ?? raw['userId'] ?? raw['uid'] ?? '').toString().trim();
    if (uid.isNotEmpty) return uid.toLowerCase();
    final String nisn =
        (raw['nisn'] ?? raw['nisn_nip'] ?? raw['nis_nip'] ?? '').toString().trim();
    if (nisn.isNotEmpty && nisn != '-') return nisn.toLowerCase();
    return docId.toLowerCase();
  }

  ({int hadir, int izinSakit, int alpa}) _computeTodayAttendance(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> attendanceDocs,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leaveDocs,
    DateTime now,
  ) {
    int hadir = 0;
    int izinSakit = 0;
    int alpa = 0;
    final String todayKey = _formatDateKey(now);
    final Set<String> seenKeys = <String>{};
    final Set<String> seenLeaveIds = <String>{};

    void processDoc(
      String docId,
      Map<String, dynamic> data, {
      required bool fromLeave,
    }) {
      final String role = (data['role'] ?? '').toString().trim().toLowerCase();
      if (role == 'guru' || role == 'admin') return;
      if (!_isDocFromToday(data, now)) return;

      if (fromLeave && seenLeaveIds.contains(docId)) return;
      if (!fromLeave && docId.startsWith('izin_')) {
        seenLeaveIds.add(docId.substring(5));
      }

      final String studentKey = _extractStudentKey(data, docId);
      final String st = (data['status'] ?? data['jenis'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      final bool isDailyLeave = data['pengajuan_harian'] == true;
      final String mapel = (data['mataPelajaran'] ??
              data['mata_pelajaran'] ??
              data['mapel'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      final String sessionId =
          (data['sessionId'] ?? data['session_id'] ?? '').toString().trim();

      final String dedupeKey = isDailyLeave
          ? '$studentKey|$todayKey|daily'
          : (sessionId.isNotEmpty
              ? '$studentKey|$sessionId|$mapel'
              : '$studentKey|$todayKey|$mapel|$st');
      if (!seenKeys.add(dedupeKey)) return;

      if (st == 'hadir') {
        hadir++;
      } else if (st == 'izin' || st == 'sakit') {
        izinSakit++;
      } else if (st == 'alpa' || st == 'alpha') {
        alpa++;
      }
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in attendanceDocs) {
      processDoc(doc.id, doc.data(), fromLeave: false);
    }
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in leaveDocs) {
      processDoc(doc.id, doc.data(), fromLeave: true);
    }

    return (hadir: hadir, izinSakit: izinSakit, alpa: alpa);
  }

  bool _isSessionDocLive(Map<String, dynamic> data) {
    if (data['isActive'] == true) return true;
    if (data['isActive'] == false) return false;
    final String sesiSt =
        (data['status_sesi'] ?? '').toString().toLowerCase().trim();
    final String st = (data['status'] ?? '').toString().toLowerCase().trim();
    return sesiSt == 'aktif' || st == 'aktif' || st == 'dibuka';
  }

  bool _isSessionDocFromToday(Map<String, dynamic> data, DateTime now) {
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

  int _computeTodayActiveSessions(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    DateTime now,
  ) {
    int count = 0;
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in docs) {
      final Map<String, dynamic> data = doc.data();
      if (_isSessionDocFromToday(data, now) && _isSessionDocLive(data)) {
        count++;
      }
    }
    return count;
  }

  int _computePendingIssues(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    int count = 0;
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in docs) {
      final Map<String, dynamic> row = doc.data();
      final String st = (row['status'] ?? 'Menunggu')
          .toString()
          .trim()
          .toLowerCase();
      if (st != 'selesai' &&
          st != 'resolved' &&
          st != 'closed' &&
          st != 'ditutup') {
        count++;
      }
    }
    return count;
  }

  String _formatWitaClock(DateTime dt) {
    final String h = dt.hour.toString().padLeft(2, '0');
    final String min = dt.minute.toString().padLeft(2, '0');
    return '$h:$min WITA';
  }

  String _formatRelativeOrTime(Timestamp? ts) {
    if (ts == null) return 'Baru saja';
    final DateTime dt = ts.toDate();
    final Duration diff = DateTime.now().difference(dt);
    if (diff.inMinutes >= 0 && diff.inMinutes < 1) {
      return 'Baru saja';
    }
    if (diff.inMinutes >= 1 && diff.inMinutes < 60) {
      return '${diff.inMinutes} menit lalu';
    }
    if (diff.inHours >= 1 && diff.inHours < 24) {
      return '${diff.inHours} jam lalu';
    }
    const List<String> months = <String>[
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
    final String d = dt.day.toString().padLeft(2, '0');
    final String m = months[dt.month - 1];
    final String h = dt.hour.toString().padLeft(2, '0');
    final String min = dt.minute.toString().padLeft(2, '0');
    return '$d $m • $h:$min WITA';
  }

  @override
  Widget build(BuildContext context) {
    final int totalRecordsToday = _hadirToday + _izinSakitToday + _alpaToday;
    final bool hasTodayData = totalRecordsToday > 0;
    final double presensiPct = hasTodayData
        ? ((_hadirToday / totalRecordsToday) * 100.0).clamp(0.0, 100.0)
        : 0.0;

    final int attentionToday = _izinSakitToday + _alpaToday;
    final String monitorSubtitle;
    if (_izinSakitToday > 0 && _alpaToday > 0) {
      monitorSubtitle =
          '$_izinSakitToday izin/sakit • $_alpaToday alpa hari ini';
    } else if (_izinSakitToday > 0) {
      monitorSubtitle = '$_izinSakitToday izin/sakit hari ini';
    } else if (_alpaToday > 0) {
      monitorSubtitle = '$_alpaToday alpa hari ini';
    } else {
      monitorSubtitle = 'Rekap kehadiran & EWS seluruh kelas';
    }

    final String issuesSubtitle = !_hasLoadedIssues
        ? 'Memuat laporan...'
        : (_pendingIssuesCount == 0
            ? 'Tidak ada kendala baru'
            : '$_pendingIssuesCount menunggu tinjauan');
    final String classesSubtitle = _hasLoadedClasses
        ? '$_activeClassesCount kelas aktif'
        : 'Memuat data kelas...';
    final String schedulesSubtitle = _hasLoadedSchedules
        ? '$_activeSchedulesCount sesi / minggu'
        : 'Memuat jadwal...';
    final String securitySubtitle =
        'Radius ${_securitySettings.schoolRadiusMeters.round()} m • Akurasi ${_securitySettings.maxGpsAccuracyMeters.round()} m';

    return RefreshIndicator(
      color: _navyPrimary,
      backgroundColor: Colors.white,
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. RINGKASAN PRESENSI HARI INI (Ramping & Interaktif — Tanpa Kotak Bersarang)
            _buildCompactAttendanceHero(
              hasTodayData: hasTodayData,
              presensiPct: presensiPct,
              totalRecordsToday: totalRecordsToday,
            ),
            const SizedBox(height: 12),

            // 2. BILAH RINGKASAN SEKOLAH (1 Kontainer Bersekat Vertikal)
            _buildSchoolSummaryBar(),
            const SizedBox(height: 20),

            // 3. GRUP 1 — PEMANTAUAN HARIAN (Clean Flat List)
            _buildSectionLabel('PEMANTAUAN HARIAN'),
            const SizedBox(height: 8),
            _buildCleanListGroup(
              children: <Widget>[
                _buildCleanMenuRow(
                  icon: Icons.fact_check_outlined,
                  title: 'Pantau Presensi & Izin',
                  subtitle: monitorSubtitle,
                  badgeCount: attentionToday,
                  badgeBg: const Color(0xFFFFFBEB),
                  badgeText: const Color(0xFFB45309),
                  onTap: () => _openAttendanceMonitor(),
                ),
                _buildCleanMenuRow(
                  icon: Icons.report_problem_outlined,
                  title: 'Laporan Kendala',
                  subtitle: issuesSubtitle,
                  badgeCount: _pendingIssuesCount,
                  badgeBg: const Color(0xFFFEF2F2),
                  badgeText: const Color(0xFFDC2626),
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminIssueReportsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),

            // 4. GRUP 2 — MANAJEMEN SEKOLAH (Clean Flat List)
            _buildSectionLabel('MANAJEMEN SEKOLAH'),
            const SizedBox(height: 8),
            _buildCleanListGroup(
              children: <Widget>[
                _buildCleanMenuRow(
                  icon: Icons.class_outlined,
                  title: 'Kelola Kelas',
                  subtitle: classesSubtitle,
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminClassesScreen(),
                      ),
                    );
                  },
                ),
                _buildCleanMenuRow(
                  icon: Icons.calendar_month_outlined,
                  title: 'Kelola Jadwal',
                  subtitle: schedulesSubtitle,
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminSchedulesScreen(),
                      ),
                    );
                  },
                ),
                _buildCleanMenuRow(
                  icon: Icons.tune_rounded,
                  title: 'Pengaturan Sistem',
                  subtitle: securitySubtitle,
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SecuritySettingsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),

            // 5. AKTIVITAS TERBARU (Clean List Seragam)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildSectionLabel('AKTIVITAS TERBARU'),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onNavigateTab(3),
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
                            color: _accentBlue,
                            letterSpacing: -0.1,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: _accentBlue,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildRecentActivitiesList(),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text,
        style: AppTypography.headingStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppTypography.inkMuted,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _buildCompactAttendanceHero({
    required bool hasTodayData,
    required double presensiPct,
    required int totalRecordsToday,
  }) {
    final String mainPercentage = hasTodayData
        ? '${presensiPct.toStringAsFixed(1).replaceAll('.', ',')}%'
        : '—';
    final String captionText = hasTodayData
        ? '$_hadirToday dari $totalRecordsToday tercatat'
        : 'Belum ada presensi hari ini';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[_navyPrimary, _navyGradEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: _navyPrimary.withValues(alpha: 0.16),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Bagian atas & tengah (ketuk untuk membuka Pantau Presensi & Izin)
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openAttendanceMonitor(),
              splashColor: Colors.white.withValues(alpha: 0.08),
              highlightColor: Colors.white.withValues(alpha: 0.04),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Baris Atas: Label kiri + Status sinkronisasi kanan
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Presensi Hari Ini',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.headingStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.88),
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 165),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6.5,
                                  height: 6.5,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF34D399),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Aktif • ${_formatWitaClock(_lastSyncedAt)}',
                                  style: AppTypography.tabularNumStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: 0.86),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Baris Tengah: Persentase + keterangan di kiri, `Lihat Detail ›` di kanan
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  mainPercentage,
                                  style: AppTypography.tabularNumStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    height: 1.1,
                                    letterSpacing: -0.5,
                                    useDisplayFont: true,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                captionText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.tabularNumStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  color: Colors.white.withValues(alpha: 0.78),
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            'Lihat Detail ›',
                            style: AppTypography.headingStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.88),
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Baris Bawah: 1 Strip Rata Bersekat Tipis (Hadir | Izin / Sakit | Alpa)
          Divider(
            height: 1,
            thickness: 0.8,
            color: Colors.white.withValues(alpha: 0.14),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildHeroStripColumn(
                    label: 'Hadir',
                    count: _hadirToday,
                    dotColor: const Color(0xFF34D399),
                    onTap: () =>
                        _openAttendanceMonitor(initialStatusFilter: 'Hadir'),
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 0.8,
                  indent: 9,
                  endIndent: 9,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                Expanded(
                  child: _buildHeroStripColumn(
                    label: 'Izin / Sakit',
                    count: _izinSakitToday,
                    dotColor: const Color(0xFFFBBF24),
                    onTap: () => _openAttendanceMonitor(
                      initialStatusFilter: 'Izin / Sakit',
                    ),
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 0.8,
                  indent: 9,
                  endIndent: 9,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                Expanded(
                  child: _buildHeroStripColumn(
                    label: 'Alpa',
                    count: _alpaToday,
                    dotColor: const Color(0xFFF87171),
                    onTap: () =>
                        _openAttendanceMonitor(initialStatusFilter: 'Alpa'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStripColumn({
    required String label,
    required int count,
    required Color dotColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.white.withValues(alpha: 0.10),
        highlightColor: Colors.white.withValues(alpha: 0.05),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$count',
                  style: AppTypography.tabularNumStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.15,
                    useDisplayFont: true,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5.5,
                    height: 5.5,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.78),
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSchoolSummaryBar() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _buildSummaryBarCell(
                value: _hasLoadedUsers ? '$_activeSiswaCount' : '—',
                label: 'Siswa',
                onTap: () => widget.onNavigateTab(1),
              ),
            ),
            const VerticalDivider(
              width: 1,
              thickness: 0.8,
              indent: 10,
              endIndent: 10,
              color: _dividerColor,
            ),
            Expanded(
              child: _buildSummaryBarCell(
                value: _hasLoadedUsers ? '$_activeGuruCount' : '—',
                label: 'Guru',
                onTap: () => widget.onNavigateTab(1),
              ),
            ),
            const VerticalDivider(
              width: 1,
              thickness: 0.8,
              indent: 10,
              endIndent: 10,
              color: _dividerColor,
            ),
            Expanded(
              child: _buildSummaryBarCell(
                value: _hasLoadedSessions ? '$_todayActiveSessionsCount' : '—',
                label: 'Sesi Hari Ini',
                onTap: () => _openAttendanceMonitor(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryBarCell({
    required String value,
    required String label,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: AppTypography.tabularNumStyle(
                    fontSize: 18.5,
                    fontWeight: FontWeight.w700,
                    color: _navyPrimary,
                    height: 1.15,
                    useDisplayFont: true,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTypography.bodyStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppTypography.inkMuted,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCleanListGroup({required List<Widget> children}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              const Divider(
                height: 1,
                thickness: 0.8,
                color: _dividerColor,
                indent: 56,
                endIndent: 16,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCleanMenuRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    int badgeCount = 0,
    Color? badgeBg,
    Color? badgeText,
  }) {
    final bool hasBadge = badgeCount > 0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _softIconBg,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: _accentBlue,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.headingStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: _navyPrimary,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.tabularNumStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: AppTypography.inkMuted,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasBadge) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg ?? const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: AppTypography.tabularNumStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: badgeText ?? const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: AppTypography.inkHint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecentActivitiesList() {
    final List<({String title, String subtitle, IconData icon, Color color})>
        combined =
        <({String title, String subtitle, IconData icon, Color color})>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _latestAuditDocs) {
      final Map<String, dynamic> data = doc.data();
      final String actionText =
          (data['action'] ?? 'Aktivitas Sistem').toString();
      final String actionLower = actionText.toLowerCase();
      final String category =
          (data['category'] ?? 'Sistem').toString().toLowerCase();

      IconData icon = Icons.history_rounded;
      Color color = _accentBlue;

      if (actionLower.contains('pengaturan') ||
          actionLower.contains('keamanan sistem')) {
        icon = Icons.tune_rounded;
        color = _navyPrimary;
      } else if (actionLower.contains('kelas')) {
        icon = Icons.class_rounded;
        color = _accentBlue;
      } else if (actionLower.contains('jadwal')) {
        icon = Icons.calendar_today_rounded;
        color = const Color(0xFF0284C7);
      } else if (actionLower.contains('perangkat') ||
          actionLower.contains('tautan') ||
          category.contains('perangkat')) {
        icon = Icons.devices_rounded;
        color = const Color(0xFF7C3AED);
      } else if (actionLower.contains('menghapus akun') ||
          actionLower.contains('membersihkan akun')) {
        icon = Icons.person_remove_rounded;
        color = const Color(0xFFDC2626);
      } else if (actionLower.contains('tambah') ||
          actionLower.contains('pengguna baru')) {
        icon = Icons.person_add_alt_1_rounded;
        color = _accentBlue;
      } else if (actionLower.contains('lulus') ||
          actionLower.contains('nonaktif') ||
          actionLower.contains('memperbarui data')) {
        icon = Icons.manage_accounts_rounded;
        color = const Color(0xFFF59E0B);
      } else if (actionLower.contains('menyelesaikan laporan')) {
        icon = Icons.task_alt_rounded;
        color = const Color(0xFF19B77A);
      } else if (actionLower.contains('laporan') ||
          category.contains('keamanan')) {
        icon = Icons.report_problem_outlined;
        color = const Color(0xFFF59E0B);
      } else if (category.contains('login') || category.contains('masuk')) {
        icon = Icons.check_circle_rounded;
        color = const Color(0xFF19B77A);
      }

      combined.add((
        title: actionText,
        subtitle:
            'oleh ${data['actor_name'] ?? 'Admin'} • ${_formatRelativeOrTime(data['timestamp'] as Timestamp?)}',
        icon: icon,
        color: color,
      ));
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _latestAttendanceDocs) {
      if (combined.length >= 3) break;
      final Map<String, dynamic> data = doc.data();
      final String nama =
          (data['nama_lengkap'] ?? data['nama'] ?? 'Siswa').toString();
      final String status = (data['status'] ?? 'Hadir').toString();
      combined.add((
        title: 'Presensi tercatat ($status)',
        subtitle:
            'oleh $nama • ${_formatRelativeOrTime(data['waktu_absen'] as Timestamp?)}',
        icon: Icons.check_circle_rounded,
        color: const Color(0xFF19B77A),
      ));
    }

    if (combined.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _cardBorder),
        ),
        child: Text(
          'Belum ada aktivitas terbaru yang tercatat di sistem.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyStyle(
            fontSize: 12.5,
            color: AppTypography.inkMuted,
          ),
        ),
      );
    }

    final List<({String title, String subtitle, IconData icon, Color color})>
        topItems = combined.take(3).toList();

    return _buildCleanListGroup(
      children: topItems.map((item) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: item.color.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  item.icon,
                  color: item.color,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.headingStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _navyPrimary,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.tabularNumStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                        color: AppTypography.inkMuted,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
