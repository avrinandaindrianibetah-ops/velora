import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/core/utils/responsive_layout.dart';
import 'package:velora/screens/admin/admin_user_form_sheet.dart';
import 'package:velora/screens/shared/login_screen.dart';
import 'package:velora/widgets/common/profile_shared_widgets.dart';
import 'package:velora/widgets/common/velora_3d_icon.dart';
import 'package:velora/widgets/common/velora_academic_card.dart';
import 'package:velora/widgets/common/velora_desktop_components.dart';
import 'package:velora/widgets/common/velora_motion.dart';
import 'package:velora/widgets/common/velora_responsive_containers.dart';
import 'package:velora/widgets/common/velora_responsive_shell.dart';

void _setLogicalViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  group('ResponsiveLayout breakpoints', () {
    testWidgets('detects Mobile (< 640 px)', (WidgetTester tester) async {
      _setLogicalViewport(tester, const Size(390, 844));
      bool? mobile;
      bool? tablet;
      bool? desktop;
      double? padding;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              mobile = ResponsiveLayout.isMobile(context);
              tablet = ResponsiveLayout.isTablet(context);
              desktop = ResponsiveLayout.isDesktop(context);
              padding = ResponsiveLayout.horizontalPadding(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(mobile, isTrue);
      expect(tablet, isFalse);
      expect(desktop, isFalse);
      expect(padding, 16.0);
    });

    testWidgets('detects Tablet (640 - 1023 px)', (WidgetTester tester) async {
      _setLogicalViewport(tester, const Size(820, 1180));
      bool? mobile;
      bool? tablet;
      bool? desktop;
      double? padding;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              mobile = ResponsiveLayout.isMobile(context);
              tablet = ResponsiveLayout.isTablet(context);
              desktop = ResponsiveLayout.isDesktop(context);
              padding = ResponsiveLayout.horizontalPadding(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(mobile, isFalse);
      expect(tablet, isTrue);
      expect(desktop, isFalse);
      expect(padding, 24.0);
    });

    testWidgets('detects Desktop (>= 1024 px)', (WidgetTester tester) async {
      _setLogicalViewport(tester, const Size(1440, 900));
      bool? mobile;
      bool? tablet;
      bool? desktop;
      double? padding;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              mobile = ResponsiveLayout.isMobile(context);
              tablet = ResponsiveLayout.isTablet(context);
              desktop = ResponsiveLayout.isDesktop(context);
              padding = ResponsiveLayout.horizontalPadding(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(mobile, isFalse);
      expect(tablet, isFalse);
      expect(desktop, isTrue);
      expect(padding, 32.0);
    });
  });

  group('ResponsivePageContainer width bounds', () {
    testWidgets('caps wide=1680, form=1440, studentTablet=1080 on ultra-wide', (
      WidgetTester tester,
    ) async {
      _setLogicalViewport(tester, const Size(1920, 1080));
      final GlobalKey wideKey = GlobalKey();
      final GlobalKey formKey = GlobalKey();
      final GlobalKey studentKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ResponsivePageContainer(
                    type: ResponsivePageWidth.wide,
                    child: SizedBox(
                      key: wideKey,
                      width: double.infinity,
                      height: 10,
                    ),
                  ),
                  ResponsivePageContainer(
                    type: ResponsivePageWidth.form,
                    child: SizedBox(
                      key: formKey,
                      width: double.infinity,
                      height: 10,
                    ),
                  ),
                  ResponsivePageContainer(
                    type: ResponsivePageWidth.studentTablet,
                    child: SizedBox(
                      key: studentKey,
                      width: double.infinity,
                      height: 10,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(tester.getSize(find.byKey(wideKey)).width, 1680.0);
      expect(tester.getSize(find.byKey(formKey)).width, 1440.0);
      expect(tester.getSize(find.byKey(studentKey)).width, 1080.0);
    });
  });

  group('VeloraResponsiveShell adaptive navigation', () {
    const List<VeloraShellNavItem> navItems = <VeloraShellNavItem>[
      VeloraShellNavItem(
        label: 'Beranda',
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
      ),
      VeloraShellNavItem(
        label: 'Rekap Kelas',
        shortLabel: 'Rekap',
        icon: Icons.assignment_outlined,
        activeIcon: Icons.assignment_rounded,
      ),
      VeloraShellNavItem(
        label: 'Profil',
        icon: Icons.person_outline_rounded,
        activeIcon: Icons.person_rounded,
      ),
    ];

    Widget buildShell() {
      return VeloraResponsiveShell(
        selectedIndex: 0,
        onSelectedIndexChanged: (_) {},
        navItems: navItems,
        mobileAppBar: AppBar(title: const Text('Beranda Mobile')),
        activePageTitle: 'Beranda',
        activePageSubtitle: 'SMA Negeri 2 Tondano',
        userName: 'Ibu Guru Test',
        roleBadge: 'Guru',
        secondaryRoleBadge: 'Wali XI-A',
        body: const Center(child: Text('Konten Utama')),
      );
    }

    testWidgets('uses BottomNavigationBar on Mobile (390x844)', (
      WidgetTester tester,
    ) async {
      _setLogicalViewport(tester, const Size(390, 844));
      await tester.pumpWidget(MaterialApp(home: buildShell()));

      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.text('Konten Utama'), findsOneWidget);
    });

    testWidgets(
      'uses NavigationRail without BottomNavigationBar on Tablet (820x1024)',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(820, 1024));
        await tester.pumpWidget(MaterialApp(home: buildShell()));

        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(BottomNavigationBar), findsNothing);
        expect(find.text('Konten Utama'), findsOneWidget);
      },
    );

    testWidgets(
      'uses fixed Sidebar + Top Bar without BottomNavigationBar or duplicate school subtitle on Desktop (1440x900)',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1440, 900));
        await tester.pumpWidget(MaterialApp(home: buildShell()));

        expect(find.byType(BottomNavigationBar), findsNothing);
        expect(find.byType(NavigationRail), findsNothing);
        expect(find.byIcon(Icons.menu), findsNothing);
        expect(find.text('VELORA'), findsOneWidget);
        // Hanya tampil sekali di Sidebar header, tidak duplikat di Top Bar
        expect(find.text('SMA Negeri 2 Tondano'), findsOneWidget);
        expect(find.text('Ibu Guru Test'), findsOneWidget);
        expect(find.text('Guru • Wali XI-A'), findsOneWidget);
        expect(find.text('Konten Utama'), findsOneWidget);
      },
    );

    testWidgets(
      'supports Student 4-tab adaptive shell with nullable mobileAppBar on Mobile and Sidebar on Desktop',
      (WidgetTester tester) async {
        const List<VeloraShellNavItem> studentNav = <VeloraShellNavItem>[
          VeloraShellNavItem(
            label: 'Beranda',
            icon: Icons.home_outlined,
            activeIcon: Icons.home_rounded,
          ),
          VeloraShellNavItem(
            label: 'Jadwal',
            icon: Icons.calendar_today_outlined,
            activeIcon: Icons.calendar_today_rounded,
          ),
          VeloraShellNavItem(
            label: 'Riwayat',
            icon: Icons.history_outlined,
            activeIcon: Icons.history_rounded,
          ),
          VeloraShellNavItem(
            label: 'Profil',
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
          ),
        ];

        Widget buildStudentShell() => VeloraResponsiveShell(
              selectedIndex: 0,
              onSelectedIndexChanged: (_) {},
              navItems: studentNav,
              mobileAppBar: null,
              activePageTitle: 'Beranda',
              userName: 'Siswa Demo',
              roleBadge: 'Siswa',
              secondaryRoleBadge: 'Kelas XI-A',
              body: const Center(child: Text('Beranda Siswa')),
            );

        // Mobile (< 640 px)
        _setLogicalViewport(tester, const Size(390, 844));
        await tester.pumpWidget(MaterialApp(home: buildStudentShell()));
        expect(find.byType(BottomNavigationBar), findsOneWidget);
        expect(find.text('Beranda Siswa'), findsOneWidget);

        // Desktop (>= 1024 px)
        _setLogicalViewport(tester, const Size(1366, 768));
        await tester.pumpWidget(MaterialApp(home: buildStudentShell()));
        await tester.pump();
        expect(find.byType(BottomNavigationBar), findsNothing);
        expect(find.text('Siswa Demo'), findsOneWidget);
        expect(find.text('Siswa • Kelas XI-A'), findsOneWidget);
        expect(find.text('Jadwal'), findsOneWidget);
        expect(find.text('Riwayat'), findsOneWidget);
      },
    );
  });

  group('Anti-rigid Desktop UI components', () {
    testWidgets(
      'renders DesktopKpiCard, DesktopFilterToolbar, DesktopStatusDot, and DesktopDataTableCard',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1440, 900));
        String selectedFilter = 'Semua';
        bool ghostTapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (BuildContext context, StateSetter setState) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Row(
                          children: [
                            Expanded(
                              child: DesktopKpiCard(
                                label: 'Total Siswa',
                                value: '18',
                                icon: Icons.people_outline_rounded,
                                subtitle: 'Terdaftar aktif',
                              ),
                            ),
                            SizedBox(width: 14),
                            Expanded(
                              child: DesktopKpiCard(
                                label: 'Terikat',
                                value: '3',
                                icon: Icons.verified_user_outlined,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        DesktopFilterToolbar(
                          options: const <DesktopFilterOption>[
                            DesktopFilterOption(
                              value: 'Semua',
                              label: 'Semua',
                              count: 18,
                            ),
                            DesktopFilterOption(
                              value: 'Terikat',
                              label: 'Terikat',
                              count: 3,
                            ),
                          ],
                          selectedValue: selectedFilter,
                          onSelected: (String v) =>
                              setState(() => selectedFilter = v),
                          searchHint: 'Cari siswa...',
                          onSearchChanged: (_) {},
                        ),
                        const SizedBox(height: 16),
                        DesktopDataTableCard(
                          columns: const <DesktopTableColumn>[
                            DesktopTableColumn(label: 'Siswa', flex: 3),
                            DesktopTableColumn(label: 'Status', fixedWidth: 120),
                            DesktopTableColumn(
                              label: 'Aksi',
                              fixedWidth: 130,
                              alignment: Alignment.centerRight,
                            ),
                          ],
                          rows: <DesktopTableRowData>[
                            DesktopTableRowData(
                              cells: <Widget>[
                                const Text('Andi Pratama'),
                                DesktopStatusDot.active(label: 'Terikat'),
                                DesktopGhostAction(
                                  label: 'Lepas Tautan',
                                  onPressed: () => ghostTapped = true,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );

        expect(find.text('Total Siswa'), findsOneWidget);
        expect(find.text('18'), findsWidgets);
        expect(find.text('Andi Pratama'), findsOneWidget);
        expect(find.text('Lepas Tautan'), findsOneWidget);

        await tester.tap(find.text('Lepas Tautan'));
        await tester.pump();
        expect(ghostTapped, isTrue);
      },
    );
  });

  group('Anti white-screen form bottom bar regression', () {
    testWidgets(
      'VeloraFormBottomBar and ResponsivePageContainer in bottomNavigationBar never expand over body on Desktop (1440x900)',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1440, 900));
        final GlobalKey bottomBarKey = GlobalKey();
        final GlobalKey bodyKey = GlobalKey();
        bool saved = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(title: const Text('Pengaturan Sistem')),
              body: SingleChildScrollView(
                child: ResponsivePageContainer(
                  type: ResponsivePageWidth.form,
                  child: Container(
                    key: bodyKey,
                    height: 300,
                    alignment: Alignment.center,
                    child: const Text('Isi Formulir Pengaturan'),
                  ),
                ),
              ),
              bottomNavigationBar: VeloraFormBottomBar(
                key: bottomBarKey,
                alignRightOnDesktop: true,
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => saved = true,
                    child: const Text('Simpan Perubahan'),
                  ),
                ),
              ),
            ),
          ),
        );

        final Size barSize = tester.getSize(find.byKey(bottomBarKey));
        final Size bodySize = tester.getSize(find.byKey(bodyKey));
        expect(barSize.height, lessThan(110.0));
        expect(bodySize.height, 300.0);
        expect(find.text('Isi Formulir Pengaturan'), findsOneWidget);
        expect(find.text('Simpan Perubahan'), findsOneWidget);

        await tester.tap(find.text('Simpan Perubahan'));
        await tester.pump();
        expect(saved, isTrue);
      },
    );

    testWidgets(
      'ResponsivePageContainer inside loose bottomNavigationBar shrinks tightly on Desktop',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1366, 768));
        final GlobalKey legacyBarKey = GlobalKey();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: const Center(child: Text('Konten Formulir Utuh')),
              bottomNavigationBar: Container(
                key: legacyBarKey,
                color: Colors.white,
                child: const ResponsivePageContainer(
                  type: ResponsivePageWidth.form,
                  child: SizedBox(height: 56, child: Center(child: Text('Simpan'))),
                ),
              ),
            ),
          ),
        );

        expect(tester.getSize(find.byKey(legacyBarKey)).height, 56.0);
        expect(find.text('Konten Formulir Utuh'), findsOneWidget);
      },
    );
  });

  group('Velora3DIconBadge & VeloraMotion components', () {
    test('resolveActivitySemantics maps Alpa to danger, Hadir to success, Izin/Sakit to warning', () {
      final alpa = Velora3DIconBadge.resolveActivitySemantics(
        statusOrAction: 'Alpa',
      );
      final hadir = Velora3DIconBadge.resolveActivitySemantics(
        statusOrAction: 'Hadir',
      );
      final izin = Velora3DIconBadge.resolveActivitySemantics(
        statusOrAction: 'Izin',
      );
      final sakit = Velora3DIconBadge.resolveActivitySemantics(
        statusOrAction: 'Sakit',
      );
      final audit = Velora3DIconBadge.resolveActivitySemantics(
        statusOrAction: 'Memperbarui pengaturan keamanan sistem',
      );

      expect(alpa.tone, Velora3DIconTone.danger);
      expect(alpa.icon, Icons.cancel_rounded);
      expect(hadir.tone, Velora3DIconTone.success);
      expect(izin.tone, Velora3DIconTone.warning);
      expect(sakit.tone, Velora3DIconTone.warning);
      expect(audit.tone, Velora3DIconTone.neutral);
    });

    testWidgets(
      'VeloraInteractiveCard, VeloraFadeSlideIn, VeloraAnimatedCounter, VeloraLiveStatusPill, VeloraSkeletonBox render and dispose cleanly',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1280, 720));
        bool tapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const VeloraLiveStatusPill(label: 'Aktif • 08:30 WITA'),
                    const SizedBox(height: 12),
                    VeloraFadeSlideIn.stagger(
                      index: 1,
                      child: VeloraInteractiveCard.menuTile(
                        icon: Icons.class_outlined,
                        tone: Velora3DIconTone.primary,
                        title: 'Kelola Kelas',
                        subtitle: '7 kelas aktif',
                        onTap: () => tapped = true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const VeloraAnimatedCounter(
                      value: 94,
                      suffix: '%',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    const VeloraSkeletonBox(width: 160, height: 18),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 550));
        expect(find.text('Aktif • 08:30 WITA'), findsOneWidget);
        expect(find.text('Kelola Kelas'), findsOneWidget);
        expect(find.text('94%'), findsOneWidget);

        await tester.tap(find.text('Kelola Kelas'));
        await tester.pump();
        expect(tapped, isTrue);

        // Dispose widget tree cleanly without pending animation/timer exceptions
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('Enterprise Attendance UI Layout Refinements', () {
    testWidgets(
      'VeloraResponsiveShell renders grouped sidebarSections on Desktop and triggers shortcut callback',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1366, 768));
        bool shortcutTriggered = false;

        await tester.pumpWidget(
          MaterialApp(
            home: VeloraResponsiveShell(
              selectedIndex: 0,
              onSelectedIndexChanged: (_) {},
              activePageTitle: 'Beranda',
              userName: 'Chersy',
              roleBadge: 'Admin',
              navItems: const <VeloraShellNavItem>[
                VeloraShellNavItem(
                  label: 'Beranda',
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                ),
                VeloraShellNavItem(
                  label: 'Profil',
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                ),
              ],
              sidebarSections: <VeloraSidebarShortcutSection>[
                VeloraSidebarShortcutSection(
                  title: 'OPERASIONAL',
                  items: <VeloraSidebarShortcutItem>[
                    VeloraSidebarShortcutItem(
                      label: 'Pantau Presensi',
                      icon: Icons.fact_check_outlined,
                      onTap: () => shortcutTriggered = true,
                    ),
                  ],
                ),
              ],
              body: const Center(child: Text('Konten Utama')),
            ),
          ),
        );

        // Laci Direktori Modul tertutup secara default agar kanvas lapang; buka lewat tombol `[◫]`
        expect(find.byKey(const Key('velora_module_drawer_toggle')), findsOneWidget);
        expect(find.text('OPERASIONAL'), findsNothing);

        await tester.tap(find.byKey(const Key('velora_module_drawer_toggle')));
        await tester.pump();

        expect(find.text('OPERASIONAL'), findsOneWidget);
        expect(find.text('Pantau Presensi'), findsOneWidget);
        await tester.tap(find.text('Pantau Presensi'));
        await tester.pump();
        expect(shortcutTriggered, isTrue);
      },
    );

    testWidgets(
      'VeloraAcademicCoverCard & VeloraPortalSheet render geometric academic cards and handle tap cleanly',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1366, 768));
        bool tapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: VeloraPortalSheet(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: VeloraAcademicCoverCard(
                          title: 'Pantau Presensi Harian',
                          subtitle: 'Rekap kehadiran harian seluruh kelas',
                          footerText: 'Tahun Ajaran 2026/2027',
                          categoryLabel: 'Operasional',
                          icon: Icons.fact_check_outlined,
                          tone: VeloraAcademicTone.navy,
                          pattern: VeloraBannerPattern.circles,
                          badgeCount: 3,
                          onTap: () => tapped = true,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: VeloraAcademicCoverCard(
                          title: 'Matematika Wajib',
                          subtitle: 'Senin • 07:30 - 09:00 WITA • R. XII-A',
                          footerText: 'Hadir • TA 2026/2027',
                          icon: Icons.calculate_outlined,
                          tone: VeloraAcademicTone.teal,
                          pattern: VeloraBannerPattern.facets,
                          onTap: () {},
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Pantau Presensi Harian'), findsOneWidget);
        expect(find.text('Matematika Wajib'), findsOneWidget);
        expect(find.text('3 perlu tinjauan'), findsOneWidget);

        await tester.tap(find.text('Pantau Presensi Harian'));
        await tester.pump();
        expect(tapped, isTrue);
      },
    );

    testWidgets(
      'ProfileSharedWidgets renders clean enterprise identity header, info rows, and account actions without overflow',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1366, 768));
        bool passwordTapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (BuildContext ctx) => Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      ProfileSharedWidgets.buildIdentityCard(
                        namaLengkap: 'Chersy',
                        roleLabel: 'Administrator',
                        roleIcon: Icons.admin_panel_settings_outlined,
                        roleBadgeBg: const Color(0xFFF1F5F9),
                        roleBadgeTextColor: const Color(0xFF0B1F4B),
                        idLine: 'ID Admin: 0017144191',
                        actions: <Widget>[
                          OutlinedButton(
                            onPressed: () => passwordTapped = true,
                            child: const Text('Ubah Sandi'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ProfileSharedWidgets.buildAccountInfoCard(
                        title: 'Detail Identitas Akun',
                        rows: <Widget>[
                          ProfileSharedWidgets.buildInfoRow(
                            icon: Icons.badge_outlined,
                            label: 'ID Admin',
                            value: '0017144191',
                            isNumericOrCode: true,
                          ),
                          ProfileSharedWidgets.buildInfoRow(
                            icon: Icons.email_outlined,
                            label: 'Email',
                            value: 'chersy@gmail.com',
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ProfileSharedWidgets.buildAccountActionsCard(
                        ctx,
                        role: 'admin',
                        onLogout: () {},
                      ),
                      const SizedBox(height: 16),
                      ProfileSharedWidgets.buildCopyrightFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Chersy'), findsOneWidget);
        expect(find.text('Administrator'), findsOneWidget);
        expect(find.text('Detail Identitas Akun'), findsOneWidget);
        expect(find.text('Keamanan & Preferensi'), findsOneWidget);
        expect(find.text('Ubah Sandi'), findsOneWidget);
        expect(
          find.textContaining('© ${DateTime.now().year} VELORA'),
          findsOneWidget,
        );

        await tester.tap(find.text('Ubah Sandi'));
        await tester.pump();
        expect(passwordTapped, isTrue);
      },
    );

    testWidgets(
      'LoginScreen Desktop split layout preserves VELORA logo, school photo, and clean editorial form',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1366, 768));

        await tester.pumpWidget(
          const MaterialApp(home: LoginScreen()),
        );
        await tester.pump();

        expect(find.text('VELORA'), findsOneWidget);
        expect(find.text('SMA Negeri 2 Tondano'), findsOneWidget);
        expect(find.text('SELAMAT DATANG'), findsOneWidget);
        expect(find.text('Email'), findsOneWidget);
        expect(find.text('Kata Sandi'), findsOneWidget);
        expect(find.text('Ingat Saya'), findsOneWidget);
        expect(find.text('Lupa Kata Sandi?'), findsOneWidget);
        expect(find.text('Masuk'), findsOneWidget);
        // Pastikan tombol Masuk bersih tanpa simbol panah / chevron
        expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
        expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
        expect(find.byIcon(Icons.arrow_forward_ios_rounded), findsNothing);
        expect(
          find.byWidgetPredicate(
            (Widget w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName == 'assets/app_logo.png',
          ),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (Widget w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName ==
                    'assets/login_bg_school.png',
          ),
          findsOneWidget,
        );

        await tester.pump(const Duration(seconds: 4));
      },
    );
  });

  group('Adaptive modal presentation (Dialog Desktop vs BottomSheet Mobile)', () {
    testWidgets(
      'showVeloraAdaptiveModal opens centered Dialog without mobile drag handle on Desktop (1366x768)',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1366, 768));
        String? modalResult;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (BuildContext context) => Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      modalResult = await showVeloraAdaptiveModal<String>(
                        context: context,
                        maxWidth: 480,
                        builder: (BuildContext modalCtx) => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const VeloraModalDragHandle(),
                            const Padding(
                              padding: EdgeInsets.all(20),
                              child: Text('Kelola Riwayat Audit'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(modalCtx).pop('bersihkan'),
                              child: const Text('Pilih Aksi'),
                            ),
                          ],
                        ),
                      );
                    },
                    child: const Text('Buka Modal'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Modal'));
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('velora_modal_drag_handle')),
          findsNothing,
        );
        expect(find.text('Kelola Riwayat Audit'), findsOneWidget);

        // Pastikan kartu Dialog berada di tengah layar (bukan menempel di tepi bawah).
        final Finder dialogSurface = find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first;
        final Rect dialogRect = tester.getRect(dialogSurface);
        expect(dialogRect.width, closeTo(480, 1));
        expect(dialogRect.center.dy, closeTo(768 / 2, 24));
        expect(dialogRect.top, greaterThan(100));
        expect(dialogRect.bottom, lessThan(768 - 100));

        await tester.tap(find.text('Pilih Aksi'));
        await tester.pumpAndSettle();
        expect(modalResult, 'bersihkan');
      },
    );

    testWidgets(
      'showVeloraAdaptiveModal opens ergonomic BottomSheet with drag handle on Mobile (390x844)',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(390, 844));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (BuildContext context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showVeloraAdaptiveModal<void>(
                        context: context,
                        builder: (BuildContext modalCtx) => const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            VeloraModalDragHandle(),
                            Padding(
                              padding: EdgeInsets.all(20),
                              child: Text('Kelola Riwayat Audit'),
                            ),
                          ],
                        ),
                      );
                    },
                    child: const Text('Buka Modal'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Modal'));
        await tester.pumpAndSettle();

        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('velora_modal_drag_handle')),
          findsOneWidget,
        );
        expect(find.text('Kelola Riwayat Audit'), findsOneWidget);
      },
    );

    testWidgets(
      'showVeloraAdaptiveModal & AdminUserFormSheet.showAddOptions stay centered Dialog on Laptop/PC even at narrow split-screen width (500x700)',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(500, 700));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (BuildContext context) => Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        AdminUserFormSheet.showAddOptions(context),
                    child: const Text('Tambah Pengguna'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Tambah Pengguna'));
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('velora_modal_drag_handle')),
          findsNothing,
        );
        expect(find.text('Tambah Pengguna Baru'), findsOneWidget);

        final Finder dialogSurface = find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first;
        final Rect dialogRect = tester.getRect(dialogSurface);
        expect(dialogRect.center.dy, closeTo(700 / 2, 24));
        expect(dialogRect.top, greaterThan(100));
        expect(dialogRect.bottom, lessThan(700 - 100));
      },
    );

    testWidgets(
      'VeloraResponsiveShell keeps all 5 Admin top nav tabs visible without clipping at 1280px width',
      (WidgetTester tester) async {
        _setLogicalViewport(tester, const Size(1280, 720));

        await tester.pumpWidget(
          MaterialApp(
            home: VeloraResponsiveShell(
              selectedIndex: 4,
              onSelectedIndexChanged: (_) {},
              activePageTitle: 'Profil',
              userName: 'Chersy',
              roleBadge: 'Admin',
              includeDirectorySearch: true,
              sidebarSections: <VeloraSidebarShortcutSection>[
                VeloraSidebarShortcutSection(
                  title: 'OPERASIONAL',
                  items: <VeloraSidebarShortcutItem>[
                    VeloraSidebarShortcutItem(
                      label: 'Pantau Presensi',
                      icon: Icons.fact_check_outlined,
                      onTap: () {},
                    ),
                  ],
                ),
              ],
              desktopTopBarActions: <Widget>[
                OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text('Pengaturan'),
                ),
              ],
              navItems: const <VeloraShellNavItem>[
                VeloraShellNavItem(
                  label: 'Beranda',
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                ),
                VeloraShellNavItem(
                  label: 'Pengguna',
                  icon: Icons.people_outline,
                  activeIcon: Icons.people_rounded,
                ),
                VeloraShellNavItem(
                  label: 'Perangkat',
                  icon: Icons.devices_outlined,
                  activeIcon: Icons.devices_rounded,
                ),
                VeloraShellNavItem(
                  label: 'Aktivitas',
                  icon: Icons.history_outlined,
                  activeIcon: Icons.history_rounded,
                ),
                VeloraShellNavItem(
                  label: 'Profil',
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                ),
              ],
              body: const Center(child: Text('Profil Murni')),
            ),
          ),
        );

        final Finder scrollFinder = find.descendant(
          of: find.byType(VeloraResponsiveShell),
          matching: find.byType(SingleChildScrollView),
        );
        final Rect navViewport = tester.getRect(scrollFinder.first);
        final Rect aktivitasRect = tester.getRect(find.text('Aktivitas'));

        // Pastikan area tab navigasi memiliki lebar lega (>= 560 px pada 1280 px)
        // sehingga seluruh 5 tab Admin tampil penuh di browser Web tanpa terpotong.
        expect(navViewport.width, greaterThanOrEqualTo(560));
        expect(aktivitasRect.right, lessThanOrEqualTo(navViewport.right + 1));
        expect(find.text('Profil'), findsOneWidget);
        expect(find.text('Pengaturan'), findsOneWidget);
      },
    );
  });
}
