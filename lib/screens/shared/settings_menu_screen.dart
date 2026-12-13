import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/velora_responsive_containers.dart';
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
    if (r == 'ortu' || r == 'orang tua' || r == 'wali') return 'ortu';
    if (r == 'kepsek' ||
        r == 'kepala sekolah' ||
        r == 'wakasek' ||
        r == 'wakil kepala sekolah' ||
        r == 'pimpinan') {
      return 'kepsek';
    }
    return 'siswa';
  }

  @override
  Widget build(BuildContext context) {
    final String activeRole = _normalizedRole;
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Pengaturan',
        subtitle: 'Keamanan, Preferensi & Bantuan • SMA Negeri 2 Tondano',
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: isDesktop ? 24 : 16,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          maxWidthOverride: 960,
          child: Builder(
            builder: (BuildContext context) {
              final Widget securityCard =
                  ProfileSharedWidgets.buildSettingsSectionCard(
                headerIcon: Icons.shield_outlined,
                headerTitle: 'Keamanan & Preferensi',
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

              final Widget biometricCard =
                  ProfileSharedWidgets.buildSecuritySettingsCard(context);

              final Widget helpCard =
                  ProfileSharedWidgets.buildSettingsSectionCard(
                headerIcon: Icons.help_outline_rounded,
                headerTitle: 'Bantuan & Informasi',
                items: [
                  if (activeRole == 'guru' ||
                      activeRole == 'siswa' ||
                      activeRole == 'ortu')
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

              final Widget logoutSection = Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => ProfileSharedWidgets.confirmSignOut(context),
                    hoverColor: const Color(0xFFFFF5F5),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.logout_rounded,
                              size: 19,
                              color: AppColors.danger,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Keluar dari Akun',
                                  style: AppTypography.dataValue(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.danger,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  'Akhiri sesi masuk aktif pada perangkat ini',
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: AppColors.danger.withValues(alpha: 0.75),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );

              if (isDesktop) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          flex: 6,
                          child: Column(
                            children: <Widget>[
                              securityCard,
                              biometricCard,
                            ],
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(flex: 6, child: helpCard),
                      ],
                    ),
                    const SizedBox(height: 18),
                    logoutSection,
                    ProfileSharedWidgets.buildCopyrightFooter(),
                  ],
                );
              }

              return Column(
                children: [
                  securityCard,
                  biometricCard,
                  const SizedBox(height: 14),
                  helpCard,
                  const SizedBox(height: 14),
                  logoutSection,
                  ProfileSharedWidgets.buildCopyrightFooter(),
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
