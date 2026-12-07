import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../widgets/common/academic_calendar_banner.dart';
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
import '../shared/school_parent_inbox_screen.dart';
import '../shared/settings_menu_screen.dart';
import '../student/gate_attendance_screen.dart';
import '../teacher/teacher_journal_screen.dart';
import 'admin_academic_calendar_screen.dart';
import 'admin_activity_screen.dart';
import 'admin_attendance_monitor_screen.dart';
import 'admin_backup_screen.dart';
import 'admin_bulk_import_screen.dart';
import 'admin_class_promotion_screen.dart';
import 'admin_classes_screen.dart';
import 'admin_announcements_screen.dart';
import 'admin_devices_screen.dart';
import 'admin_issue_reports_screen.dart';
import 'admin_leave_approval_screen.dart';
import 'admin_profile_screen.dart';
import 'admin_schedules_screen.dart';
import 'admin_substitute_teacher_screen.dart';
import 'admin_teacher_attendance_screen.dart';
import 'admin_users_screen.dart';
import 'executive_dashboard_screen.dart';
import 'security_settings_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);

  int _currentIndex = 0;
  int _devicesRefreshNonce = 0;
  String _adminDisplayName = 'Administrator';
  String _adminRole = 'admin';

  @override
  void initState() {
    super.initState();
    _loadAdminName();
  }

  Future<void> _loadAdminName() async {
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();
      final Map<String, dynamic> data = doc.data() ?? const <String, dynamic>{};
      final String name = UserFieldHelper.extractDisplayName(
        data,
        fallback: user.displayName ??
            user.email?.split('@').first ??
            'Administrator',
      );
      final String role = (data['role'] ?? 'admin').toString().trim().toLowerCase();
      if (mounted) {
        setState(() {
          if (name.isNotEmpty) _adminDisplayName = name;
          _adminRole = role == 'operator' ? 'operator' : 'admin';
        });
      }
    } catch (_) {}
  }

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

  static const List<VeloraShellNavItem> _adminNavItems = <VeloraShellNavItem>[
    VeloraShellNavItem(
      label: 'Beranda',
      description: 'Ringkasan kehadiran hari ini & menu operasional',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    VeloraShellNavItem(
      label: 'Pengguna',
      description: 'Kelola akun siswa, guru, orang tua & impor massal',
      icon: Icons.people_alt_outlined,
      activeIcon: Icons.people_alt_rounded,
    ),
    VeloraShellNavItem(
      label: 'Perangkat',
      description: 'Pantau dan kelola tautan perangkat siswa',
      icon: Icons.devices_outlined,
      activeIcon: Icons.devices_rounded,
    ),
    VeloraShellNavItem(
      label: 'Aktivitas',
      description: 'Catatan aktivitas & riwayat audit sistem',
      icon: Icons.history_outlined,
      activeIcon: Icons.history_rounded,
    ),
    VeloraShellNavItem(
      label: 'Profil',
      description: 'Informasi akun & pengaturan keamanan',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = <Widget>[
      AdminHomeTab(
        onNavigateTab: _switchToTab,
        actorName: _adminDisplayName,
        actorRole: _adminRole,
      ),
      const AdminUsersScreen(),
      AdminDevicesScreen(key: ValueKey<int>(_devicesRefreshNonce)),
      const AdminActivityScreen(),
      const AdminProfileScreen(),
    ];

    final AppBar mobileAppBar = AppBar(
      backgroundColor: _navyPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      title: AppTypography.buildAppBarTitle(
        title: _getAppBarTitle(),
        subtitle: 'SMA Negeri 2 Tondano',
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
            onPressed: () => setState(() => _devicesRefreshNonce++),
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
                  builder: (_) => SettingsMenuScreen(role: _adminRole),
                ),
              );
            },
          ),
      ],
    );

    final List<Widget> desktopActions = <Widget>[
      if (_currentIndex == 2)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _navyPrimary,
            side: const BorderSide(color: Color(0xFFE2E8F0)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () => setState(() => _devicesRefreshNonce++),
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(
            'Segarkan',
            style: AppTypography.subtitle(fontSize: 12.5, color: _navyPrimary),
          ),
        ),
      if (_currentIndex == 3)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _navyPrimary,
            side: const BorderSide(color: Color(0xFFE2E8F0)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () =>
              AdminActivityScreen.showManageAuditHistorySheet(context),
          icon: const Icon(Icons.tune_rounded, size: 16),
          label: Text(
            'Kelola Audit',
            style: AppTypography.subtitle(fontSize: 12.5, color: _navyPrimary),
          ),
        ),
      if (_currentIndex == 4)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _navyPrimary,
            side: const BorderSide(color: Color(0xFFE2E8F0)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsMenuScreen(role: _adminRole),
              ),
            );
          },
          icon: const Icon(Icons.settings_outlined, size: 16),
          label: Text(
            'Pengaturan',
            style: AppTypography.subtitle(fontSize: 12.5, color: _navyPrimary),
          ),
        ),
    ];

    final List<VeloraCommandItem> adminCommandItems = <VeloraCommandItem>[
      // 1. Pemantauan Harian (termasuk fitur inti Wave 1 yang sebelumnya terlewat)
      VeloraCommandItem(
        title: 'Pantau Presensi Harian',
        subtitle: 'Rekap kehadiran siswa per tanggal, kelas & ekspor PDF/CSV',
        category: 'Pemantauan Harian',
        icon: Icons.fact_check_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminAttendanceMonitorScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Persetujuan Izin & Sakit',
        subtitle: 'Verifikasi pengajuan ketidakhadiran siswa & orang tua',
        category: 'Pemantauan Harian',
        icon: Icons.assignment_turned_in_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminLeaveApprovalScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Presensi Gerbang & Piket Sekolah',
        subtitle: 'Pemindaian QR Kartu Pelajar & catatan tiba/pulang hari ini',
        category: 'Pemantauan Harian',
        icon: Icons.sensor_door_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const GateAttendanceScreen(piketMode: true),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Kehadiran & Kedisiplinan Guru',
        subtitle: 'Pantau hadir, dinas luar & unduh rekap kehadiran pendidik',
        category: 'Pemantauan Harian',
        icon: Icons.how_to_reg_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminTeacherAttendanceScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Dispensasi & Izin Keluar (Gate Pass)',
        subtitle: 'Setujui izin keluar sementara siswa saat jam pelajaran',
        category: 'Pemantauan Harian',
        icon: Icons.directions_walk_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const GatePassScreen(staffMode: true),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Verifikasi Koreksi Kehadiran',
        subtitle: 'Tinjau sanggahan status Alpa/Terlambat dari siswa',
        category: 'Pemantauan Harian',
        icon: Icons.edit_calendar_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AttendanceDisputeScreen(staffMode: true),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Analitik & Pembinaan Dini (EWS)',
        subtitle: 'Tren kehadiran, siswa rawan & cetak Surat Panggilan Orang Tua',
        category: 'Pemantauan Harian',
        icon: Icons.analytics_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => AttendanceAnalyticsScreen(
              actorRole: _adminRole,
              actorName: _adminDisplayName,
            ),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Ringkasan Pimpinan (Kepala Sekolah)',
        subtitle: 'Rekap kehadiran seluruh rombel & ekspor laporan bulanan',
        category: 'Pemantauan Harian',
        icon: Icons.leaderboard_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const ExecutiveDashboardScreen(),
          ),
        ),
      ),

      // 2. Akademik & Rombel
      VeloraCommandItem(
        title: 'Kelola Kelas & Wali Kelas',
        subtitle: 'Atur rombongan belajar dan penugasan wali kelas',
        category: 'Akademik & Rombel',
        icon: Icons.class_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminClassesScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Kelola Jadwal Pelajaran',
        subtitle: 'Atur jadwal KBM mingguan, guru pengampu & jam pelajaran',
        category: 'Akademik & Rombel',
        icon: Icons.schedule_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminSchedulesScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Kalender Akademik & Hari Libur',
        subtitle: 'Atur hari libur nasional, ujian sekolah & agenda akademik',
        category: 'Akademik & Rombel',
        icon: Icons.event_note_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminAcademicCalendarScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Guru Pengganti Sementara',
        subtitle: 'Tugaskan guru piket menggantikan jadwal mengajar hari ini',
        category: 'Akademik & Rombel',
        icon: Icons.swap_horiz_rounded,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminSubstituteTeacherScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Monitoring Jurnal Mengajar',
        subtitle: 'Rekap berita acara dan materi KBM seluruh guru',
        category: 'Akademik & Rombel',
        icon: Icons.menu_book_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const TeacherJournalScreen(adminViewAll: true),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Rekap Kehadiran e-Rapor / Dapodik',
        subtitle: 'Ekspor rekap S/I/A semester dalam format Excel & PDF resmi',
        category: 'Akademik & Rombel',
        icon: Icons.table_chart_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const EraporExportScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Kenaikan Kelas & Kelulusan Massal',
        subtitle: 'Pindahkan rombongan belajar dan tutup tahun ajaran',
        category: 'Akademik & Rombel',
        icon: Icons.upgrade_rounded,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminClassPromotionScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Impor Massal Siswa Baru (PPDB)',
        subtitle: 'Unggah data siswa baru dari Excel/CSV beserta validasi',
        category: 'Akademik & Rombel',
        icon: Icons.upload_file_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminBulkImportScreen(),
          ),
        ),
      ),

      // 3. Kesiswaan & Komunikasi
      VeloraCommandItem(
        title: 'Buku Poin Tata Tertib & Prestasi',
        subtitle: 'Catat pelanggaran tata tertib dan apresiasi prestasi siswa',
        category: 'Kesiswaan & Komunikasi',
        icon: Icons.gavel_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const DisciplinePointsScreen(staffMode: true),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Presensi Upacara & Kegiatan Sekolah',
        subtitle: 'Catat kehadiran upacara, ekstrakurikuler & agenda sekolah',
        category: 'Kesiswaan & Komunikasi',
        icon: Icons.flag_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const SchoolEventsScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Papan Pengumuman Sekolah',
        subtitle: 'Kirim pengumuman resmi ke guru, siswa & orang tua',
        category: 'Kesiswaan & Komunikasi',
        icon: Icons.campaign_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminAnnouncementsScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Pesan Resmi Sekolah & Orang Tua',
        subtitle: 'Komunikasi terarsip antara sekolah dan wali murid',
        category: 'Kesiswaan & Komunikasi',
        icon: Icons.forum_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => SchoolParentInboxScreen(
              senderRole: _adminRole,
              senderName: _adminDisplayName,
            ),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Laporan Kendala Teknis',
        subtitle: 'Tindak lanjuti keluhan akun, perangkat & aplikasi',
        category: 'Kesiswaan & Komunikasi',
        icon: Icons.support_agent_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminIssueReportsScreen(),
          ),
        ),
      ),

      // 4. Sistem & Keamanan
      VeloraCommandItem(
        title: 'Verifikasi Keaslian Dokumen PDF',
        subtitle: 'Periksa QR atau kode pengesahan surat dan laporan resmi',
        category: 'Sistem & Keamanan',
        icon: Icons.verified_user_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const DocumentVerifyScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Cadangan Data Master Sekolah',
        subtitle: 'Unduh arsip cadangan data pengguna, kelas & jadwal',
        category: 'Sistem & Keamanan',
        icon: Icons.cloud_download_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminBackupScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Pengaturan Keamanan & Radius GPS',
        subtitle: 'Atur lokasi sekolah, radius presensi & kebijakan perangkat',
        category: 'Sistem & Keamanan',
        icon: Icons.tune_rounded,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const SecuritySettingsScreen(),
          ),
        ),
      ),
      VeloraCommandItem(
        title: 'Pengaturan Akun & Ubah Kata Sandi',
        subtitle: 'Keamanan akun, panduan penggunaan & bantuan',
        category: 'Sistem & Keamanan',
        icon: Icons.settings_outlined,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => SettingsMenuScreen(role: _adminRole),
          ),
        ),
      ),
    ];

    return VeloraResponsiveShell(
      selectedIndex: _currentIndex,
      onSelectedIndexChanged: _switchToTab,
      navItems: _adminNavItems,
      mobileAppBar: mobileAppBar,
      activePageTitle: _getAppBarTitle(),
      activePageSubtitle: 'SMA Negeri 2 Tondano',
      desktopTopBarActions: desktopActions,
      userName: _adminDisplayName,
      roleBadge: _adminRole == 'operator' ? 'Operator' : 'Admin',
      onProfileTap: () => _switchToTab(4),
      backgroundColor: const Color(0xFFF8FAFC),
      commandItems: adminCommandItems,
      includeDirectorySearch: true,
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
    );
  }
}

