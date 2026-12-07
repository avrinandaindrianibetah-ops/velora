import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import '../../services/fcm_service.dart';
import '../../services/notification_service.dart';
import '../../services/schedule_reminder_service.dart';
import 'about_velora_screen.dart';
import 'change_password_screen.dart';
import 'help_guide_screen.dart';
import '../student/report_issue_screen.dart';

class SettingsMenuScreen extends StatelessWidget {
  final String role;
  final String? uid;
  final String? nama;
  final String? idNumber;
  final String? extraInfo;

  const SettingsMenuScreen({
    super.key,
    required this.role,
    this.uid,
    this.nama,
    this.idNumber,
    this.extraInfo,
  });

  String get _normalizedRole {
    final String r = role.toLowerCase().trim();
    if (r == 'admin' || r == 'operator') return 'admin';
    if (r == 'guru') return 'guru';
    return 'siswa';
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final String roleLabel = _normalizedRole == 'admin'
        ? 'Administrator VELORA'
        : _normalizedRole == 'guru'
            ? 'Guru VELORA'
            : 'VELORA';

    final NavigatorState rootNavigator = Navigator.of(
      context,
      rootNavigator: true,
    );

    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.logout_rounded,
              color: ProfileSharedWidgets.dangerRed,
              size: 22,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Konfirmasi Keluar',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: ProfileSharedWidgets.navyDark,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Apakah Anda yakin ingin keluar dari akun $roleLabel?',
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF334155),
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ProfileSharedWidgets.dangerRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(110, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Ya, Keluar',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // 1. Hentikan listener notifikasi & bersihkan registrasi FCM perangkat sebelum keluar
    NotificationService.stopListening();
    await FcmService.clearOnLogout(
      uid: uid ?? FirebaseAuth.instance.currentUser?.uid,
    );

    // 2. Bersihkan SnackBar melalui GlobalKey aplikasi (tidak menyentuh context halaman)
    NotificationService.scaffoldMessengerKey.currentState?.clearSnackBars();

    // 3. Tutup seluruh halaman pushed kembali ke root AuthGate SEBELUM signOut()
    //    agar StreamBuilder auth di AuthGate tidak membongkar tree di bawah route aktif
    if (rootNavigator.mounted) {
      rootNavigator.popUntil((route) => route.isFirst);
    }

    // 4. Beri waktu 1 frame agar animasi dialog & pop route melepas semua InheritedWidget dependent
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // 5. Keluar dari FirebaseAuth -> AuthGate otomatis menampilkan LoginScreen
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final String activeRole = _normalizedRole;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const VeloraAdaptivePageHeader(
        title: 'Pengaturan & Menu',
        subtitle: 'Akun, Keamanan & Bantuan • SMA Negeri 2 Tondano',
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: ResponsiveLayout.isDesktop(context) ? 24 : 16,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: Builder(
            builder: (BuildContext context) {
              final bool isDesktop = ResponsiveLayout.isDesktop(context);
              final Widget securityCard =
                  ProfileSharedWidgets.buildSettingsSectionCard(
                headerIcon: Icons.shield_outlined,
                headerTitle: 'Akun & Keamanan',
                items: [
                  ProfileSharedWidgets.buildSettingsMenuRow(
                    icon: Icons.lock_outline_rounded,
                    title: 'Ubah Kata Sandi',
                    onTap: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ChangePasswordScreen(),
                        ),
                      );
                    },
                  ),
                  if (activeRole == 'guru' || activeRole == 'siswa')
                    const _SmartScheduleReminderTile(),
                ],
              );

              final Widget helpCard =
                  ProfileSharedWidgets.buildSettingsSectionCard(
                headerIcon: Icons.help_outline_rounded,
                headerTitle: 'Bantuan & Informasi',
                items: [
                  if (activeRole == 'guru' || activeRole == 'siswa')
                    ProfileSharedWidgets.buildSettingsMenuRow(
                      icon: Icons.report_problem_outlined,
                      title: 'Lapor Kendala',
                      onTap: () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ReportIssueScreen(
                              role: activeRole,
                              uid: uid,
                              nama: nama,
                              idNumber: idNumber,
                              extraInfo: extraInfo,
                            ),
                          ),
                        );
                      },
                    ),
                  ProfileSharedWidgets.buildSettingsMenuRow(
                    icon: Icons.menu_book_outlined,
                    title: 'Panduan Penggunaan',
                    onTap: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) => HelpGuideScreen(role: activeRole),
                        ),
                      );
                    },
                  ),
                  ProfileSharedWidgets.buildSettingsMenuRow(
                    icon: Icons.info_outline_rounded,
                    title: 'Tentang VELORA',
                    onTap: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AboutVeloraScreen(),
                        ),
                      );
                    },
                  ),
                ],
              );

              final Widget logoutButton = SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFF5F5),
                    foregroundColor: ProfileSharedWidgets.dangerRed,
                    minimumSize: const Size(0, 48),
                    side: const BorderSide(
                      color: Color(0xFFFCA5A5),
                      width: 1.4,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _confirmLogout(context),
                  icon: const Icon(
                    Icons.logout_rounded,
                    size: 20,
                    color: ProfileSharedWidgets.dangerRed,
                  ),
                  label: Text(
                    'Keluar Akun',
                    style: AppTypography.button(
                      fontSize: 14,
                      color: ProfileSharedWidgets.dangerRed,
                    ),
                  ),
                ),
              );

              if (isDesktop) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      flex: 6,
                      child: Column(
                        children: <Widget>[
                          securityCard,
                          const SizedBox(height: 18),
                          logoutButton,
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(flex: 6, child: helpCard),
                  ],
                );
              }

              return Column(
                children: [
                  securityCard,
                  const SizedBox(height: 14),
                  helpCard,
                  const SizedBox(height: 20),
                  logoutButton,
                  const SizedBox(height: 16),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SmartScheduleReminderTile extends StatefulWidget {
  const _SmartScheduleReminderTile();

  @override
  State<_SmartScheduleReminderTile> createState() =>
      _SmartScheduleReminderTileState();
}

class _SmartScheduleReminderTileState
    extends State<_SmartScheduleReminderTile> {
  bool _enabled = true;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bool val = await ScheduleReminderService.isReminderEnabled();
    if (!mounted) return;
    setState(() {
      _enabled = val;
      _loaded = true;
    });
  }

  Future<void> _toggle(bool next) async {
    setState(() => _enabled = next);
    await ScheduleReminderService.setReminderEnabled(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            next ? const Color(0xFF059669) : const Color(0xFF0B1F4B),
        content: Text(
          next
              ? 'Pengingat jadwal pelajaran aktif (10 menit sebelum sesi dimulai).'
              : 'Pengingat jadwal pelajaran dinonaktifkan.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.notifications_active_outlined,
              size: 19,
              color: Color(0xFF0B1F4B),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pengingat Jadwal Pelajaran',
                  style: AppTypography.cardTitle(
                    fontSize: 13.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
                Text(
                  'Ingatkan 10 menit sebelum sesi KBM dimulai',
                  style: AppTypography.supporting(
                    fontSize: 11.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _enabled,
            activeTrackColor: const Color(0xFF0B1F4B),
            onChanged: _loaded ? _toggle : null,
          ),
        ],
      ),
    );
  }
}
