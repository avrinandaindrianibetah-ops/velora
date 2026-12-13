import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../widgets/common/academic_calendar_banner.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_academic_card.dart';
import '../../widgets/common/velora_command_palette.dart';
import '../../widgets/common/velora_desktop_components.dart';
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
            tooltip: 'Pengaturan',
            icon: const Icon(
              Icons.settings_outlined,
              color: Colors.white,
              size: 22,
            ),
            onPressed: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsMenuScreen(
                  role: _adminRole,
                  uid: FirebaseAuth.instance.currentUser?.uid,
                  nama: _adminDisplayName,
                ),
              ),
            ),
          ),
      ],
    );

    final List<Widget> desktopActions = <Widget>[
      if (_currentIndex == 2)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _navyPrimary,
            side: const BorderSide(color: AppColors.border),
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
            side: const BorderSide(color: AppColors.border),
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
            backgroundColor: AppColors.surfaceSubtle,
            side: const BorderSide(color: AppColors.border),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            minimumSize: const Size(0, 36),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          onPressed: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => SettingsMenuScreen(
                role: _adminRole,
                uid: FirebaseAuth.instance.currentUser?.uid,
                nama: _adminDisplayName,
              ),
            ),
          ),
          icon: const Icon(
            Icons.settings_outlined,
            size: 16,
            color: AppColors.cobalt,
          ),
          label: Text(
            'Pengaturan',
            style: AppTypography.subtitle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _navyPrimary,
            ),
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

    final List<VeloraSidebarShortcutSection> adminSidebarSections =
        <VeloraSidebarShortcutSection>[
      VeloraSidebarShortcutSection(
        title: 'OPERASIONAL',
        items: <VeloraSidebarShortcutItem>[
          VeloraSidebarShortcutItem(
            label: 'Pantau Presensi',
            icon: Icons.fact_check_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminAttendanceMonitorScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Persetujuan Izin',
            icon: Icons.assignment_turned_in_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminLeaveApprovalScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Presensi Gerbang',
            icon: Icons.sensor_door_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const GateAttendanceScreen(piketMode: true),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Kehadiran Guru',
            icon: Icons.how_to_reg_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminTeacherAttendanceScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Dispensasi Keluar',
            icon: Icons.directions_walk_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const GatePassScreen(staffMode: true),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Koreksi Kehadiran',
            icon: Icons.edit_calendar_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AttendanceDisputeScreen(staffMode: true),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Analitik & EWS',
            icon: Icons.analytics_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => AttendanceAnalyticsScreen(
                  actorRole: _adminRole,
                  actorName: _adminDisplayName,
                ),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Ringkasan Pimpinan',
            icon: Icons.leaderboard_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const ExecutiveDashboardScreen(),
              ),
            ),
          ),
        ],
      ),
      VeloraSidebarShortcutSection(
        title: 'AKADEMIK',
        items: <VeloraSidebarShortcutItem>[
          VeloraSidebarShortcutItem(
            label: 'Kelas & Wali Kelas',
            icon: Icons.class_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminClassesScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Jadwal Pelajaran',
            icon: Icons.schedule_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminSchedulesScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Kalender Akademik',
            icon: Icons.event_note_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminAcademicCalendarScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Guru Pengganti',
            icon: Icons.swap_horiz_rounded,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminSubstituteTeacherScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Jurnal Mengajar',
            icon: Icons.menu_book_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const TeacherJournalScreen(adminViewAll: true),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Rekap e-Rapor',
            icon: Icons.table_chart_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const EraporExportScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Kenaikan Kelas',
            icon: Icons.upgrade_rounded,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminClassPromotionScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Impor Siswa PPDB',
            icon: Icons.upload_file_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminBulkImportScreen(),
              ),
            ),
          ),
        ],
      ),
      VeloraSidebarShortcutSection(
        title: 'KESISWAAN & SISTEM',
        items: <VeloraSidebarShortcutItem>[
          VeloraSidebarShortcutItem(
            label: 'Poin & Prestasi',
            icon: Icons.gavel_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const DisciplinePointsScreen(staffMode: true),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Upacara & Ekskul',
            icon: Icons.flag_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const SchoolEventsScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Pengumuman',
            icon: Icons.campaign_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminAnnouncementsScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Pesan Orang Tua',
            icon: Icons.forum_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => SchoolParentInboxScreen(
                  senderRole: _adminRole,
                  senderName: _adminDisplayName,
                ),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Laporan Kendala',
            icon: Icons.support_agent_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminIssueReportsScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Verifikasi PDF',
            icon: Icons.verified_user_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const DocumentVerifyScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Cadangan Data',
            icon: Icons.cloud_download_outlined,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminBackupScreen(),
              ),
            ),
          ),
          VeloraSidebarShortcutItem(
            label: 'Pengaturan Sistem',
            icon: Icons.tune_rounded,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const SecuritySettingsScreen(),
              ),
            ),
          ),
        ],
      ),
    ];

    return VeloraResponsiveShell(
      selectedIndex: _currentIndex,
      onSelectedIndexChanged: _switchToTab,
      navItems: _adminNavItems,
      sidebarSections: adminSidebarSections,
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
  int _selectedDirectoryTab = 0;
  String _desktopModuleCategory = 'Operasional';
  String _desktopModuleSearch = '';
  bool _desktopCardView = true;
  final TextEditingController _moduleSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _bindRealtimeStreams();
  }

  @override
  void dispose() {
    _moduleSearchCtrl.dispose();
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

    _leaveSub = _db
        .collection('izin')
        .orderBy('createdAt', descending: true)
        .limit(300)
        .snapshots()
        .listen(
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

    _issuesSub = _db
        .collection('issue_reports')
        .orderBy('createdAt', descending: true)
        .limit(150)
        .snapshots()
        .listen(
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
      final String verifLower = (data['status_verifikasi'] ??
              data['statusVerifikasi'] ??
              data['status_pengajuan'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (verifLower == 'ditolak' || (fromLeave && verifLower == 'menunggu')) {
        return;
      }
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
      monitorSubtitle = 'Rekap kehadiran harian seluruh kelas';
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
    final EdgeInsets contentPadding = ResponsiveLayout.pagePadding(
      context,
      verticalMobile: 16,
      verticalDesktop: 22,
    );

    final String academicYearLabel =
        'Tahun Ajaran ${AcademicYearHelper.getCurrentAcademicYear()}';

    final List<({
      String title,
      String subtitle,
      String footer,
      String category,
      IconData icon,
      VeloraAcademicTone tone,
      VeloraBannerPattern pattern,
      int badge,
      VoidCallback onTap,
    })> portalModules = <({
      String title,
      String subtitle,
      String footer,
      String category,
      IconData icon,
      VeloraAcademicTone tone,
      VeloraBannerPattern pattern,
      int badge,
      VoidCallback onTap,
    })>[
      (
        title: 'Pantau Presensi Harian',
        subtitle: monitorSubtitle,
        footer: academicYearLabel,
        category: 'Operasional',
        icon: Icons.fact_check_outlined,
        tone: VeloraAcademicTone.navy,
        pattern: VeloraBannerPattern.circles,
        badge: attentionToday,
        onTap: () => _openAttendanceMonitor(),
      ),
      (
        title: 'Persetujuan Izin & Sakit',
        subtitle: 'Verifikasi surat izin siswa & pengajuan wali murid',
        footer: 'Alur persetujuan harian',
        category: 'Operasional',
        icon: Icons.assignment_turned_in_outlined,
        tone: VeloraAcademicTone.steel,
        pattern: VeloraBannerPattern.facets,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminLeaveApprovalScreen(),
          ),
        ),
      ),
      (
        title: 'Presensi Gerbang & Piket',
        subtitle: 'Pemindaian QR Kartu Pelajar & catatan tiba/pulang',
        footer: 'Meja piket gerbang',
        category: 'Operasional',
        icon: Icons.sensor_door_outlined,
        tone: VeloraAcademicTone.teal,
        pattern: VeloraBannerPattern.tiles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const GateAttendanceScreen(piketMode: true),
          ),
        ),
      ),
      (
        title: 'Kehadiran Harian Guru',
        subtitle: 'Rekap Check-In/Out, dinas luar & unduh laporan PDF',
        footer: _hasLoadedUsers ? '$_activeGuruCount guru aktif' : 'Pendidik',
        category: 'Operasional',
        icon: Icons.how_to_reg_outlined,
        tone: VeloraAcademicTone.emerald,
        pattern: VeloraBannerPattern.waves,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminTeacherAttendanceScreen(),
          ),
        ),
      ),
      (
        title: 'Analitik & Pembinaan Dini (EWS)',
        subtitle: 'Tren kehadiran, deteksi siswa rawan & surat panggilan',
        footer: 'Sistem peringatan dini',
        category: 'Operasional',
        icon: Icons.analytics_outlined,
        tone: VeloraAcademicTone.amber,
        pattern: VeloraBannerPattern.facets,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => AttendanceAnalyticsScreen(
              actorRole: widget.actorRole,
              actorName: widget.actorName,
            ),
          ),
        ),
      ),
      (
        title: 'Laporan Kendala Teknis',
        subtitle: issuesSubtitle,
        footer: _pendingIssuesCount > 0 ? 'Perlu tindak lanjut' : 'Terkendali',
        category: 'Operasional',
        icon: Icons.support_agent_outlined,
        tone: VeloraAcademicTone.rose,
        pattern: VeloraBannerPattern.circles,
        badge: _pendingIssuesCount,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminIssueReportsScreen(),
          ),
        ),
      ),
      (
        title: 'Dispensasi & Izin Keluar',
        subtitle: 'Persetujuan izin keluar sementara & pulang awal UKS',
        footer: 'Digital Gate Pass QR',
        category: 'Operasional',
        icon: Icons.directions_walk_outlined,
        tone: VeloraAcademicTone.indigo,
        pattern: VeloraBannerPattern.tiles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const GatePassScreen(staffMode: true),
          ),
        ),
      ),
      (
        title: 'Verifikasi Koreksi Kehadiran',
        subtitle: 'Tinjau sanggahan status Alpa & Terlambat siswa',
        footer: 'Koreksi data absensi',
        category: 'Operasional',
        icon: Icons.edit_calendar_outlined,
        tone: VeloraAcademicTone.steel,
        pattern: VeloraBannerPattern.waves,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AttendanceDisputeScreen(staffMode: true),
          ),
        ),
      ),
      (
        title: 'Ringkasan Pimpinan',
        subtitle: 'Rekap eksekutif Kepala Sekolah & laporan bulanan PDF',
        footer: academicYearLabel,
        category: 'Operasional',
        icon: Icons.leaderboard_outlined,
        tone: VeloraAcademicTone.navy,
        pattern: VeloraBannerPattern.facets,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const ExecutiveDashboardScreen(),
          ),
        ),
      ),
      // AKADEMIK
      (
        title: 'Kelola Kelas & Wali Kelas',
        subtitle: classesSubtitle,
        footer: 'Rombongan belajar resmi',
        category: 'Akademik',
        icon: Icons.class_outlined,
        tone: VeloraAcademicTone.navy,
        pattern: VeloraBannerPattern.circles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(builder: (_) => const AdminClassesScreen()),
        ),
      ),
      (
        title: 'Kelola Jadwal Pelajaran',
        subtitle: schedulesSubtitle,
        footer: academicYearLabel,
        category: 'Akademik',
        icon: Icons.calendar_month_outlined,
        tone: VeloraAcademicTone.steel,
        pattern: VeloraBannerPattern.tiles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(builder: (_) => const AdminSchedulesScreen()),
        ),
      ),
      (
        title: 'Kalender Akademik & Libur',
        subtitle: 'Hari libur nasional, PTS/PAS & agenda sekolah',
        footer: academicYearLabel,
        category: 'Akademik',
        icon: Icons.event_note_outlined,
        tone: VeloraAcademicTone.rose,
        pattern: VeloraBannerPattern.facets,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminAcademicCalendarScreen(),
          ),
        ),
      ),
      (
        title: 'Guru Pengganti Sementara',
        subtitle: 'Delegasi jadwal mengajar tanpa mengubah jadwal induk',
        footer: 'Penugasan harian',
        category: 'Akademik',
        icon: Icons.swap_horiz_rounded,
        tone: VeloraAcademicTone.teal,
        pattern: VeloraBannerPattern.waves,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminSubstituteTeacherScreen(),
          ),
        ),
      ),
      (
        title: 'Jurnal Mengajar Guru',
        subtitle: 'Pantau berita acara & materi KBM seluruh pendidik',
        footer: 'Rekap berita acara',
        category: 'Akademik',
        icon: Icons.menu_book_outlined,
        tone: VeloraAcademicTone.emerald,
        pattern: VeloraBannerPattern.circles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const TeacherJournalScreen(adminViewAll: true),
          ),
        ),
      ),
      (
        title: 'Rekap e-Rapor / Dapodik',
        subtitle: 'Ekspor S/I/A semester dalam format Excel & PDF resmi',
        footer: 'Format resmi sekolah',
        category: 'Akademik',
        icon: Icons.table_chart_outlined,
        tone: VeloraAcademicTone.indigo,
        pattern: VeloraBannerPattern.tiles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(builder: (_) => const EraporExportScreen()),
        ),
      ),
      (
        title: 'Kenaikan Kelas & Kelulusan',
        subtitle: 'Pindahkan rombongan belajar & tutup tahun ajaran',
        footer: 'Administrasi akhir tahun',
        category: 'Akademik',
        icon: Icons.upgrade_rounded,
        tone: VeloraAcademicTone.amber,
        pattern: VeloraBannerPattern.facets,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminClassPromotionScreen(),
          ),
        ),
      ),
      // KESISWAAN & SISTEM
      (
        title: 'Buku Poin Tata Tertib & Prestasi',
        subtitle: 'Catat pembinaan kedisiplinan & penghargaan siswa',
        footer: 'Terhubung ke Orang Tua',
        category: 'Kesiswaan & Sistem',
        icon: Icons.gavel_outlined,
        tone: VeloraAcademicTone.amber,
        pattern: VeloraBannerPattern.facets,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const DisciplinePointsScreen(staffMode: true),
          ),
        ),
      ),
      (
        title: 'Presensi Upacara & Ekskul',
        subtitle: 'Catat kehadiran upacara & kegiatan non-KBM via QR',
        footer: 'Kegiatan kesiswaan',
        category: 'Kesiswaan & Sistem',
        icon: Icons.flag_outlined,
        tone: VeloraAcademicTone.navy,
        pattern: VeloraBannerPattern.waves,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(builder: (_) => const SchoolEventsScreen()),
        ),
      ),
      (
        title: 'Papan Pengumuman Sekolah',
        subtitle: 'Siarkan pengumuman resmi ke guru, siswa & orang tua',
        footer: 'Siaran institusi',
        category: 'Kesiswaan & Sistem',
        icon: Icons.campaign_outlined,
        tone: VeloraAcademicTone.steel,
        pattern: VeloraBannerPattern.circles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminAnnouncementsScreen(),
          ),
        ),
      ),
      (
        title: 'Pesan Resmi Orang Tua',
        subtitle: 'Komunikasi terarsip antara sekolah dan wali murid',
        footer: 'Kotak pesan resmi',
        category: 'Kesiswaan & Sistem',
        icon: Icons.forum_outlined,
        tone: VeloraAcademicTone.teal,
        pattern: VeloraBannerPattern.tiles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => SchoolParentInboxScreen(
              senderRole: widget.actorRole,
              senderName: widget.actorName,
            ),
          ),
        ),
      ),
      (
        title: 'Impor Massal Siswa (PPDB)',
        subtitle: 'Unggah Excel/CSV dengan validasi & pembuatan akun',
        footer: 'Penerimaan siswa baru',
        category: 'Kesiswaan & Sistem',
        icon: Icons.upload_file_outlined,
        tone: VeloraAcademicTone.emerald,
        pattern: VeloraBannerPattern.facets,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminBulkImportScreen(),
          ),
        ),
      ),
      (
        title: 'Verifikasi Dokumen PDF',
        subtitle: 'Periksa QR & kode pengesahan surat laporan resmi',
        footer: 'Keaslian dokumen',
        category: 'Kesiswaan & Sistem',
        icon: Icons.verified_user_outlined,
        tone: VeloraAcademicTone.indigo,
        pattern: VeloraBannerPattern.circles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(builder: (_) => const DocumentVerifyScreen()),
        ),
      ),
      (
        title: 'Cadangan Data Master',
        subtitle: 'Unduh arsip cadangan data pengguna, kelas & jadwal',
        footer: 'Arsip keamanan data',
        category: 'Kesiswaan & Sistem',
        icon: Icons.cloud_download_outlined,
        tone: VeloraAcademicTone.slate,
        pattern: VeloraBannerPattern.tiles,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(builder: (_) => const AdminBackupScreen()),
        ),
      ),
      (
        title: 'Pengaturan Keamanan & GPS',
        subtitle: securitySubtitle,
        footer: 'Konfigurasi sistem',
        category: 'Kesiswaan & Sistem',
        icon: Icons.tune_rounded,
        tone: VeloraAcademicTone.slate,
        pattern: VeloraBannerPattern.waves,
        badge: 0,
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const SecuritySettingsScreen(),
          ),
        ),
      ),
    ];

    final String modQuery = _desktopModuleSearch.trim().toLowerCase();
    final filteredModules = portalModules.where((m) {
      if (modQuery.isNotEmpty) {
        return m.title.toLowerCase().contains(modQuery) ||
            m.subtitle.toLowerCase().contains(modQuery) ||
            m.category.toLowerCase().contains(modQuery);
      }
      if (_desktopModuleCategory == 'Semua') return true;
      return m.category == _desktopModuleCategory;
    }).toList();

    final Widget followUpPanel = _buildCleanListGroup(
      children: <Widget>[
        _buildCleanMenuRow(
          icon: Icons.support_agent_outlined,
          title: 'Laporan Kendala Teknis',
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
          icon: Icons.edit_calendar_outlined,
          title: 'Verifikasi Koreksi Kehadiran',
          subtitle: 'Tinjau sanggahan status Alpa & Terlambat',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const AttendanceDisputeScreen(staffMode: true),
              ),
            );
          },
        ),
        _buildCleanMenuRow(
          icon: Icons.directions_walk_outlined,
          title: 'Dispensasi & Izin Keluar',
          subtitle: 'Persetujuan izin keluar sementara saat KBM',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const GatePassScreen(staffMode: true),
              ),
            );
          },
        ),
        _buildCleanMenuRow(
          icon: Icons.analytics_outlined,
          title: 'Analitik & Early Warning (EWS)',
          subtitle: 'Tren kehadiran, siswa rawan & surat panggilan',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => AttendanceAnalyticsScreen(
                  actorRole: widget.actorRole,
                  actorName: widget.actorName,
                ),
              ),
            );
          },
        ),
        _buildCleanMenuRow(
          icon: Icons.leaderboard_outlined,
          title: 'Ringkasan Pimpinan (Eksekutif)',
          subtitle: 'Rekap makro Kepala Sekolah & laporan PDF',
          onTap: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(
                builder: (_) => const ExecutiveDashboardScreen(),
              ),
            );
          },
        ),
      ],
    );

    final Widget moduleDirectoryPanel = _buildModuleDirectoryCard(
      classesSubtitle: classesSubtitle,
      schedulesSubtitle: schedulesSubtitle,
      securitySubtitle: securitySubtitle,
    );

    final Widget activityHeader = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _buildSectionLabel('AKTIVITAS & AUDIT TERBARU'),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => widget.onNavigateTab(3),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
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
    );

    return RefreshIndicator(
      color: _navyPrimary,
      backgroundColor: Colors.white,
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.wide,
          maxWidthOverride: isDesktop ? 1180 : null,
          padding: contentPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AcademicCalendarBanner(),

              // DESKTOP: Tata Letak Portal Akademik Terpusat (terinspirasi LMS PTIK UNIMA)
              if (isDesktop) ...[
                // 1. Lembar Ringkasan Kehadiran & KPI Utama
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 7,
                        child: _buildDesktopAttendanceOverviewCard(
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
                ),
                const SizedBox(height: 20),

                // 2. Lembar Putih Portal Akademik: Filter + Grid Kartu Geometris 3-Kolom
                VeloraPortalSheet(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Layanan & Modul Sekolah',
                                  style: AppTypography.sectionTitle(
                                    fontSize: 17,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$academicYearLabel • Pilih kategori atau cari modul operasional VELORA',
                                  style: AppTypography.supporting(
                                    fontSize: 12.5,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Pengalih Tampilan Kartu / Daftar (gaya `Kartu ▾` portal LMS)
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: const <ButtonSegment<bool>>[
                              ButtonSegment<bool>(
                                value: true,
                                label: Text('Kartu'),
                                icon: Icon(Icons.grid_view_outlined, size: 15),
                              ),
                              ButtonSegment<bool>(
                                value: false,
                                label: Text('Daftar'),
                                icon: Icon(Icons.view_list_outlined, size: 15),
                              ),
                            ],
                            selected: <bool>{_desktopCardView},
                            onSelectionChanged: (Set<bool> val) =>
                                setState(() => _desktopCardView = val.first),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Bilah Filter Kategori + Pencarian Langsung (bergaya LMS PTIK UNIMA)
                      Row(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: <String>[
                                  'Operasional',
                                  'Akademik',
                                  'Kesiswaan & Sistem',
                                  'Semua',
                                ].map((String cat) {
                                  final bool selected =
                                      _desktopModuleCategory == cat &&
                                          modQuery.isEmpty;
                                  final int catCount = cat == 'Semua'
                                      ? portalModules.length
                                      : portalModules
                                          .where((m) => m.category == cat)
                                          .length;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      showCheckmark: false,
                                      selected: selected,
                                      label: Text('$cat ($catCount)'),
                                      onSelected: (_) => setState(() {
                                        _desktopModuleCategory = cat;
                                        if (_desktopModuleSearch.isNotEmpty) {
                                          _moduleSearchCtrl.clear();
                                          _desktopModuleSearch = '';
                                        }
                                      }),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          SizedBox(
                            width: 280,
                            height: 38,
                            child: TextField(
                              controller: _moduleSearchCtrl,
                              onChanged: (v) =>
                                  setState(() => _desktopModuleSearch = v),
                              style: AppTypography.body(fontSize: 13),
                              decoration: InputDecoration(
                                hintText: 'Pencarian modul...',
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  size: 18,
                                  color: AppTypography.inkMuted,
                                ),
                                suffixIcon: _desktopModuleSearch.isNotEmpty
                                    ? IconButton(
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 16,
                                        ),
                                        onPressed: () {
                                          _moduleSearchCtrl.clear();
                                          setState(
                                            () => _desktopModuleSearch = '',
                                          );
                                        },
                                      )
                                    : null,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      if (filteredModules.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Center(
                            child: Text(
                              'Tidak ada modul yang cocok dengan "$_desktopModuleSearch".',
                              style: AppTypography.supporting(
                                fontSize: 13.5,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ),
                        )
                      else if (_desktopCardView)
                        ResponsiveCardGrid(
                          mobileColumns: 1,
                          tabletColumns: 2,
                          desktopColumns: 3,
                          spacing: 16,
                          runSpacing: 16,
                          children: filteredModules
                              .map(
                                (m) => VeloraAcademicCoverCard(
                                  title: m.title,
                                  subtitle: m.subtitle,
                                  footerText: m.footer,
                                  categoryLabel: _desktopModuleCategory == 'Semua'
                                      ? m.category
                                      : null,
                                  icon: m.icon,
                                  tone: m.tone,
                                  pattern: m.pattern,
                                  badgeCount: m.badge,
                                  onTap: m.onTap,
                                ),
                              )
                              .toList(),
                        )
                      else
                        _buildCleanListGroup(
                          children: filteredModules
                              .map(
                                (m) => _buildCleanMenuRow(
                                  icon: m.icon,
                                  title: m.title,
                                  subtitle: m.subtitle,
                                  badgeCount: m.badge,
                                  onTap: m.onTap,
                                ),
                              )
                              .toList(),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 3. Lembar Aktivitas & Audit Terbaru
                VeloraPortalSheet(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      activityHeader,
                      const SizedBox(height: 12),
                      _buildRecentActivitiesList(maxItems: 5),
                    ],
                  ),
                ),
              ] else ...[
                _buildCompactAttendanceHero(
                  hasTodayData: hasTodayData,
                  presensiPct: presensiPct,
                  totalRecordsToday: totalRecordsToday,
                ),
                const SizedBox(height: 12),
                _buildSchoolSummaryBar(),
                const SizedBox(height: 20),
                _buildSectionLabel('OPERASIONAL HARIAN'),
                const SizedBox(height: 10),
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
                      icon: Icons.assignment_turned_in_outlined,
                      title: 'Persetujuan Izin & Sakit',
                      subtitle: 'Verifikasi surat izin siswa & wali murid',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AdminLeaveApprovalScreen(),
                          ),
                        );
                      },
                    ),
                    _buildCleanMenuRow(
                      icon: Icons.sensor_door_outlined,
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
                      icon: Icons.how_to_reg_outlined,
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
                  ],
                ),
                const SizedBox(height: 18),
                _buildSectionLabel('PERLU TINDAK LANJUT'),
                const SizedBox(height: 10),
                followUpPanel,
                const SizedBox(height: 18),
                _buildSectionLabel('DIREKTORI MODUL SEKOLAH'),
                const SizedBox(height: 10),
                moduleDirectoryPanel,
                const SizedBox(height: 20),
                activityHeader,
                const SizedBox(height: 8),
                _buildRecentActivitiesList(maxItems: 4),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopAttendanceOverviewCard({
    required bool hasTodayData,
    required double presensiPct,
    required int totalRecordsToday,
  }) {
    final String mainPercentage = hasTodayData
        ? '${presensiPct.toStringAsFixed(1).replaceAll('.', ',')}%'
        : '—';
    final String captionText = hasTodayData
        ? '$_hadirToday hadir dari $totalRecordsToday presensi tercatat hari ini'
        : 'Belum ada data presensi yang masuk hari ini';

    final int hadirFlex = hasTodayData ? (_hadirToday * 100 ~/ totalRecordsToday).clamp(0, 100) : 0;
    final int izinFlex = hasTodayData ? (_izinSakitToday * 100 ~/ totalRecordsToday).clamp(0, 100) : 0;
    final int alpaFlex = hasTodayData ? (_alpaToday * 100 ~/ totalRecordsToday).clamp(0, 100) : 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x140B1F4B),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: AppColors.brandHeroGradient,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  height: 3,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[
                        Color(0xFF38BDF8),
                        Color(0xFF0EA5E9),
                        Color(0xFF60A5FA),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'RINGKASAN KEHADIRAN HARI INI',
                                  style: AppTypography.groupLabel(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFBAE6FD),
                                    letterSpacing: 0.65,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Diperbarui ${_formatWitaClock(_lastSyncedAt)}',
                                  style: AppTypography.bodyStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.12),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.30),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            onPressed: () => _openAttendanceMonitor(),
                            icon:
                                const Icon(Icons.open_in_new_rounded, size: 14),
                            label: Text(
                              'Pantau Presensi',
                              style: AppTypography.subtitle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            mainPercentage,
                            style: AppTypography.heroMetric(
                              fontSize: 38,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              captionText,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.supporting(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.86),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 8,
                          child: hasTodayData
                              ? Row(
                                  children: [
                                    if (hadirFlex > 0)
                                      Expanded(
                                        flex: hadirFlex,
                                        child: Container(
                                          color: const Color(0xFF34D399),
                                        ),
                                      ),
                                    if (izinFlex > 0)
                                      Expanded(
                                        flex: izinFlex,
                                        child: Container(
                                          color: const Color(0xFFFBBF24),
                                        ),
                                      ),
                                    if (alpaFlex > 0)
                                      Expanded(
                                        flex: alpaFlex,
                                        child: Container(
                                          color: const Color(0xFFF87171),
                                        ),
                                      ),
                                    if (hadirFlex + izinFlex + alpaFlex == 0)
                                      Expanded(
                                        child: Container(
                                          color: Colors.white
                                              .withValues(alpha: 0.22),
                                        ),
                                      ),
                                  ],
                                )
                              : Container(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildDesktopOverviewStatCell(
                    label: 'Hadir',
                    count: _hadirToday,
                    dotColor: const Color(0xFF059669),
                    onTap: () =>
                        _openAttendanceMonitor(initialStatusFilter: 'Hadir'),
                  ),
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AppColors.border,
                ),
                Expanded(
                  child: _buildDesktopOverviewStatCell(
                    label: 'Izin / Sakit',
                    count: _izinSakitToday,
                    dotColor: const Color(0xFFD97706),
                    onTap: () => _openAttendanceMonitor(
                      initialStatusFilter: 'Izin / Sakit',
                    ),
                  ),
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AppColors.border,
                ),
                Expanded(
                  child: _buildDesktopOverviewStatCell(
                    label: 'Alpa',
                    count: _alpaToday,
                    dotColor: const Color(0xFFDC2626),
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

  Widget _buildDesktopOverviewStatCell({
    required String label,
    required int count,
    required Color dotColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        hoverColor: dotColor.withValues(alpha: 0.06),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTypography.inkSecondary,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: dotColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  '$count',
                  style: AppTypography.tabularNumStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: dotColor,
                    useDisplayFont: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModuleDirectoryCard({
    required String classesSubtitle,
    required String schedulesSubtitle,
    required String securitySubtitle,
  }) {
    const List<String> tabLabels = <String>['Akademik', 'Kesiswaan', 'Sistem'];

    final List<Widget> activeRows;
    if (_selectedDirectoryTab == 0) {
      activeRows = <Widget>[
        _buildCleanMenuRow(
          icon: Icons.class_outlined,
          title: 'Kelola Kelas & Wali Kelas',
          subtitle: classesSubtitle,
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(builder: (_) => const AdminClassesScreen()),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.calendar_month_outlined,
          title: 'Kelola Jadwal Pelajaran',
          subtitle: schedulesSubtitle,
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const AdminSchedulesScreen(),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.event_note_outlined,
          title: 'Kalender Akademik & Libur',
          subtitle: 'Hari libur nasional, ujian & agenda sekolah',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const AdminAcademicCalendarScreen(),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.swap_horiz_rounded,
          title: 'Guru Pengganti Sementara',
          subtitle: 'Delegasi jadwal tanpa ubah jadwal induk',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const AdminSubstituteTeacherScreen(),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.menu_book_outlined,
          title: 'Jurnal Mengajar Guru',
          subtitle: 'Pantau berita acara KBM seluruh pendidik',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const TeacherJournalScreen(adminViewAll: true),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.table_chart_outlined,
          title: 'Rekap e-Rapor / Dapodik S/I/A',
          subtitle: 'Format semester siap ekspor Excel & PDF',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(builder: (_) => const EraporExportScreen()),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.upgrade_rounded,
          title: 'Kenaikan Kelas & Kelulusan',
          subtitle: 'Pindahkan rombel & tutup tahun ajaran',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const AdminClassPromotionScreen(),
            ),
          ),
        ),
      ];
    } else if (_selectedDirectoryTab == 1) {
      activeRows = <Widget>[
        _buildCleanMenuRow(
          icon: Icons.gavel_outlined,
          title: 'Buku Poin Tata Tertib & Prestasi',
          subtitle: 'Catat pelanggaran & penghargaan siswa',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const DisciplinePointsScreen(staffMode: true),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.flag_outlined,
          title: 'Presensi Upacara & Ekskul',
          subtitle: 'Scan QR Kartu Pelajar kegiatan non-KBM',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(builder: (_) => const SchoolEventsScreen()),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.campaign_outlined,
          title: 'Papan Pengumuman Sekolah',
          subtitle: 'Siarkan pengumuman ke siswa, guru & orang tua',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const AdminAnnouncementsScreen(),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.forum_outlined,
          title: 'Pesan Resmi Orang Tua',
          subtitle: 'Koordinasi terarsip sekolah & wali murid',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => SchoolParentInboxScreen(
                senderRole: widget.actorRole,
                senderName: widget.actorName,
              ),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.upload_file_outlined,
          title: 'Impor Massal Siswa (PPDB)',
          subtitle: 'Unggah Excel/CSV beserta pembuatan akun',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const AdminBulkImportScreen(),
            ),
          ),
        ),
      ];
    } else {
      activeRows = <Widget>[
        _buildCleanMenuRow(
          icon: Icons.tune_rounded,
          title: 'Pengaturan Keamanan & Radius GPS',
          subtitle: securitySubtitle,
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const SecuritySettingsScreen(),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.verified_user_outlined,
          title: 'Verifikasi Keaslian Dokumen PDF',
          subtitle: 'Periksa QR & kode stempel laporan resmi',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => const DocumentVerifyScreen(),
            ),
          ),
        ),
        _buildCleanMenuRow(
          icon: Icons.cloud_download_outlined,
          title: 'Cadangan Data Master Sekolah',
          subtitle: 'Unduh arsip cadangan data sebelum semester baru',
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(builder: (_) => const AdminBackupScreen()),
          ),
        ),
      ];
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(bottom: BorderSide(color: _dividerColor)),
            ),
            child: Row(
              children: List<Widget>.generate(tabLabels.length, (int i) {
                final bool selected = _selectedDirectoryTab == i;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i < tabLabels.length - 1 ? 6 : 0),
                    child: Material(
                      color: selected ? _navyPrimary : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _selectedDirectoryTab = i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            tabLabels[i],
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.subtitle(
                              fontSize: 12,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w500,
                              color: selected
                                  ? Colors.white
                                  : AppTypography.inkMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          for (int i = 0; i < activeRows.length; i++) ...[
            activeRows[i],
            if (i < activeRows.length - 1)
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

  Widget _buildDesktopKpi2x2Grid() {
    final String siswaVal = _hasLoadedUsers ? '$_activeSiswaCount' : '-';
    final String guruVal = _hasLoadedUsers ? '$_activeGuruCount' : '-';
    final String sesiVal =
        _hasLoadedSessions ? '$_todayActiveSessionsCount' : '-';
    final String kelasVal = _hasLoadedClasses ? '$_activeClassesCount' : '-';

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
                  iconColor: AppColors.skyAccent,
                  label: 'Sesi Hari Ini',
                  value: sesiVal,
                  onTap: () => _openAttendanceMonitor(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DesktopKpiCard(
                  icon: Icons.class_outlined,
                  iconColor: const Color(0xFF4338CA),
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
        gradient: AppColors.brandHeroGradient,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x220B1F4B),
            blurRadius: 12,
            offset: Offset(0, 4),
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
                    // Baris Atas: Label kiri + Waktu pembaruan kanan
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
                        Text(
                          _formatWitaClock(_lastSyncedAt),
                          style: AppTypography.clockStatus(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.78),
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
        borderRadius: BorderRadius.circular(12),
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

  Widget _buildRecentActivitiesList({int maxItems = 3}) {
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
      if (combined.length >= maxItems) break;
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
          borderRadius: BorderRadius.circular(12),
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
        topItems = combined.take(maxItems).toList();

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
