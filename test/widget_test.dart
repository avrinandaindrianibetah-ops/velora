import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/screens/shared/login_screen.dart';
import 'package:velora/widgets/common/velora_command_palette.dart';
import 'package:velora/widgets/common/velora_responsive_containers.dart';
import 'package:velora/widgets/common/velora_responsive_shell.dart';

void main() {
  testWidgets('Login Screen renders VELORA SMA Negeri 2 Tondano form cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LoginScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('VELORA'), findsWidgets);
    expect(find.text('SELAMAT DATANG'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Kata Sandi'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);

    // Selesaikan timer timeout SharedPreferences (3 detik) agar binding bersih
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'VeloraAdaptivePageHeader honors showBackButton=false and backEnabled=false',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    int backTapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: VeloraAdaptivePageHeader(
            title: 'Ringkasan Pimpinan',
            showBackButton: false,
            onBack: () => backTapped++,
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );
    expect(find.text('Kembali'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: VeloraAdaptivePageHeader(
            title: 'Form Menyimpan',
            backEnabled: false,
            onBack: () => backTapped++,
          ),
          body: const SizedBox.shrink(),
        ),
      ),
    );
    expect(find.text('Kembali'), findsOneWidget);
    await tester.tap(find.text('Kembali'));
    await tester.pump();
    expect(backTapped, 0);
  });

  testWidgets(
      'VeloraCommandPalette groups categories, filters live, and runs action on tap',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    bool selectedPresensi = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showVeloraCommandPalette(
                    context: ctx,
                    items: <VeloraCommandItem>[
                      VeloraCommandItem(
                        title: 'Beranda',
                        subtitle: 'Ringkasan harian sekolah',
                        category: 'Navigasi Utama',
                        icon: Icons.home_outlined,
                        onSelect: () {},
                      ),
                      VeloraCommandItem(
                        title: 'Pantau Presensi Harian',
                        subtitle: 'Rekap kehadiran siswa per kelas',
                        category: 'Pemantauan Harian',
                        icon: Icons.fact_check_outlined,
                        onSelect: () => selectedPresensi = true,
                      ),
                    ],
                  );
                },
                child: const Text('Buka Pencarian'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka Pencarian'));
    await tester.pumpAndSettle();

    expect(find.text('NAVIGASI UTAMA'), findsOneWidget);
    expect(find.text('PEMANTAUAN HARIAN'), findsOneWidget);
    expect(find.text('ESC'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Presensi');
    await tester.pump();

    expect(find.text('Pantau Presensi Harian'), findsOneWidget);
    expect(find.text('Beranda'), findsNothing);

    await tester.tap(find.text('Pantau Presensi Harian'));
    await tester.pumpAndSettle();
    expect(selectedPresensi, isTrue);
  });

  testWidgets(
      'VeloraResponsiveShell preserves IndexedStack tab state on Desktop switch',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    int tabIdx = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setLocal) {
            return VeloraResponsiveShell(
              selectedIndex: tabIdx,
              onSelectedIndexChanged: (int next) =>
                  setLocal(() => tabIdx = next),
              activePageTitle: tabIdx == 0 ? 'Beranda' : 'Pengguna',
              userName: 'Admin Uji',
              roleBadge: 'Admin',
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
              ],
              body: IndexedStack(
                index: tabIdx,
                children: const <Widget>[
                  _StatefulCounterTab(label: 'Tab0'),
                  Center(child: Text('Halaman Pengguna')),
                ],
              ),
            );
          },
        ),
      ),
    );

    expect(find.text('Tab0: 0'), findsOneWidget);
    await tester.tap(find.text('Tambah'));
    await tester.pump();
    expect(find.text('Tab0: 1'), findsOneWidget);

    // Pindah ke tab Pengguna lalu kembali ke Beranda -> counter HARUS tetap 1
    await tester.tap(find.text('Pengguna').first);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Halaman Pengguna'), findsOneWidget);

    await tester.tap(find.text('Beranda').first);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Tab0: 1'), findsOneWidget);
  });
}

class _StatefulCounterTab extends StatefulWidget {
  final String label;
  const _StatefulCounterTab({required this.label});

  @override
  State<_StatefulCounterTab> createState() => _StatefulCounterTabState();
}

class _StatefulCounterTabState extends State<_StatefulCounterTab> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text('${widget.label}: $_count'),
        TextButton(
          onPressed: () => setState(() => _count++),
          child: const Text('Tambah'),
        ),
      ],
    );
  }
}