// ==========================================
// KONTEN TAB 0: BERANDA ADMIN (CLEAN LIST)
// ==========================================
class AdminHomeTab extends StatefulWidget {
  final ValueChanged<int> onNavigateTab;
  final String actorName;
  final String actorRole;

  const AdminHomeTab({
    super.key,
    required this.onNavigateTab,
    this.actorName = 'Administrator SMA Negeri 2 Tondano',
    this.actorRole = 'admin',
  });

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

      if (st == 'hadir' || st == 'terlambat') {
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

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final bool isTablet = ResponsiveLayout.isTablet(context);
    final double viewportWidth = MediaQuery.sizeOf(context).width;
    final int managementDesktopColumns = viewportWidth >= 1360 ? 4 : 2;
    final EdgeInsets contentPadding = ResponsiveLayout.pagePadding(
      context,
      verticalMobile: 16,
      verticalDesktop: 24,
    );

    final List<Widget> monitoringDesktopCards = <Widget>[
      VeloraFadeSlideIn.stagger(
        index: 0,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.fact_check_outlined,
          tone: Velora3DIconTone.primary,
          title: 'Pantau Presensi Harian',
          subtitle: monitorSubtitle,
          badgeCount: attentionToday,
          onTap: () => _openAttendanceMonitor(),
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 1,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.analytics_outlined,
          tone: Velora3DIconTone.warning,
          title: 'Analitik & Early Warning (EWS)',
          subtitle: 'Grafik tren kehadiran, siswa rawan & tindak lanjut',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AttendanceAnalyticsScreen(
                  actorRole: 'admin',
                  actorName: 'Administrator SMA Negeri 2 Tondano',
                ),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 2,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.mark_email_unread_outlined,
          tone: Velora3DIconTone.info,
          title: 'Persetujuan Izin & Sakit',
          subtitle: 'Tinjau lampiran dan setujui izin',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminLeaveApprovalScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 3,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.report_problem_outlined,
          tone: Velora3DIconTone.danger,
          title: 'Laporan Kendala',
          subtitle: issuesSubtitle,
          badgeCount: _pendingIssuesCount,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminIssueReportsScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 4,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.leaderboard_rounded,
          tone: Velora3DIconTone.success,
          title: 'Dashboard Eksekutif Sekolah',
          subtitle: 'Ringkasan makro Kepala Sekolah & laporan bulanan PDF',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const ExecutiveDashboardScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 5,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.sensor_door_rounded,
          tone: Velora3DIconTone.info,
          title: 'Presensi Gerbang & Piket',
          subtitle: 'Pemindaian QR Kartu Pelajar & log kedatangan hari ini',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const GateAttendanceScreen(piketMode: true),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 6,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.how_to_reg_rounded,
          tone: Velora3DIconTone.primary,
          title: 'Kehadiran Harian Guru',
          subtitle: 'Rekap Check-In/Out, Dinas Luar & ekspor PDF pendidik',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminTeacherAttendanceScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 7,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.directions_walk_rounded,
          tone: Velora3DIconTone.warning,
          title: 'Dispensasi & Izin Keluar',
          subtitle: 'Persetujuan izin keluar sementara & pulang awal UKS',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const GatePassScreen(staffMode: true),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 8,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.edit_calendar_rounded,
          tone: Velora3DIconTone.info,
          title: 'Verifikasi Koreksi Kehadiran',
          subtitle: 'Tinjau sanggahan status Alpa & Terlambat siswa',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AttendanceDisputeScreen(staffMode: true),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 9,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.gavel_rounded,
          tone: Velora3DIconTone.danger,
          title: 'Poin Tata Tertib & Prestasi',
          subtitle: 'Buku pelanggaran, prestasi & koordinasi BK/Orang Tua',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const DisciplinePointsScreen(staffMode: true),
              ),
            );
          },
        ),
      ),
    ];

    final List<Widget> managementDesktopCards = <Widget>[
      VeloraFadeSlideIn.stagger(
        index: 4,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.campaign_outlined,
          tone: Velora3DIconTone.info,
          title: 'Papan Pengumuman',
          subtitle: 'Siarkan info ke siswa dan guru',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminAnnouncementsScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 5,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.class_outlined,
          tone: Velora3DIconTone.primary,
          title: 'Kelola Kelas',
          subtitle: classesSubtitle,
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminClassesScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 6,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.calendar_month_outlined,
          tone: Velora3DIconTone.primary,
          title: 'Kelola Jadwal',
          subtitle: schedulesSubtitle,
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminSchedulesScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 7,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.tune_rounded,
          tone: Velora3DIconTone.neutral,
          title: 'Pengaturan Sistem',
          subtitle: securitySubtitle,
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const SecuritySettingsScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 8,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.event_note_rounded,
          tone: Velora3DIconTone.danger,
          title: 'Kalender Akademik',
          subtitle: 'Hari libur nasional, PTS/PAS & agenda sekolah',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminAcademicCalendarScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 9,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.swap_horiz_rounded,
          tone: Velora3DIconTone.info,
          title: 'Guru Pengganti',
          subtitle: 'Penugasan sementara tanpa ubah jadwal induk',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminSubstituteTeacherScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 10,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.upgrade_rounded,
          tone: Velora3DIconTone.warning,
          title: 'Kenaikan Kelas & Kelulusan',
          subtitle: 'Pindahkan rombongan belajar & tutup tahun ajaran',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminClassPromotionScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 11,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.menu_book_rounded,
          tone: Velora3DIconTone.success,
          title: 'Jurnal Mengajar',
          subtitle: 'Pantau berita acara & materi KBM seluruh guru',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const TeacherJournalScreen(adminViewAll: true),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 12,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.flag_rounded,
          tone: Velora3DIconTone.primary,
          title: 'Upacara & Ekskul',
          subtitle: 'Presensi kegiatan non-KBM via QR Kartu Pelajar',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const SchoolEventsScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 13,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.table_chart_rounded,
          tone: Velora3DIconTone.success,
          title: 'Rekap e-Rapor S/I/A',
          subtitle: 'Ekspor kehadiran format Dapodik & e-Rapor semester',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const EraporExportScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 14,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.verified_user_rounded,
          tone: Velora3DIconTone.info,
          title: 'Verifikasi Dokumen',
          subtitle: 'Periksa QR & kode pengesahan PDF resmi sekolah',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const DocumentVerifyScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 15,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.upload_file_rounded,
          tone: Velora3DIconTone.success,
          title: 'Impor Siswa Baru (PPDB)',
          subtitle: 'Unggah Excel/CSV dengan validasi & pembuatan akun',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminBulkImportScreen(),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 16,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.forum_outlined,
          tone: Velora3DIconTone.primary,
          title: 'Pesan Resmi Orang Tua',
          subtitle: 'Koordinasi terarsip sekolah dengan wali murid',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => SchoolParentInboxScreen(
                  senderRole: widget.actorRole,
                  senderName: widget.actorName,
                ),
              ),
            );
          },
        ),
      ),
      VeloraFadeSlideIn.stagger(
        index: 17,
        child: VeloraInteractiveCard.menuTile(
          icon: Icons.cloud_download_rounded,
          tone: Velora3DIconTone.neutral,
          title: 'Cadangan Data Master',
          subtitle: 'Unduh arsip cadangan data sekolah sebelum semester baru',
          compact: managementDesktopColumns == 4,
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminBackupScreen(),
              ),
            );
          },
        ),
      ),
    ];

    return RefreshIndicator(
      color: _navyPrimary,
      backgroundColor: Colors.white,
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.wide,
          padding: contentPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AcademicCalendarBanner(),
              // BARIS 1: Desktop = Split 2 Kolom (Hero flex:7 | KPI 2x2 flex:5); Mobile/Tablet = Vertikal utuh
              if (isDesktop)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 7,
                        child: _buildCompactAttendanceHero(
                          hasTodayData: hasTodayData,
                          presensiPct: presensiPct,
                          totalRecordsToday: totalRecordsToday,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 5,
                        child: _buildDesktopKpi2x2Grid(),
                      ),
                    ],
                  ),
                )
              else ...[
                _buildCompactAttendanceHero(
                  hasTodayData: hasTodayData,
                  presensiPct: presensiPct,
                  totalRecordsToday: totalRecordsToday,
                ),
                const SizedBox(height: 12),
                _buildSchoolSummaryBar(),
              ],
              SizedBox(height: isDesktop ? 24 : 20),

              // BARIS 2 — PEMANTAUAN HARIAN (Desktop/Tablet = Grid 2 Kolom; Mobile = Clean Flat List)
              _buildSectionLabel('PEMANTAUAN HARIAN'),
              const SizedBox(height: 10),
              if (isDesktop || isTablet)
                ResponsiveCardGrid(
                  mobileColumns: 1,
                  tabletColumns: 2,
                  desktopColumns: 2,
                  spacing: 12,
                  runSpacing: 12,
                  children: monitoringDesktopCards,
                )
              else
                _buildCleanListGroup(
                  children: <Widget>[
                    _buildCleanMenuRow(
                      icon: Icons.fact_check_outlined,
                      title: 'Pantau Presensi Harian',
                      subtitle: monitorSubtitle,
                      badgeCount: attentionToday,
                      badgeBg: const Color(0xFFFFFBEB),
                      badgeText: const Color(0xFFB45309),
                      onTap: () => _openAttendanceMonitor(),
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.analytics_outlined,
                      title: 'Analitik & Early Warning (EWS)',
                      subtitle:
                          'Grafik tren kehadiran, siswa rawan & tindak lanjut',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AttendanceAnalyticsScreen(
                              actorRole: 'admin',
                              actorName: 'Administrator SMA Negeri 2 Tondano',
                            ),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.mark_email_unread_outlined,
                      title: 'Persetujuan Izin & Sakit',
                      subtitle: 'Tinjau lampiran dan setujui izin',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AdminLeaveApprovalScreen(),
                          ),
                        );
                      },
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
                    _buildCleanMenuRow(
                      icon: Icons.leaderboard_rounded,
                      title: 'Dashboard Eksekutif Sekolah',
                      subtitle:
                          'Ringkasan makro Kepala Sekolah & laporan PDF',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ExecutiveDashboardScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.sensor_door_rounded,
                      title: 'Presensi Gerbang & Piket',
                      subtitle: 'Scan QR Kartu Pelajar & log kedatangan',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const GateAttendanceScreen(piketMode: true),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.how_to_reg_rounded,
                      title: 'Kehadiran Harian Guru',
                      subtitle: 'Rekap Check-In/Out & Dinas Luar pendidik',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const AdminTeacherAttendanceScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.directions_walk_rounded,
                      title: 'Dispensasi & Digital Gate Pass',
                      subtitle: 'Persetujuan izin keluar sementara saat KBM',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const GatePassScreen(staffMode: true),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.edit_calendar_rounded,
                      title: 'Verifikasi Koreksi Kehadiran',
                      subtitle: 'Tinjau sanggahan Alpa/Terlambat siswa',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const AttendanceDisputeScreen(staffMode: true),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.gavel_rounded,
                      title: 'Poin Tata Tertib & Prestasi',
                      subtitle: 'Catat pelanggaran & penghargaan siswa',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const DisciplinePointsScreen(staffMode: true),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              SizedBox(height: isDesktop ? 24 : 18),

              // BARIS 3 — MANAJEMEN SEKOLAH (Desktop >=1360 = 4 Kolom, 1024-1359 = 2x2; Tablet = 2 Kolom; Mobile = Clean Flat List)
              _buildSectionLabel('MANAJEMEN SEKOLAH'),
              const SizedBox(height: 10),
              if (isDesktop || isTablet)
                ResponsiveCardGrid(
                  mobileColumns: 1,
                  tabletColumns: 2,
                  desktopColumns: managementDesktopColumns,
                  spacing: 12,
                  runSpacing: 12,
                  children: managementDesktopCards,
                )
              else
                _buildCleanListGroup(
                  children: <Widget>[
                    _buildCleanMenuRow(
                      icon: Icons.campaign_outlined,
                      title: 'Papan Pengumuman',
                      subtitle: 'Siarkan info ke siswa dan guru',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AdminAnnouncementsScreen(),
                          ),
                        );
                      },
                    ),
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
                      icon: Icons.event_note_rounded,
                      title: 'Kalender Akademik & Libur',
                      subtitle: 'Hari libur nasional, ujian & agenda sekolah',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AdminAcademicCalendarScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.swap_horiz_rounded,
                      title: 'Guru Pengganti Sementara',
                      subtitle: 'Delegasi sesi tanpa mengubah jadwal induk',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const AdminSubstituteTeacherScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.upgrade_rounded,
                      title: 'Kenaikan Kelas & Kelulusan',
                      subtitle: 'Pindahkan rombel & tutup tahun ajaran',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AdminClassPromotionScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.menu_book_rounded,
                      title: 'Jurnal Mengajar Sekolah',
                      subtitle: 'Pantau berita acara KBM seluruh guru',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const TeacherJournalScreen(adminViewAll: true),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.upload_file_rounded,
                      title: 'Impor Massal Siswa (PPDB)',
                      subtitle: 'Unggah Excel/CSV dengan validasi baris',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AdminBulkImportScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.flag_rounded,
                      title: 'Presensi Upacara & Ekskul',
                      subtitle: 'Scan QR Kartu Pelajar kegiatan non-KBM',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SchoolEventsScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.table_chart_rounded,
                      title: 'Rekap e-Rapor / Dapodik S/I/A',
                      subtitle: 'Format semester siap ekspor Excel & PDF',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const EraporExportScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.verified_user_rounded,
                      title: 'Verifikasi Keaslian Dokumen PDF',
                      subtitle: 'Scan QR stempel laporan resmi sekolah',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DocumentVerifyScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.forum_rounded,
                      title: 'Pesan Resmi Orang Tua',
                      subtitle: 'Koordinasi terarsip sekolah & wali murid',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SchoolParentInboxScreen(
                              senderRole: widget.actorRole,
                              senderName: widget.actorName,
                            ),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.cloud_download_rounded,
                      title: 'Cadangan Data Master',
                      subtitle: 'Unduh arsip cadangan data sekolah',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AdminBackupScreen(),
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
              SizedBox(height: isDesktop ? 24 : 20),

              // 5. AKTIVITAS TERBARU
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildSectionLabel('AKTIVITAS TERBARU'),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: InkWell(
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
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildRecentActivitiesList(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopKpi2x2Grid() {
    final String siswaVal = _hasLoadedUsers ? '$_activeSiswaCount' : '-';
    final String guruVal = _hasLoadedUsers ? '$_activeGuruCount' : '-';
    final String sesiVal =
        _hasLoadedSessions ? '$_todayActiveSessionsCount' : '-';
    final String kelasVal = _hasLoadedClasses ? '$_activeClassesCount' : '7';

    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: DesktopKpiCard(
                  icon: Icons.groups_outlined,
                  iconColor: _accentBlue,
                  label: 'Siswa Aktif',
                  value: siswaVal,
                  onTap: () => widget.onNavigateTab(1),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DesktopKpiCard(
                  icon: Icons.school_outlined,
                  iconColor: const Color(0xFF0F766E),
                  label: 'Guru Aktif',
                  value: guruVal,
                  onTap: () => widget.onNavigateTab(1),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: DesktopKpiCard(
                  icon: Icons.play_lesson_outlined,
                  iconColor: _navyPrimary,
                  label: 'Sesi Hari Ini',
                  value: sesiVal,
                  onTap: () => _openAttendanceMonitor(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DesktopKpiCard(
                  icon: Icons.class_outlined,
                  iconColor: const Color(0xFF64748B),
                  label: 'Kelas Resmi',
                  value: kelasVal,
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminClassesScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text,
        style: AppTypography.groupLabel(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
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
                                  style: AppTypography.clockStatus(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: 0.88),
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
                                  style: AppTypography.heroMetric(
                                    fontSize: 30,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                captionText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.supporting(
                                  fontSize: 12.5,
                                  color: Colors.white.withValues(alpha: 0.80),
                                  height: 1.3,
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
                            style: AppTypography.subtitle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.90),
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
    final List<({String title, String subtitle, IconData icon, Velora3DIconTone tone})>
        combined = <({
      String title,
      String subtitle,
      IconData icon,
      Velora3DIconTone tone,
    })>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _latestAuditDocs) {
      final Map<String, dynamic> data = doc.data();
      final String actionText =
          (data['action'] ?? 'Aktivitas Sistem').toString();
      final String category = (data['category'] ?? 'Sistem').toString();
      final String badge = (data['badge'] ?? '').toString();
      final sem = Velora3DIconBadge.resolveActivitySemantics(
        statusOrAction: actionText,
        category: category,
        badge: badge,
      );

      combined.add((
        title: actionText,
        subtitle:
            'oleh ${data['actor_name'] ?? 'Admin'} • ${_formatRelativeOrTime(data['timestamp'] as Timestamp?)}',
        icon: sem.icon,
        tone: sem.tone,
      ));
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _latestAttendanceDocs) {
      if (combined.length >= 3) break;
      final Map<String, dynamic> data = doc.data();
      final String nama =
          (data['nama_lengkap'] ?? data['nama'] ?? 'Siswa').toString();
      final String status = (data['status'] ?? 'Hadir').toString();
      final sem = Velora3DIconBadge.resolveActivitySemantics(
        statusOrAction: status,
      );
      combined.add((
        title: 'Presensi tercatat ($status)',
        subtitle:
            'oleh $nama • ${_formatRelativeOrTime(data['waktu_absen'] as Timestamp?)}',
        icon: sem.icon,
        tone: sem.tone,
      ));
    }

    if (combined.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _cardBorder),
        ),
        child: Text(
          'Belum ada aktivitas terbaru yang tercatat di sistem.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyStyle(
            fontSize: 13,
            color: AppTypography.inkMuted,
          ),
        ),
      );
    }

    final List<({String title, String subtitle, IconData icon, Velora3DIconTone tone})>
        topItems = combined.take(3).toList();

    return _buildCleanListGroup(
      children: topItems.map((item) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              hoverColor: const Color(0xFFF8FAFC),
              onTap: () => widget.onNavigateTab(3),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    Velora3DIconBadge(
                      icon: item.icon,
                      tone: item.tone,
                      size: Velora3DIconSize.medium,
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.dataValue(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTypography.inkHeading,
                              height: 1.28,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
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
        );
      }).toList(),
    );
  }
}
