import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/core/utils/responsive_layout.dart';
import 'package:velora/widgets/common/velora_3d_icon.dart';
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
}
