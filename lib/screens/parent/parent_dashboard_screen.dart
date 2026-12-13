import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/class_service.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/fcm_service.dart';
import '../../services/gate_attendance_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/academic_calendar_banner.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/student_attendance_history_widgets.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_command_palette.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_motion.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import '../../widgets/common/velora_responsive_shell.dart';
import '../shared/discipline_points_screen.dart';
import '../shared/school_parent_inbox_screen.dart';
import '../shared/settings_menu_screen.dart';

class ParentDashboardScreen extends StatefulWidget {
  const ParentDashboardScreen({super.key});

  @override
  State<ParentDashboardScreen> createState() => _ParentDashboardScreenState();
}

class _ParentDashboardScreenState extends State<ParentDashboardScreen> {
  int _currentIndex = 0;
  String _selectedHistoryFilter = 'Semua';

  static const Color navyDark = Color(0xFF0B1F4B);
  static const Color brightBlue = Color(0xFF1E5AA8);
  static const Color bgSoft = Color(0xFFF8FAFC);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color orangeWarning = Color(0xFFF59E0B);
  static const Color redDanger = Color(0xFFDC2626);

  String _parentUid = '';
  String _parentName = 'Orang Tua / Wali';
  String _parentEmail = '';
  String _studentNisn = '';
  String _studentId = '';
  String _studentName = 'Siswa';
  String _studentClass = '-';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadParentAndStudentData();
  }

  static String _firstNonEmpty(List<dynamic> candidates) {
    for (final dynamic value in candidates) {
      final String text = (value ?? '').toString().trim();
      if (text.isNotEmpty && text != '-') {
        return text;
      }
    }
    return '';
  }

  Future<void> _loadParentAndStudentData() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      _parentUid = user.uid;
      _parentEmail = user.email ?? '';

      String resolvedParentName = 'Orang Tua / Wali';
      String resolvedNisn = '';
      String resolvedChildUid = '';

      final DocumentSnapshot<Map<String, dynamic>> parentDoc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();

      if (parentDoc.exists && parentDoc.data() != null) {
        final Map<String, dynamic> pData = parentDoc.data()!;
        resolvedParentName = _firstNonEmpty(<dynamic>[
          pData['nama_lengkap'],
          pData['nama'],
          user.displayName,
        ]);
        if (resolvedParentName.isEmpty) {
          resolvedParentName = 'Orang Tua / Wali';
        }
        resolvedNisn = _firstNonEmpty(<dynamic>[
          pData['nisn_anak'],
          pData['nisn'],
          pData['nisn_nip'],
          pData['nis_nip'],
        ]);
        resolvedChildUid = _firstNonEmpty(<dynamic>[
          pData['child_uid'],
          pData['siswa_id'],
        ]);
      }

      String foundStudentId = '';
      String foundStudentName = 'Siswa';
      String foundStudentClass = '-';
      String foundStudentNisn = resolvedNisn;

      // 1. Coba tautan langsung berdasarkan child_uid jika sudah tersimpan dan NISN masih cocok
      if (resolvedChildUid.isNotEmpty) {
        final DocumentSnapshot<Map<String, dynamic>> directChildDoc =
            await FirebaseFirestore.instance
                .collection('users')
                .doc(resolvedChildUid)
                .get();
        if (directChildDoc.exists && directChildDoc.data() != null) {
          final Map<String, dynamic> sData = directChildDoc.data()!;
          final String role =
              (sData['role'] ?? '').toString().trim().toLowerCase();
          final String childNisn = _firstNonEmpty(<dynamic>[
            sData['nisn_nip'],
            sData['nis_nip'],
            sData['nisn'],
            sData['nis'],
          ]);
          final bool nisnStillMatches = resolvedNisn.isEmpty ||
              childNisn.isEmpty ||
              childNisn == resolvedNisn;
          if ((role.isEmpty || role == 'siswa') && nisnStillMatches) {
            foundStudentId = directChildDoc.id;
            foundStudentName = _firstNonEmpty(<dynamic>[
              sData['nama_lengkap'],
              sData['nama'],
            ]);
            if (foundStudentName.isEmpty) foundStudentName = 'Siswa';
            final String rawClass = (sData['kelas'] ?? '').toString().trim();
            foundStudentClass = rawClass.isNotEmpty
                ? (ClassService.normalizeToStandardClassName(rawClass) ??
                    rawClass)
                : '-';
            if (childNisn.isNotEmpty) {
              foundStudentNisn = childNisn;
            }
          }
        }
      }

      // 2. Jika belum ditemukan via UID, cocokkan berdasarkan NISN pada semua variasi field VELORA
      if (foundStudentId.isEmpty && resolvedNisn.isNotEmpty) {
        final QuerySnapshot<Map<String, dynamic>> studentSnap =
            await FirebaseFirestore.instance
                .collection('users')
                .where('role', isEqualTo: 'siswa')
                .get();

        final String targetNisnNorm = resolvedNisn.trim();
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
            in studentSnap.docs) {
          final Map<String, dynamic> sData = doc.data();
          final List<String> nisnCandidates = <String>[
            (sData['nisn_nip'] ?? '').toString().trim(),
            (sData['nis_nip'] ?? '').toString().trim(),
            (sData['nisn'] ?? '').toString().trim(),
            (sData['nis'] ?? '').toString().trim(),
          ];
          if (nisnCandidates.contains(targetNisnNorm)) {
            foundStudentId = doc.id;
            foundStudentName = _firstNonEmpty(<dynamic>[
              sData['nama_lengkap'],
              sData['nama'],
            ]);
            if (foundStudentName.isEmpty) foundStudentName = 'Siswa';
            final String rawClass = (sData['kelas'] ?? '').toString().trim();
            foundStudentClass = rawClass.isNotEmpty
                ? (ClassService.normalizeToStandardClassName(rawClass) ??
                    rawClass)
                : '-';
            break;
          }
        }
      }

      _parentName = resolvedParentName;
      _studentNisn = foundStudentNisn;
      _studentId = foundStudentId;
      _studentName = foundStudentName;
      _studentClass = foundStudentClass;

      // 3. Simpan cache child_uid & siswa_id secara sinkron sebelum stream dibuka agar aturan Firestore langsung lolos
      if (foundStudentId.isNotEmpty) {
        if (foundStudentId != resolvedChildUid) {
          try {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .set(
              <String, dynamic>{
                'child_uid': foundStudentId,
                'siswa_id': foundStudentId,
              },
              SetOptions(merge: true),
            ).timeout(const Duration(seconds: 4));
          } catch (_) {}
        }
        NotificationService.startListeningForParent(
          parentUid: user.uid,
          childUid: foundStudentId,
        );
        FcmService.syncUserRegistration(
          uid: user.uid,
          role: 'ortu',
          childUid: foundStudentId,
        ).catchError((_) {});
      }
    } catch (e) {
      debugPrint('Gagal memuat data Portal Orang Tua: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _todayWitaDateKey() {
    final DateTime witaNow =
        DateTime.now().toUtc().add(const Duration(hours: 8));
    return StudentAttendanceHistoryHelper.formatDateKey(witaNow);
  }

  String _todayWitaLabel() {
    final DateTime witaNow =
        DateTime.now().toUtc().add(const Duration(hours: 8));
    return StudentAttendanceHistoryHelper.formatDateIndonesia(witaNow);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: bgSoft,
        body: Center(child: CircularProgressIndicator(color: navyDark)),
      );
    }

    final String appBarTitle = _currentIndex == 0
        ? 'Portal Orang Tua'
        : _currentIndex == 1
            ? 'Riwayat Kehadiran'
            : 'Profil Saya';
    final String appBarSubtitle = _currentIndex == 0
        ? 'SMA Negeri 2 Tondano'
        : _currentIndex == 1
            ? (_studentId.isNotEmpty
                ? '$_studentName • $_studentClass'
                : 'Belum tertaut ke siswa')
            : 'Pengaturan & Keamanan Akun';

    final PreferredSizeWidget mobileAppBar = AppBar(
      backgroundColor: navyDark,
      elevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: 16,
      title: AppTypography.buildAppBarTitle(
        title: appBarTitle,
        subtitle: appBarSubtitle,
      ),
      actions: [
        if (_currentIndex != 2)
          IconButton(
            tooltip: 'Muat ulang data anak',
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadParentAndStudentData,
          )
        else
          IconButton(
            tooltip: 'Pengaturan & Keluar Akun',
            icon: const Icon(Icons.settings_outlined, color: Colors.white),
            onPressed: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsMenuScreen(
                    role: 'ortu',
                    uid: _parentUid,
                    nama: _parentName,
                    extraInfo: _studentId.isNotEmpty
                        ? 'Wali dari $_studentName ($_studentClass)'
                        : 'Orang Tua / Wali',
                  ),
                ),
              );
            },
          ),
      ],
    );

    final Stream<QuerySnapshot<Map<String, dynamic>>> attendanceStream =
        _studentId.isNotEmpty
            ? FirebaseFirestore.instance
                .collection('attendance_records')
                .where(
                  Filter.or(
                    Filter('siswa_id', isEqualTo: _studentId),
                    Filter('uid', isEqualTo: _studentId),
                    Filter('userId', isEqualTo: _studentId),
                  ),
                )
                .snapshots()
            : const Stream<QuerySnapshot<Map<String, dynamic>>>.empty();

    final Stream<QuerySnapshot<Map<String, dynamic>>> leaveStream =
        _studentId.isNotEmpty
            ? FirebaseFirestore.instance
                .collection('izin')
                .where(
                  Filter.or(
                    Filter('siswa_id', isEqualTo: _studentId),
                    Filter('uid', isEqualTo: _studentId),
                    Filter('userId', isEqualTo: _studentId),
                  ),
                )
                .snapshots()
            : const Stream<QuerySnapshot<Map<String, dynamic>>>.empty();

    final Widget mainContent = _studentId.isEmpty && _currentIndex != 2
        ? ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: RefreshIndicator(
              color: navyDark,
              onRefresh: _loadParentAndStudentData,
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: ResponsiveLayout.horizontalPadding(context),
                  vertical: 16,
                ),
                children: [
                  _buildWelcomeCard(),
                  const SizedBox(height: 16),
                  _buildNoStudentLinkedCard(),
                  const SizedBox(height: 16),
                  _buildAnnouncementsSection(),
                ],
              ),
            ),
          )
        : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: attendanceStream,
            builder: (context, attSnap) {
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: leaveStream,
                builder: (context, izinSnap) {
                  final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                      attDocs = attSnap.data?.docs ??
                          const <QueryDocumentSnapshot<
                              Map<String, dynamic>>>[];
                  final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                      izinDocs = izinSnap.data?.docs ??
                          const <QueryDocumentSnapshot<
                              Map<String, dynamic>>>[];

                  final StudentAttendanceSummaryData summary =
                      _studentId.isNotEmpty
                          ? StudentAttendanceHistoryHelper.buildSummary(
                              attendanceDocs: attDocs,
                              leaveDocs: izinDocs,
                              studentUid: _studentId,
                              studentNisn: _studentNisn,
                            )
                          : const StudentAttendanceSummaryData(
                              entries: <StudentAttendanceEntry>[],
                              hadir: 0,
                              izin: 0,
                              sakit: 0,
                              alpa: 0,
                            );

                  final bool isStreamsLoading =
                      attSnap.connectionState == ConnectionState.waiting &&
                          !attSnap.hasData;

                  return IndexedStack(
                    index: _currentIndex,
                    children: [
                      _buildBerandaView(summary, isStreamsLoading),
                      _buildRiwayatView(summary, isStreamsLoading),
                      _buildProfilView(),
                    ],
                  );
                },
              );
            },
          );

    final List<VeloraCommandItem> parentCommandItems = <VeloraCommandItem>[
      if (_studentId.isNotEmpty) ...<VeloraCommandItem>[
        VeloraCommandItem(
          title: 'Ajukan Izin / Sakit Anak',
          subtitle: 'Pengajuan izin resmi langsung dari Orang Tua',
          category: 'Layanan Anak',
          icon: Icons.medical_information_outlined,
          tone: Velora3DIconTone.warning,
          onSelect: _showParentLeaveRequestDialog,
        ),
        VeloraCommandItem(
          title: 'Poin Tata Tertib & Prestasi Anak',
          subtitle: 'Pantau skor kedisiplinan & penghargaan $_studentName',
          category: 'Kesiswaan',
          icon: Icons.workspace_premium_outlined,
          tone: Velora3DIconTone.success,
          onSelect: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => DisciplinePointsScreen(
                staffMode: false,
                studentUid: _studentId,
                studentName: _studentName,
                studentClass: _studentClass,
              ),
            ),
          ),
        ),
        VeloraCommandItem(
          title: 'Pesan Resmi Wali Kelas',
          subtitle: 'Komunikasi terarsip dengan Wali Kelas & Guru BK',
          category: 'Komunikasi',
          icon: Icons.forum_outlined,
          tone: Velora3DIconTone.info,
          onSelect: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => SchoolParentInboxScreen(
                senderRole: 'ortu',
                senderName: _parentName,
                initialStudentUid: _studentId,
                initialStudentName: _studentName,
                initialStudentClass: _studentClass,
              ),
            ),
          ),
        ),
      ],
      VeloraCommandItem(
        title: 'Pengaturan & Ubah Kata Sandi',
        subtitle: 'Keamanan akun, panduan, dan bantuan',
        category: 'Akun',
        icon: Icons.settings_outlined,
        tone: Velora3DIconTone.neutral,
        onSelect: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => const SettingsMenuScreen(role: 'ortu'),
          ),
        ),
      ),
    ];

    final List<VeloraSidebarShortcutSection> parentSidebarSections =
        _studentId.isNotEmpty
            ? <VeloraSidebarShortcutSection>[
                VeloraSidebarShortcutSection(
                  title: 'LAYANAN ANAK',
                  items: <VeloraSidebarShortcutItem>[
                    VeloraSidebarShortcutItem(
                      label: 'Ajukan Izin / Sakit',
                      icon: Icons.medical_information_outlined,
                      onTap: _showParentLeaveRequestDialog,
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
                            studentUid: _studentId,
                            studentName: _studentName,
                            studentClass: _studentClass,
                          ),
                        ),
                      ),
                    ),
                    VeloraSidebarShortcutItem(
                      label: 'Pesan Wali Kelas',
                      icon: Icons.forum_outlined,
                      onTap: () => Navigator.of(
                        context,
                        rootNavigator: true,
                      ).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SchoolParentInboxScreen(
                            senderRole: 'ortu',
                            senderName: _parentName,
                            initialStudentUid: _studentId,
                            initialStudentName: _studentName,
                            initialStudentClass: _studentClass,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ]
            : const <VeloraSidebarShortcutSection>[];

    return VeloraResponsiveShell(
      selectedIndex: _currentIndex,
      onSelectedIndexChanged: (int idx) => setState(() => _currentIndex = idx),
      sidebarSections: parentSidebarSections,
      backgroundColor: bgSoft,
      userName: _parentName,
      roleBadge: 'Orang Tua',
      secondaryRoleBadge: _studentId.isNotEmpty ? _studentClass : null,
      onProfileTap: () => setState(() => _currentIndex = 2),
      activePageTitle: appBarTitle,
      activePageSubtitle: appBarSubtitle,
      mobileAppBar: mobileAppBar,
      commandItems: parentCommandItems,
      desktopTopBarActions: <Widget>[
        if (_currentIndex != 2)
          IconButton(
            tooltip: 'Muat ulang data anak',
            icon: const Icon(Icons.refresh_rounded, color: navyDark),
            onPressed: _loadParentAndStudentData,
          )
        else
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: navyDark,
              backgroundColor: const Color(0xFFF3F7FD),
              side: const BorderSide(color: Color(0xFFDCE6F2)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 36),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            onPressed: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsMenuScreen(
                    role: 'ortu',
                    uid: _parentUid,
                    nama: _parentName,
                    extraInfo: _studentId.isNotEmpty
                        ? '$_studentName ($_studentClass)'
                        : null,
                  ),
                ),
              );
            },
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
      navItems: const <VeloraShellNavItem>[
        VeloraShellNavItem(
          label: 'Beranda',
          description: 'Ringkasan kehadiran & gerbang hari ini',
          icon: Icons.dashboard_outlined,
          activeIcon: Icons.dashboard_rounded,
        ),
        VeloraShellNavItem(
          label: 'Riwayat',
          description: 'Catatan kehadiran & izin anak per hari',
          icon: Icons.history_outlined,
          activeIcon: Icons.history_rounded,
        ),
        VeloraShellNavItem(
          label: 'Profil',
          description: 'Data akun orang tua & tautan siswa',
          icon: Icons.person_outline_rounded,
          activeIcon: Icons.person_rounded,
        ),
      ],
      body: mainContent,
    );
  }

  Widget _buildBerandaView(
    StudentAttendanceSummaryData summary,
    bool isStreamsLoading,
  ) {
    final String todayKey = _todayWitaDateKey();
    final List<StudentAttendanceEntry> todayEntries = summary.entries
        .where((StudentAttendanceEntry e) => e.tanggalKey == todayKey)
        .toList();

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final double hPad = ResponsiveLayout.horizontalPadding(context);

    final Widget todaySection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Kehadiran Hari Ini',
              style: AppTypography.sectionTitle(color: navyDark),
            ),
            Text(
              _todayWitaLabel(),
              style: AppTypography.supporting(
                color: AppTypography.inkMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (isStreamsLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(color: navyDark),
            ),
          )
        else if (todayEntries.isEmpty)
          _buildEmptyAttendanceCard(
            icon: Icons.event_available_outlined,
            title: 'Belum Ada Catatan Hari Ini',
            subtitle:
                'Kehadiran $_studentName pada $_studentClass akan muncul otomatis segera setelah presensi dicatat.',
          )
        else
          Column(
            children: todayEntries
                .map(
                  (StudentAttendanceEntry entry) =>
                      _buildAttendanceEntryCard(entry),
                )
                .toList(),
          ),
      ],
    );

    return ResponsivePageContainer(
      type: ResponsivePageWidth.wide,
      maxWidthOverride: isDesktop ? 1180 : null,
      child: RefreshIndicator(
        color: navyDark,
        onRefresh: _loadParentAndStudentData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: hPad,
            vertical: isDesktop ? 20 : 16,
          ),
          child: isDesktop
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AcademicCalendarBanner(),
                    _buildWelcomeCard(),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 7,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLinkedChildCard(summary),
                              const SizedBox(height: 14),
                              _buildTodayGateStatusCard(),
                              const SizedBox(height: 14),
                              _buildParentActionHub(),
                              const SizedBox(height: 18),
                              todaySection,
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ringkasan Kehadiran Anak',
                                style: AppTypography.sectionTitle(
                                  color: navyDark,
                                ),
                              ),
                              const SizedBox(height: 10),
                              _buildAttendanceSummaryCard(
                                summary,
                                isStreamsLoading,
                              ),
                              const SizedBox(height: 16),
                              _buildAnnouncementsSection(),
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
                    _buildWelcomeCard(),
                    const SizedBox(height: 14),
                    _buildLinkedChildCard(summary),
                    const SizedBox(height: 14),
                    _buildTodayGateStatusCard(),
                    const SizedBox(height: 14),
                    _buildParentActionHub(),
                    const SizedBox(height: 16),
                    _buildAnnouncementsSection(),
                    const SizedBox(height: 16),
                    Text(
                      'Ringkasan Kehadiran Anak',
                      style: AppTypography.sectionTitle(color: navyDark),
                    ),
                    const SizedBox(height: 10),
                    _buildAttendanceSummaryCard(summary, isStreamsLoading),
                    const SizedBox(height: 18),
                    todaySection,
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _showParentLeaveRequestDialog() async {
    if (_studentId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Akun anak belum tertaut. Hubungi Administrator sekolah.'),
          backgroundColor: redDanger,
        ),
      );
      return;
    }

    String jenis = 'Sakit';
    final TextEditingController reasonCtrl = TextEditingController();
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setLocal) {
            return AlertDialog(
              title: const Text('Ajukan Izin / Sakit Anak (Orang Tua)'),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Pengajuan atas nama $_studentName ($_studentClass) dari akun Orang Tua ($_parentName) akan dikirim ke sekolah untuk verifikasi.',
                      style: AppTypography.supporting(
                        fontSize: 12.5,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: jenis,
                      decoration: const InputDecoration(
                        labelText: 'Jenis Ketidakhadiran',
                      ),
                      items: const <String>['Sakit', 'Izin']
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => jenis = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: reasonCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Keterangan Orang Tua',
                        hintText: 'Tuliskan alasan ketidakhadiran anak secara singkat',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: navyDark),
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (reasonCtrl.text.trim().length < 5) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text('Tuliskan alasan minimal 5 karakter.'),
                                backgroundColor: orangeWarning,
                              ),
                            );
                            return;
                          }
                          setLocal(() => isSaving = true);
                          try {
                            final String todayKey =
                                AcademicCalendarService.todayWitaDateKey();
                            final FirebaseFirestore db =
                                FirebaseFirestore.instance;
                            // Cegah pengajuan ganda untuk tanggal yang sama bila masih Menunggu/Disetujui
                            final QuerySnapshot<Map<String, dynamic>> existing =
                                await db
                                    .collection('izin')
                                    .where('siswa_id', isEqualTo: _studentId)
                                    .where('tanggalKey', isEqualTo: todayKey)
                                    .get();
                            final bool hasActiveLeaveToday = existing.docs.any((d) {
                              final String verif = (d.data()['status_verifikasi'] ??
                                      d.data()['statusVerifikasi'] ??
                                      d.data()['status_pengajuan'] ??
                                      'Menunggu')
                                  .toString()
                                  .trim()
                                  .toLowerCase();
                              return verif != 'ditolak';
                            });
                            if (hasActiveLeaveToday) {
                              setLocal(() => isSaving = false);
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Pengajuan izin/sakit untuk hari ini sudah tercatat dan sedang diproses.',
                                    ),
                                    backgroundColor: orangeWarning,
                                  ),
                                );
                              }
                              return;
                            }
                            final DocumentReference<Map<String, dynamic>>
                                izinRef = db.collection('izin').doc();
                            final DocumentReference<Map<String, dynamic>>
                                attRef = db
                                    .collection('attendance_records')
                                    .doc('izin_${izinRef.id}');
                            final String fullReason =
                                '[Diajukan Orang Tua: $_parentName] ${reasonCtrl.text.trim()}';
                            final WriteBatch batch = db.batch();
                            batch.set(izinRef, <String, dynamic>{
                              'uid': _studentId,
                              'userId': _studentId,
                              'siswa_id': _studentId,
                              'nama': _studentName,
                              'nama_lengkap': _studentName,
                              'nisn': _studentNisn,
                              'kelas': _studentClass,
                              'status': jenis,
                              'jenis': jenis,
                              'mataPelajaran': 'Seharian (Semua Mapel)',
                              'pengajuan_harian': true,
                              'pengajuan_izin': true,
                              'alasan': fullReason,
                              'submitted_by_parent': true,
                              'parent_uid': _parentUid,
                              'parent_name': _parentName,
                              'status_verifikasi': 'Menunggu',
                              'statusVerifikasi': 'Menunggu',
                              'status_pengajuan': 'Menunggu',
                              'tanggalKey': todayKey,
                              'createdAt': FieldValue.serverTimestamp(),
                              'waktu_absen': FieldValue.serverTimestamp(),
                            });
                            batch.set(attRef, <String, dynamic>{
                              'uid': _studentId,
                              'userId': _studentId,
                              'siswa_id': _studentId,
                              'nama': _studentName,
                              'nama_lengkap': _studentName,
                              'nisn': _studentNisn,
                              'kelas': _studentClass,
                              'status': jenis,
                              'mataPelajaran': 'Seharian (Semua Mapel)',
                              'pengajuan_harian': true,
                              'pengajuan_izin': true,
                              'alasan': fullReason,
                              'submitted_by_parent': true,
                              'status_verifikasi': 'Menunggu',
                              'statusVerifikasi': 'Menunggu',
                              'status_pengajuan': 'Menunggu',
                              'izin_doc_id': izinRef.id,
                              'tanggalKey': todayKey,
                              'createdAt': FieldValue.serverTimestamp(),
                              'waktu_absen': FieldValue.serverTimestamp(),
                            });
                            await batch.commit();
                            if (!ctx.mounted) return;
                            Navigator.of(ctx).pop();
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Pengajuan Izin/Sakit anak terkirim untuk verifikasi Administrator sekolah.',
                                ),
                                backgroundColor: greenSuccess,
                              ),
                            );
                          } catch (e) {
                            setLocal(() => isSaving = false);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text('Gagal mengirim izin: $e'),
                                  backgroundColor: redDanger,
                                ),
                              );
                            }
                          }
                        },
                  child: Text(isSaving ? 'Mengirim...' : 'Kirim Pengajuan'),
                ),
              ],
            );
          },
        );
      },
    );
    reasonCtrl.dispose();
  }

  Widget _buildParentActionHub() {
    if (_studentId.trim().isEmpty) return const SizedBox.shrink();
    return ResponsiveCardGrid(
      mobileColumns: 1,
      tabletColumns: 3,
      desktopColumns: 3,
      spacing: 12,
      runSpacing: 10,
      children: [
        VeloraInteractiveCard.menuTile(
          icon: Icons.medical_information_outlined,
          tone: Velora3DIconTone.warning,
          title: 'Ajukan Izin / Sakit Anak',
          subtitle: 'Kirim surat keterangan ketidakhadiran ke sekolah',
          compact: true,
          onTap: _showParentLeaveRequestDialog,
        ),
        VeloraInteractiveCard.menuTile(
          icon: Icons.workspace_premium_rounded,
          tone: Velora3DIconTone.success,
          title: 'Poin Tata Tertib & Prestasi',
          subtitle: 'Skor kedisiplinan & penghargaan anak',
          compact: true,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DisciplinePointsScreen(
                staffMode: false,
                studentUid: _studentId,
                studentName: _studentName,
                studentClass: _studentClass,
              ),
            ),
          ),
        ),
        VeloraInteractiveCard.menuTile(
          icon: Icons.forum_rounded,
          tone: Velora3DIconTone.info,
          title: 'Pesan Resmi Wali Kelas',
          subtitle: 'Komunikasi terarsip sekolah & orang tua',
          compact: true,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SchoolParentInboxScreen(
                senderRole: 'ortu',
                senderName: _parentName,
                initialStudentUid: _studentId,
                initialStudentName: _studentName,
                initialStudentClass: _studentClass,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTodayGateStatusCard() {
    if (_studentId.trim().isEmpty) return const SizedBox.shrink();
    return StreamBuilder<GateAttendanceRecord?>(
      stream: GateAttendanceService.streamTodayGateRecord(_studentId),
      builder: (
        BuildContext context,
        AsyncSnapshot<GateAttendanceRecord?> snap,
      ) {
        final GateAttendanceRecord? rec = snap.data;
        final bool arrived = rec?.hasCheckedIn == true;
        final bool left = rec?.hasCheckedOut == true;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Velora3DIconBadge(
                icon: Icons.sensor_door_rounded,
                tone: arrived
                    ? Velora3DIconTone.success
                    : Velora3DIconTone.neutral,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status Gerbang Sekolah Hari Ini',
                      style: AppTypography.cardTitle(
                        fontSize: 14,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      arrived
                          ? 'Tiba: ${rec!.checkInWita} WITA (${rec.checkInStatus})'
                              '${left ? ' • Pulang: ${rec.checkOutWita} WITA' : ' • Masih di Sekolah'}'
                          : 'Belum ada catatan Check-In gerbang hari ini.',
                      style: AppTypography.supporting(
                        fontSize: 12.5,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              DesktopStatusDot(
                label: left
                    ? 'Sudah Pulang'
                    : (arrived ? 'Di Sekolah' : 'Belum Tiba'),
                color: left
                    ? const Color(0xFF2563EB)
                    : (arrived
                        ? const Color(0xFF10B981)
                        : const Color(0xFF94A3B8)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWelcomeCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: navyDark,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.family_restroom_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Selamat datang,',
                  style: AppTypography.supporting(
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _parentName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionTitle(
                    fontSize: 17,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Pantau kehadiran putra/putri Anda secara real-time.',
                  style: AppTypography.supporting(
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkedChildCard(StudentAttendanceSummaryData summary) {
    final String initials = ProfileSharedWidgets.extractInitials(_studentName);
    final double percent = summary.attendancePercent;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: Color(0xFFEAF2FF),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                initials.isNotEmpty ? initials : 'S',
                style: AppTypography.primaryInfo(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: brightBlue,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _studentName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle(color: navyDark),
                ),
                const SizedBox(height: 3),
                Text(
                  '$_studentClass  •  NISN ${_studentNisn.isNotEmpty ? _studentNisn : '-'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.supporting(
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: summary.isLowAttendance
                  ? const Color(0xFFFEF2F2)
                  : const Color(0xFFE1F7EE),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              summary.total > 0 ? '${percent.toStringAsFixed(0)}%' : '0%',
              style: AppTypography.primaryInfo(
                fontSize: 13,
                color: summary.isLowAttendance ? redDanger : greenSuccess,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoStudentLinkedCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.link_off_rounded,
            color: orangeWarning,
            size: 38,
          ),
          const SizedBox(height: 10),
          Text(
            'Data Anak Belum Tertaut',
            style: AppTypography.cardTitle(color: navyDark),
          ),
          const SizedBox(height: 6),
          Text(
            _studentNisn.isEmpty
                ? 'Akun Anda belum memiliki NISN Anak. Silakan hubungi Administrator SMA Negeri 2 Tondano untuk menautkan akun ke data siswa.'
                : 'Siswa dengan NISN "$_studentNisn" belum ditemukan di sistem. Periksa kembali NISN pada Administrator sekolah.',
            textAlign: TextAlign.center,
            style: AppTypography.body(
              fontSize: 13,
              color: AppTypography.inkSecondary,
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
          .limit(8)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const SizedBox.shrink();
        }
        final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs = snapshot
            .data!.docs
            .where((QueryDocumentSnapshot<Map<String, dynamic>> doc) {
          final String target =
              (doc.data()['target_role'] ?? 'semua').toString().toLowerCase();
          return target == 'semua' || target == 'ortu';
        }).take(3).toList();

        if (docs.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.campaign_rounded,
                  color: brightBlue,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Text(
                  'Papan Pengumuman',
                  style: AppTypography.sectionTitle(color: navyDark),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...docs.map((QueryDocumentSnapshot<Map<String, dynamic>> doc) {
              final Map<String, dynamic> data = doc.data();
              final String title =
                  (data['title'] ?? 'Pengumuman Sekolah').toString().trim();
              final String message = (data['message'] ?? '').toString().trim();
              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.cardTitle(
                        fontSize: 14,
                        color: navyDark,
                      ),
                    ),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        message,
                        style: AppTypography.body(
                          fontSize: 13,
                          color: AppTypography.inkSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _buildAttendanceSummaryCard(
    StudentAttendanceSummaryData summary,
    bool isLoading,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: isLoading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator(color: navyDark)),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildKpiTile('Hadir', summary.hadir, greenSuccess),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildKpiTile('Izin', summary.izin, brightBlue),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildKpiTile('Sakit', summary.sakit, orangeWarning),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildKpiTile('Alpa', summary.alpa, redDanger),
                    ),
                  ],
                ),
                if (summary.isLowAttendance) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: redDanger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Persentase kehadiran di bawah 75%. Mohon perhatian orang tua/wali.',
                            style: AppTypography.supporting(color: redDanger),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildKpiTile(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            count.toString(),
            style: AppTypography.heroMetric(fontSize: 20, color: color),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: AppTypography.supporting(
              fontSize: 11.5,
              color: AppTypography.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRiwayatView(
    StudentAttendanceSummaryData summary,
    bool isStreamsLoading,
  ) {
    const List<String> filters = <String>[
      'Semua',
      'Hadir',
      'Terlambat',
      'Izin',
      'Sakit',
      'Alpa',
    ];
    final List<StudentAttendanceEntry> filtered =
        _selectedHistoryFilter == 'Semua'
            ? summary.entries
            : summary.entries.where((StudentAttendanceEntry e) {
                if (_selectedHistoryFilter == 'Terlambat') {
                  return e.isLate || e.status == 'Terlambat';
                }
                return e.status == _selectedHistoryFilter;
              }).toList();

    return ResponsivePageContainer(
      type: ResponsivePageWidth.wide,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: filters.map((String label) {
                  final bool selected = _selectedHistoryFilter == label;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        label,
                        style: AppTypography.subtitle(
                          fontSize: 12.5,
                          color: selected ? Colors.white : navyDark,
                        ),
                      ),
                      selected: selected,
                      selectedColor: navyDark,
                      backgroundColor: const Color(0xFFF1F5F9),
                      side: BorderSide(
                        color: selected ? navyDark : const Color(0xFFE2E8F0),
                      ),
                      onSelected: (_) {
                        setState(() => _selectedHistoryFilter = label);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Expanded(
            child: isStreamsLoading
                ? const Center(
                    child: CircularProgressIndicator(color: navyDark),
                  )
                : filtered.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _buildEmptyAttendanceCard(
                            icon: Icons.history_toggle_off_rounded,
                            title: 'Belum Ada Riwayat $_selectedHistoryFilter',
                            subtitle:
                                'Catatan kehadiran $_studentName akan tersimpan otomatis di sini.',
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        itemBuilder: (BuildContext context, int index) {
                          return _buildAttendanceEntryCard(filtered[index]);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceEntryCard(StudentAttendanceEntry entry) {
    final Color statusColor =
        StudentAttendanceHistoryHelper.statusTextColor(entry.status);
    final Color statusBg =
        StudentAttendanceHistoryHelper.statusBgColor(entry.status);
    final IconData statusIcon =
        StudentAttendanceHistoryHelper.statusIcon(entry.status);

    final String titleText = entry.mapel.isNotEmpty
        ? entry.mapel
        : (entry.isDailyLeave ? 'Pengajuan Harian (${entry.status})' : 'Sesi Pembelajaran');

    final List<String> metaParts = <String>[
      entry.dateDisplay,
      if (entry.timeDisplay.isNotEmpty && entry.timeDisplay != '-')
        entry.timeDisplay,
      if (entry.pertemuanKe != null && entry.pertemuanKe! > 0)
        'Pertemuan ${entry.pertemuanKe}',
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(statusIcon, color: statusColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titleText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle(
                    fontSize: 14,
                    color: navyDark,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  metaParts.join(' • '),
                  style: AppTypography.supporting(
                    color: AppTypography.inkMuted,
                  ),
                ),
                if (entry.note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    entry.note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.supporting(
                      color: AppTypography.inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: entry.isLate ? const Color(0xFFFFFBEB) : statusBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              entry.isLate
                  ? 'Terlambat +${entry.lateMinutes}m'
                  : entry.status,
              style: AppTypography.subtitle(
                fontSize: 11.5,
                color: entry.isLate ? orangeWarning : statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyAttendanceCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: const Color(0xFF94A3B8)),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.cardTitle(color: navyDark),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTypography.body(
              fontSize: 13,
              color: AppTypography.inkMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfilView() {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final Widget headerBanner = ProfileSharedWidgets.buildIdentityCard(
      namaLengkap: _parentName,
      roleLabel: 'Orang Tua / Wali',
      roleIcon: Icons.family_restroom_outlined,
      roleBadgeBg: const Color(0xFFEEF2FF),
      roleBadgeTextColor: const Color(0xFF3730A3),
      idLine: _parentEmail,
      secondaryBadgeLabel:
          _studentId.isNotEmpty ? 'Wali dari $_studentName' : null,
      secondaryBadgeIcon: Icons.school_outlined,
      secondaryBadgeBg: const Color(0xFFE6F7F5),
      secondaryBadgeTextColor: const Color(0xFF0F766E),
    );
    final Widget infoCard = ProfileSharedWidgets.buildAccountInfoCard(
      title: 'Informasi Pribadi & Siswa Tertaut',
      subtitle: 'Identitas akun Orang Tua / Wali beserta peserta didik tertaut',
      rows: [
        ProfileSharedWidgets.buildInfoRow(
          icon: Icons.email_outlined,
          label: 'Email Terdaftar',
          value: _parentEmail.isNotEmpty ? _parentEmail : '-',
        ),
        ProfileSharedWidgets.buildInfoRow(
          icon: Icons.person_outline_rounded,
          label: 'Nama Siswa Tertaut',
          value: _studentId.isNotEmpty ? _studentName : 'Belum tertaut',
        ),
        ProfileSharedWidgets.buildInfoRow(
          icon: Icons.class_outlined,
          label: 'Kelas & NISN Siswa',
          value: _studentId.isNotEmpty
              ? '$_studentClass • ${_studentNisn.isNotEmpty ? _studentNisn : '-'}'
              : (_studentNisn.isNotEmpty
                  ? 'NISN $_studentNisn (tidak ditemukan)'
                  : '-'),
        ),
      ],
    );

    return ResponsivePageContainer(
      type: ResponsivePageWidth.form,
      maxWidthOverride: 780,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: isDesktop ? 28 : 16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            headerBanner,
            const SizedBox(height: 18),
            infoCard,
            ProfileSharedWidgets.buildCopyrightFooter(),
          ],
        ),
      ),
    );
  }
}
