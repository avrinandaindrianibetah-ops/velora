import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../screens/shared/change_password_screen.dart';
import '../../screens/shared/settings_menu_screen.dart';
import '../../services/biometric_service.dart';
import '../../services/fcm_service.dart';
import '../../services/notification_service.dart';

class ProfileSharedWidgets {
  ProfileSharedWidgets._();

  static const Color navyDark = Color(0xFF0B1F4B);
  static const Color brightBlue = Color(0xFF1E5AA8);
  static const Color bgSoft = Color(0xFFF3F6FC);
  static const Color iconTileBg = Color(0xFFEEF3FB);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color dangerRed = Color(0xFFDC2626);

  static String extractInitials(String name) {
    final List<String> words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '';
    if (words.length == 1) {
      return words.first
          .substring(0, words.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${words.first[0]}${words[1][0]}'.toUpperCase();
  }

  static Widget buildIdentityCard({
    required String namaLengkap,
    required String roleLabel,
    required IconData roleIcon,
    required Color roleBadgeBg,
    required Color roleBadgeTextColor,
    String? idLine,
    String? secondaryBadgeLabel,
    IconData? secondaryBadgeIcon,
    Color secondaryBadgeBg = const Color(0xFFF1F5F9),
    Color secondaryBadgeTextColor = const Color(0xFF0B1F4B),
    List<Widget> actions = const <Widget>[],
  }) {
    final String initials = extractInitials(namaLengkap);
    final bool showIdLine = idLine != null && idLine.trim().isNotEmpty;
    final bool showSecondaryBadge =
        secondaryBadgeLabel != null && secondaryBadgeLabel.trim().isNotEmpty;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFF5F9FF), Colors.white, Colors.white],
          stops: <double>[0.0, 0.35, 1.0],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0B0B1F4B),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 4.5,
            decoration: const BoxDecoration(
              gradient: AppColors.brandAccentGradient,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool wide = constraints.maxWidth >= 620;
                final Widget identityRow = Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: AppColors.brandHeroGradient,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x261554B5),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: initials.isNotEmpty
                          ? Text(
                              initials,
                              style: AppTypography.pageTitle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.0,
                              ),
                            )
                          : Icon(roleIcon, size: 28, color: Colors.white),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                namaLengkap,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.pageTitle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: AppTypography.inkHeading,
                                  height: 1.22,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: roleBadgeBg,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color: roleBadgeTextColor.withValues(
                                      alpha: 0.22,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      roleIcon,
                                      size: 12.5,
                                      color: roleBadgeTextColor,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      roleLabel,
                                      style: AppTypography.subtitle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: roleBadgeTextColor,
                                        height: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (showSecondaryBadge)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: secondaryBadgeBg,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: secondaryBadgeTextColor.withValues(
                                        alpha: 0.22,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      if (secondaryBadgeIcon != null) ...[
                                        Icon(
                                          secondaryBadgeIcon,
                                          size: 12.5,
                                          color: secondaryBadgeTextColor,
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Text(
                                        secondaryBadgeLabel.trim(),
                                        style: AppTypography.subtitle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: secondaryBadgeTextColor,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          if (showIdLine) ...[
                            const SizedBox(height: 5),
                            Text(
                              '${idLine.trim()} • SMA Negeri 2 Tondano',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.supporting(
                                fontSize: 12.5,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );

                if (actions.isEmpty) return identityRow;
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Expanded(child: identityRow),
                      const SizedBox(width: 16),
                      Wrap(spacing: 8, runSpacing: 8, children: actions),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    identityRow,
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static Widget buildAccountInfoCard({
    required List<Widget> rows,
    String title = 'Informasi Akun',
    String? subtitle,
  }) {
    final List<Widget> spacedChildren = <Widget>[];
    for (int i = 0; i < rows.length; i++) {
      spacedChildren.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          child: rows[i],
        ),
      );
      if (i != rows.length - 1) {
        spacedChildren.add(
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
        );
      }
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x080B1F4B),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            color: AppColors.surfaceSubtle,
            padding: const EdgeInsets.fromLTRB(20, 15, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionTitle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                if (subtitle != null && subtitle.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.supporting(
                      fontSize: 12,
                      color: AppTypography.inkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          ...spacedChildren,
        ],
      ),
    );
  }

  static Widget buildInfoRow({
    required IconData icon,
    required String label,
    String? value,
    bool isMutedValue = false,
    bool isNumericOrCode = false,
    Widget? trailingWidget,
  }) {
    final TextStyle valueStyle = AppTypography.dataValue(
      fontSize: 13.5,
      fontWeight: isMutedValue ? FontWeight.w400 : FontWeight.w600,
      color: isMutedValue ? AppTypography.inkHint : AppTypography.inkHeading,
      height: 1.35,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.skySoft,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 15.5, color: AppColors.cobalt),
        ),
        const SizedBox(width: 11),
        Text(
          label,
          style: AppTypography.supporting(
            fontSize: 13,
            fontWeight: FontWeight.w400,
            color: AppTypography.inkMuted,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: trailingWidget != null
              ? Align(
                  alignment: Alignment.centerRight,
                  child: trailingWidget,
                )
              : Text(
                  value ?? '-',
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: valueStyle,
                ),
        ),
      ],
    );
  }

  /// Panel aksi keamanan & pengaturan akun standar profesional untuk halaman Profil.
  static Widget buildAccountActionsCard(
    BuildContext context, {
    required String role,
    String? uid,
    String? nama,
    String? idNumber,
    String? extraInfo,
    VoidCallback? onLogout,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x080B1F4B),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: double.infinity,
            color: AppColors.surfaceSubtle,
            padding: const EdgeInsets.fromLTRB(20, 15, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Keamanan & Preferensi',
                  style: AppTypography.sectionTitle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Kelola kata sandi, pengaturan sistem, dan sesi masuk Anda',
                  style: AppTypography.supporting(
                    fontSize: 12,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          _buildActionRow(
            icon: Icons.lock_outline_rounded,
            title: 'Ubah Kata Sandi',
            subtitle: 'Perbarui kata sandi masuk akun VELORA secara berkala',
            onTap: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ChangePasswordScreen(),
                ),
              );
            },
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          _buildActionRow(
            icon: Icons.tune_outlined,
            title: 'Pengaturan & Panduan Aplikasi',
            subtitle: 'Pengingat jadwal, panduan penggunaan, dan informasi aplikasi',
            onTap: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsMenuScreen(
                    role: role,
                    uid: uid,
                    nama: nama,
                    idNumber: idNumber,
                    extraInfo: extraInfo,
                  ),
                ),
              );
            },
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          _buildActionRow(
            icon: Icons.logout_rounded,
            title: 'Keluar dari Akun',
            subtitle: 'Akhiri sesi aktif pada perangkat ini',
            isDestructive: true,
            onTap: onLogout ?? () => confirmSignOut(context),
          ),
        ],
      ),
    );
  }

  static Widget _buildActionRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final Color accent = isDestructive ? dangerRed : AppColors.cobalt;
    final Color tileBg =
        isDestructive ? const Color(0xFFFEF2F2) : AppColors.skySoft;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: isDestructive
            ? const Color(0xFFFFF5F5)
            : const Color(0xFFF5F9FF),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tileBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 17.5, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppTypography.subtitle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: isDestructive
                            ? dangerRed
                            : AppTypography.inkHeading,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: isDestructive
                    ? dangerRed.withValues(alpha: 0.7)
                    : AppTypography.inkHint,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> confirmSignOut(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('Keluar dari Akun?'),
        content: const Text(
          'Sesi Anda akan diakhiri dan Anda akan kembali ke halaman masuk VELORA.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final String? uid = FirebaseAuth.instance.currentUser?.uid;
      try {
        NotificationService.stopListening();
      } catch (_) {}
      try {
        await FcmService.clearOnLogout(uid: uid);
      } catch (_) {}
      NotificationService.scaffoldMessengerKey.currentState?.clearSnackBars();
      await FirebaseAuth.instance.signOut();
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true)
            .popUntil((Route<dynamic> route) => route.isFirst);
      }
    }
  }

  static Widget buildChipListRow({
    required IconData icon,
    required String label,
    required List<String> items,
    String emptyText = 'Belum diatur',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconTileBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: brightBlue),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.supporting(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400,
                  color: AppTypography.inkMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(left: 44),
          child: items.isEmpty
              ? Text(
                  emptyText,
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkHint,
                  ),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: items.map((item) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: iconTileBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item,
                        style: AppTypography.subtitle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: navyDark,
                          height: 1.25,
                        ),
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  static Widget buildSettingsSectionCard({
    required IconData headerIcon,
    required String headerTitle,
    required List<Widget> items,
  }) {
    final List<Widget> dividedItems = <Widget>[];
    for (int i = 0; i < items.length; i++) {
      dividedItems.add(items[i]);
      if (i != items.length - 1) {
        dividedItems.add(
          const Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: Color(0xFFE2E8F0),
          ),
        );
      }
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: navyDark.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(headerIcon, size: 18, color: navyDark),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    headerTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.sectionTitle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTypography.inkHeading,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...dividedItems,
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  static Widget buildSettingsMenuRow({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconTileBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 19, color: navyDark),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.dataValue(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTypography.inkHeading,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppTypography.inkMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget buildCopyrightFooter({
    EdgeInsetsGeometry padding = const EdgeInsets.only(top: 20, bottom: 8),
  }) {
    final int year = DateTime.now().year;
    return Padding(
      padding: padding,
      child: SizedBox(
        width: double.infinity,
        child: Text(
          '© $year VELORA • SMA Negeri 2 Tondano',
          textAlign: TextAlign.center,
          style: AppTypography.supporting(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppTypography.inkMuted,
          ),
        ),
      ),
    );
  }

  static Widget buildSecuritySettingsCard(BuildContext context) {
    return const _BiometricSecurityCard();
  }
}

class _BiometricSecurityCard extends StatefulWidget {
  const _BiometricSecurityCard();

  @override
  State<_BiometricSecurityCard> createState() => _BiometricSecurityCardState();
}

class _BiometricSecurityCardState extends State<_BiometricSecurityCard> {
  bool _isLoading = true;
  bool _isAvailable = false;
  bool _isEnabled = false;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final bool available = await BiometricService.isBiometricAvailable();
    final bool enabled = available
        ? await BiometricService.isBiometricEnabled()
        : false;
    if (!mounted) return;
    setState(() {
      _isAvailable = available;
      _isEnabled = enabled;
      _isLoading = false;
    });
  }

  Future<void> _onToggle(bool nextValue) async {
    if (_isUpdating) return;
    setState(() => _isUpdating = true);
    try {
      if (nextValue) {
        final bool verified = await BiometricService.authenticate(
          reason:
              'Verifikasi identitas Anda untuk mengaktifkan kunci biometrik VELORA',
        );
        if (!verified) {
          if (mounted) {
            setState(() => _isUpdating = false);
          }
          return;
        }
      }
      await BiometricService.setBiometricEnabled(nextValue);
      if (!mounted) return;
      setState(() {
        _isEnabled = nextValue;
        _isUpdating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor:
              nextValue ? ProfileSharedWidgets.greenSuccess : ProfileSharedWidgets.navyDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            nextValue
                ? 'Kunci aplikasi biometrik diaktifkan.'
                : 'Kunci aplikasi biometrik dinonaktifkan.',
            style: AppTypography.subtitle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _isUpdating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || !_isAvailable) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'KEAMANAN',
              style: AppTypography.groupLabel(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTypography.inkMuted,
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          SwitchListTile(
            value: _isEnabled,
            activeThumbColor: ProfileSharedWidgets.greenSuccess,
            activeTrackColor:
                ProfileSharedWidgets.greenSuccess.withValues(alpha: 0.35),
            title: Text(
              'Kunci Aplikasi Biometrik',
              style: AppTypography.dataValue(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTypography.inkHeading,
              ),
            ),
            subtitle: Text(
              'Gunakan Sidik Jari atau Face ID saat membuka aplikasi',
              style: AppTypography.supporting(
                fontSize: 12,
                color: AppTypography.inkMuted,
              ),
            ),
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF2FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.fingerprint_rounded,
                color: ProfileSharedWidgets.brightBlue,
                size: 22,
              ),
            ),
            onChanged: _isUpdating ? null : _onToggle,
          ),
        ],
      ),
    );
  }
}
