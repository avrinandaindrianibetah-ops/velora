import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../services/biometric_service.dart';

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
    Color secondaryBadgeBg = const Color(0xFFEEF2FF),
    Color secondaryBadgeTextColor = const Color(0xFF1E40AF),
  }) {
    final String initials = extractInitials(namaLengkap);
    final bool showIdLine = idLine != null && idLine.trim().isNotEmpty;
    final bool showSecondaryBadge =
        secondaryBadgeLabel != null && secondaryBadgeLabel.trim().isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: navyDark.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: navyDark,
            ),
            child: Center(
              child: initials.isNotEmpty
                  ? Text(
                      initials,
                      style: AppTypography.primaryInfo(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 0.0,
                      ),
                    )
                  : Icon(roleIcon, size: 30, color: Colors.white),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  namaLengkap,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTypography.inkHeading,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: roleBadgeBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(roleIcon, size: 13, color: roleBadgeTextColor),
                          const SizedBox(width: 5),
                          Text(
                            roleLabel,
                            style: AppTypography.subtitle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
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
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: secondaryBadgeBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: secondaryBadgeTextColor.withValues(
                              alpha: 0.22,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (secondaryBadgeIcon != null) ...[
                              Icon(
                                secondaryBadgeIcon,
                                size: 13,
                                color: secondaryBadgeTextColor,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Text(
                              secondaryBadgeLabel.trim(),
                              style: AppTypography.subtitle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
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
                  const SizedBox(height: 6),
                  Text(
                    idLine.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.clockStatus(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppTypography.inkMuted,
                      letterSpacing: 0.15,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget buildAccountInfoCard({
    required List<Widget> rows,
    String title = 'Informasi Akun',
  }) {
    final List<Widget> spacedChildren = <Widget>[];
    for (int i = 0; i < rows.length; i++) {
      spacedChildren.add(rows[i]);
      if (i != rows.length - 1) {
        spacedChildren.add(
          const Divider(height: 22, color: Color(0xFFE2E8F0)),
        );
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.badge_outlined,
                size: 19,
                color: brightBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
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
          const SizedBox(height: 14),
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
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: iconTileBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: brightBlue),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: AppTypography.supporting(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            color: AppTypography.inkMuted,
          ),
        ),
        const SizedBox(width: 12),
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
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(vertical: 12),
  }) {
    return Padding(
      padding: padding,
      child: SizedBox(
        width: double.infinity,
        child: Text(
          '© 2026 VELORA',
          textAlign: TextAlign.center,
          style: AppTypography.supporting(
            fontSize: 12,
            fontWeight: FontWeight.w400,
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
