import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../screens/shared/help_guide_screen.dart';
import 'profile_shared_widgets.dart';
import 'velora_command_palette.dart';
import 'velora_motion.dart';

class VeloraShellNavItem {
  final String label;
  final String? shortLabel;
  final String? description;
  final IconData icon;
  final IconData activeIcon;
  final int badgeCount;

  const VeloraShellNavItem({
    required this.label,
    this.shortLabel,
    this.description,
    required this.icon,
    required this.activeIcon,
    this.badgeCount = 0,
  });
}

/// Pintasan halaman operasional pada panel laci Direktori Modul Desktop.
class VeloraSidebarShortcutItem {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final int badgeCount;

  const VeloraSidebarShortcutItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
  });
}

/// Grup seksi navigasi pada panel laci Direktori Modul Desktop (mis. OPERASIONAL, AKADEMIK, SISTEM).
class VeloraSidebarShortcutSection {
  final String title;
  final List<VeloraSidebarShortcutItem> items;

  const VeloraSidebarShortcutSection({
    required this.title,
    required this.items,
  });
}

/// Shell navigasi adaptif tunggal khas VELORA (`SMA Negeri 2 Tondano`):
/// - **Mobile (`< 640 px` / Android APK):** `Scaffold` + `AppBar` Navy + `BottomNavigationBar` native.
/// - **Tablet (`640 – 1023 px`):** `NavigationRail` kiri (`80 px`) + Top Bar bersih.
/// - **Desktop (`>= 1024 px` / Chrome Laptop):** Top Navigation Bar institusional khas VELORA
///   dengan tab bergaris bawah Navy aktif, utilitas terintegrasi (`Cari cepat Ctrl+K`, `Modul`,
///   `Panduan`, jam WITA, chip akun Navy persegi membulat), dan kanvas lapang bebas tombol melayang.
class VeloraResponsiveShell extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelectedIndexChanged;
  final List<VeloraShellNavItem> navItems;
  final Widget body;
  final PreferredSizeWidget? mobileAppBar;
  final Widget? mobileBottomNavigationBar;
  final String activePageTitle;
  final String? activePageSubtitle;
  final List<Widget> desktopTopBarActions;
  final String userName;
  final String roleBadge;
  final String? secondaryRoleBadge;
  final VoidCallback? onProfileTap;
  final Color backgroundColor;
  final Widget? floatingActionButton;
  final List<VeloraCommandItem> commandItems;
  final bool includeDirectorySearch;
  final ValueChanged<VeloraDirectoryUserResult>? onDirectoryUserSelected;
  final List<VeloraSidebarShortcutSection> sidebarSections;

  const VeloraResponsiveShell({
    super.key,
    required this.selectedIndex,
    required this.onSelectedIndexChanged,
    required this.navItems,
    required this.body,
    this.mobileAppBar,
    this.mobileBottomNavigationBar,
    required this.activePageTitle,
    this.activePageSubtitle,
    this.desktopTopBarActions = const <Widget>[],
    required this.userName,
    required this.roleBadge,
    this.secondaryRoleBadge,
    this.onProfileTap,
    this.backgroundColor = AppColors.background,
    this.floatingActionButton,
    this.commandItems = const <VeloraCommandItem>[],
    this.includeDirectorySearch = false,
    this.onDirectoryUserSelected,
    this.sidebarSections = const <VeloraSidebarShortcutSection>[],
  });

  @override
  State<VeloraResponsiveShell> createState() => _VeloraResponsiveShellState();
}

class _VeloraResponsiveShellState extends State<VeloraResponsiveShell> {
  static const Color _navyPrimary = AppColors.primary;
  static const Color _borderColor = AppColors.border;
  static const Color _activeTint = Color(0xFFEAF3FF);

  Timer? _clockTimer;
  DateTime _nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));
  bool _isPaletteOpen = false;
  bool _isModuleDrawerOpen = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalShortcut);
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() {
        _nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));
      });
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalShortcut);
    _clockTimer?.cancel();
    super.dispose();
  }

  bool _handleGlobalShortcut(KeyEvent event) {
    if (!mounted || _isPaletteOpen) return false;
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyK) return false;
    final bool modPressed = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (!modPressed) return false;
    final ModalRoute<dynamic>? route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (ResponsiveLayout.isMobile(context)) return false;
    _openCommandPalette();
    return true;
  }

  String get _witaClockLabel {
    const List<String> days = <String>[
      'Sen',
      'Sel',
      'Rab',
      'Kam',
      'Jum',
      'Sab',
      'Min',
    ];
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
    final String dayName = days[(_nowWita.weekday - 1).clamp(0, 6)];
    final String monthName = months[(_nowWita.month - 1).clamp(0, 11)];
    final String h = _nowWita.hour.toString().padLeft(2, '0');
    final String m = _nowWita.minute.toString().padLeft(2, '0');
    return '$dayName, ${_nowWita.day} $monthName • $h:$m WITA';
  }

  Widget _buildBrandLogo({double size = 32}) {
    return Image.asset(
      'assets/app_logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _navyPrimary,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'V',
          style: AppTypography.pageTitle(
            fontSize: size * 0.56,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Future<void> _openCommandPalette() async {
    if (_isPaletteOpen || !mounted) return;
    _isPaletteOpen = true;
    final List<VeloraCommandItem> items = <VeloraCommandItem>[
      for (int i = 0; i < widget.navItems.length; i++)
        VeloraCommandItem(
          title: widget.navItems[i].label,
          subtitle: widget.navItems[i].description ??
              'Halaman ${widget.navItems[i].label}',
          category: 'Navigasi Utama',
          icon: widget.navItems[i].activeIcon,
          onSelect: () => widget.onSelectedIndexChanged(i),
        ),
      ...widget.commandItems,
    ];
    try {
      await showVeloraCommandPalette(
        context: context,
        items: items,
        includeFirestoreUsers: widget.includeDirectorySearch,
        onUserSelected: widget.onDirectoryUserSelected,
      );
    } finally {
      _isPaletteOpen = false;
    }
  }

  void _openHelpGuide() {
    final String roleKey = widget.roleBadge.toLowerCase();
    final String guideRole;
    if (roleKey.contains('admin') || roleKey.contains('operator')) {
      guideRole = 'admin';
    } else if (roleKey.contains('kepsek') ||
        roleKey.contains('kepala') ||
        roleKey.contains('wakasek') ||
        roleKey.contains('pimpinan')) {
      guideRole = 'kepsek';
    } else if (roleKey.contains('ortu') ||
        roleKey.contains('orang tua') ||
        roleKey.contains('wali murid')) {
      guideRole = 'ortu';
    } else if (roleKey.contains('guru')) {
      guideRole = 'guru';
    } else {
      guideRole = 'siswa';
    }
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => HelpGuideScreen(role: guideRole),
      ),
    );
  }

  /// Header Navigasi Horizontal Khas VELORA:
  /// - Tab navigasi horizontal dengan indikator garis bawah Navy (`2.5 px`) yang presisi
  /// - Utilitas terintegrasi langsung di Top Bar (`Cari cepat`, `Modul`, `Panduan`, jam WITA)
  /// - Identitas akun monogram persegi membulat Navy khas VELORA (bukan lingkaran abu-abu)
  Widget _buildDesktopPortalHeader() {
    final String initials = ProfileSharedWidgets.extractInitials(widget.userName);
    final String roleSubtitle = (widget.secondaryRoleBadge != null &&
            widget.secondaryRoleBadge!.trim().isNotEmpty)
        ? '${widget.roleBadge} • ${widget.secondaryRoleBadge!.trim()}'
        : widget.roleBadge;
    final bool hasDrawer = widget.sidebarSections.isNotEmpty;
    final double width = MediaQuery.sizeOf(context).width;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Pita Gradasi Identitas Resmi VELORA (Navy -> Cobalt -> Sky Cyan)
        Container(
          height: 3.5,
          decoration: const BoxDecoration(
            gradient: AppColors.brandAccentGradient,
          ),
        ),
        Container(
          height: 62,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: _borderColor, width: 1)),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Color(0x0A0B1F4B),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          padding: EdgeInsets.symmetric(horizontal: width >= 1360 ? 24 : 16),
          child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // 1. Identitas Resmi VELORA
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _buildBrandLogo(size: 30),
              const SizedBox(width: 9),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'VELORA',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.pageTitle(
                      fontSize: 15.5,
                      color: _navyPrimary,
                      letterSpacing: 0.3,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'SMA Negeri 2 Tondano',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: AppTypography.inkMuted,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(width: width >= 1360 ? 18 : 12),
          Center(child: Container(width: 1, height: 24, color: _borderColor)),
          SizedBox(width: width >= 1360 ? 10 : 8),

          // 2. Tab Navigasi Horizontal Khas VELORA (seluruh tab tampil penuh tanpa terpotong)
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (int i = 0; i < widget.navItems.length; i++) ...[
                    _VeloraTopNavTab(
                      item: widget.navItems[i],
                      isSelected: widget.selectedIndex == i,
                      onTap: () => widget.onSelectedIndexChanged(i),
                    ),
                    if (i < widget.navItems.length - 1)
                      const SizedBox(width: 2),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),

          // 3. Utilitas Terintegrasi Responsif (mencegah tab navigasi pernah terpotong)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.commandItems.isNotEmpty ||
                  widget.includeDirectorySearch) ...[
                if (width >= 1440)
                  _DesktopSearchTrigger(onTap: _openCommandPalette)
                else
                  _VeloraHeaderUtilityButton(
                    icon: Icons.search_rounded,
                    tooltip: 'Cari cepat (Ctrl+K)',
                    onTap: _openCommandPalette,
                  ),
                const SizedBox(width: 6),
              ],
              if (hasDrawer) ...[
                _VeloraHeaderUtilityButton(
                  key: const Key('velora_module_drawer_toggle'),
                  icon: Icons.apps_rounded,
                  label: width >= 1360 ? 'Modul' : null,
                  tooltip: _isModuleDrawerOpen
                      ? 'Tutup Direktori Modul'
                      : 'Buka Direktori Modul',
                  isActive: _isModuleDrawerOpen,
                  onTap: () => setState(
                    () => _isModuleDrawerOpen = !_isModuleDrawerOpen,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (width >= 1320) ...[
                _VeloraHeaderUtilityButton(
                  icon: Icons.help_outline_rounded,
                  tooltip: 'Panduan Penggunaan VELORA',
                  onTap: _openHelpGuide,
                ),
              ],
              if (width >= 1520) ...[
                const SizedBox(width: 8),
                VeloraLiveStatusPill(label: _witaClockLabel),
              ],
              if (widget.desktopTopBarActions.isNotEmpty) ...[
                const SizedBox(width: 6),
                ...widget.desktopTopBarActions.map(
                  (Widget action) => Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: action,
                  ),
                ),
              ],
              const SizedBox(width: 6),
              Container(width: 1, height: 22, color: _borderColor),
              const SizedBox(width: 6),

              // Chip Akun Khas VELORA (Monogram Persegi Membulat Navy)
              Tooltip(
                message: '${widget.userName} • $roleSubtitle',
                child: MouseRegion(
                  cursor: widget.onProfileTap != null
                      ? SystemMouseCursors.click
                      : MouseCursor.defer,
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      hoverColor: const Color(0xFFF3F8FF),
                      onTap: widget.onProfileTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                gradient: AppColors.brandHeroGradient,
                                borderRadius: BorderRadius.circular(9),
                                boxShadow: const <BoxShadow>[
                                  BoxShadow(
                                    color: Color(0x241554B5),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                initials.isNotEmpty ? initials : 'V',
                                style: AppTypography.dataValue(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (width >= 1320) ...[
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 140),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      widget.userName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.dataValue(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppTypography.inkHeading,
                                        height: 1.2,
                                      ),
                                    ),
                                    Text(
                                      roleSubtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.caption(
                                        fontSize: 11,
                                        color: AppTypography.inkMuted,
                                        height: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
        ),
      ],
    );
  }

  /// Panel Direktori Modul Samping Kanan yang dibuka dari tombol `Modul` di Top Bar.
  Widget _buildCollapsibleRightModuleDrawer() {
    return Container(
      width: 280,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(left: BorderSide(color: _borderColor, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
            decoration: const BoxDecoration(
              color: AppColors.surfaceSubtle,
              border: Border(bottom: BorderSide(color: _borderColor)),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.skySoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.apps_rounded,
                    size: 16,
                    color: AppColors.cobalt,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Direktori Modul',
                        style: AppTypography.cardTitle(
                          fontSize: 14,
                          color: AppTypography.inkHeading,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Navigasi langsung layanan VELORA',
                        style: AppTypography.caption(
                          fontSize: 11.5,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup Direktori Modul',
                  onPressed: () => setState(() => _isModuleDrawerOpen = false),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
              children: <Widget>[
                for (int s = 0; s < widget.sidebarSections.length; s++) ...[
                  if (s > 0) const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                    child: Text(
                      widget.sidebarSections[s].title.toUpperCase(),
                      style: AppTypography.groupLabel(
                        fontSize: 10.5,
                        color: AppTypography.inkHint,
                      ),
                    ),
                  ),
                  for (final VeloraSidebarShortcutItem shortcut
                      in widget.sidebarSections[s].items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: _DrawerShortcutButton(
                        item: shortcut,
                        onAfterTap: () {
                          if (mounted) {
                            setState(() => _isModuleDrawerOpen = false);
                          }
                        },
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

  Widget _buildTabletNavigationRail() {
    return Container(
      width: 80,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: _borderColor, width: 1)),
      ),
      child: Column(
        children: [
          Container(
            height: 64,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _borderColor, width: 1)),
            ),
            child: _buildBrandLogo(size: 30),
          ),
          Expanded(
            child: NavigationRail(
              selectedIndex: widget.selectedIndex.clamp(
                0,
                widget.navItems.length - 1,
              ),
              onDestinationSelected: widget.onSelectedIndexChanged,
              backgroundColor: Colors.white,
              minWidth: 78,
              labelType: NavigationRailLabelType.all,
              useIndicator: true,
              indicatorColor: _activeTint,
              selectedIconTheme: const IconThemeData(
                color: _navyPrimary,
                size: 22,
              ),
              unselectedIconTheme: const IconThemeData(
                color: Color(0xFF64748B),
                size: 21,
              ),
              selectedLabelTextStyle: AppTypography.subtitle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _navyPrimary,
              ),
              unselectedLabelTextStyle: AppTypography.supporting(
                fontSize: 11,
                color: AppTypography.inkMuted,
              ),
              destinations: widget.navItems
                  .map(
                    (VeloraShellNavItem item) => NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.activeIcon),
                      label: Text(
                        item.shortLabel ?? item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabletTopBar() {
    final String rawSub = (widget.activePageSubtitle ?? '').trim();
    final bool showSubtitle =
        rawSub.isNotEmpty && rawSub.toLowerCase() != 'sma negeri 2 tondano';
    final bool hasDrawer = widget.sidebarSections.isNotEmpty;
    final String initials = ProfileSharedWidgets.extractInitials(widget.userName);

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _borderColor, width: 1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.activePageTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.pageTitle(
                    fontSize: 18.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
                if (showSubtitle) ...[
                  const SizedBox(height: 1),
                  Text(
                    rawSub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.supporting(
                      fontSize: 12,
                      color: AppTypography.inkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.commandItems.isNotEmpty ||
              widget.includeDirectorySearch) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Cari menu & fitur (Ctrl+K)',
              onPressed: _openCommandPalette,
              icon: const Icon(
                Icons.search_rounded,
                size: 20,
                color: _navyPrimary,
              ),
            ),
          ],
          if (hasDrawer) ...[
            const SizedBox(width: 4),
            _VeloraHeaderUtilityButton(
              icon: Icons.apps_rounded,
              tooltip: _isModuleDrawerOpen
                  ? 'Tutup Direktori Modul'
                  : 'Buka Direktori Modul',
              isActive: _isModuleDrawerOpen,
              onTap: () =>
                  setState(() => _isModuleDrawerOpen = !_isModuleDrawerOpen),
            ),
          ],
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Panduan Penggunaan VELORA',
            onPressed: _openHelpGuide,
            icon: const Icon(
              Icons.help_outline_rounded,
              size: 20,
              color: _navyPrimary,
            ),
          ),
          const SizedBox(width: 6),
          VeloraLiveStatusPill(label: _witaClockLabel),
          if (widget.desktopTopBarActions.isNotEmpty) ...[
            const SizedBox(width: 8),
            ...widget.desktopTopBarActions,
          ],
          if (widget.onProfileTap != null) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: '${widget.userName} • ${widget.roleBadge}',
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: widget.onProfileTap,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    gradient: AppColors.brandHeroGradient,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initials.isNotEmpty ? initials : 'V',
                    style: AppTypography.dataValue(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isMobile = ResponsiveLayout.isMobile(context);
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    // 1. MODE MOBILE (< 640 px / Android APK)
    if (isMobile) {
      return Scaffold(
        backgroundColor: widget.backgroundColor,
        appBar: widget.mobileAppBar,
        body: widget.body,
        floatingActionButton: widget.floatingActionButton,
        bottomNavigationBar: widget.mobileBottomNavigationBar ??
            BottomNavigationBar(
              currentIndex:
                  widget.selectedIndex.clamp(0, widget.navItems.length - 1),
              onTap: widget.onSelectedIndexChanged,
              type: BottomNavigationBarType.fixed,
              backgroundColor: Colors.white,
              selectedItemColor: _navyPrimary,
              unselectedItemColor: AppTypography.inkHint,
              selectedLabelStyle: AppTypography.subtitle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _navyPrimary,
              ),
              unselectedLabelStyle: AppTypography.supporting(
                fontSize: 11.5,
                color: AppTypography.inkHint,
              ),
              elevation: 8,
              items: widget.navItems
                  .map(
                    (VeloraShellNavItem item) => BottomNavigationBarItem(
                      icon: Icon(item.icon),
                      activeIcon: Icon(item.activeIcon),
                      label: item.shortLabel ?? item.label,
                    ),
                  )
                  .toList(),
            ),
      );
    }

    // 2. MODE TABLET (640 – 1023 px)
    if (!isDesktop) {
      final bool hasDrawer = widget.sidebarSections.isNotEmpty;
      return Scaffold(
        backgroundColor: widget.backgroundColor,
        floatingActionButton: widget.floatingActionButton,
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTabletNavigationRail(),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildTabletTopBar(),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: widget.body),
                          if (hasDrawer && _isModuleDrawerOpen)
                            _buildCollapsibleRightModuleDrawer(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 3. MODE DESKTOP (>= 1024 px) — Header Horizontal Khas VELORA + Kanvas Ice-Slate Sejuk
    final bool hasDrawer = widget.sidebarSections.isNotEmpty;
    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: widget.floatingActionButton,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildDesktopPortalHeader(),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(child: widget.body),
                  if (hasDrawer && _isModuleDrawerOpen)
                    _buildCollapsibleRightModuleDrawer(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tab Navigasi Atas Khas VELORA dengan garis bawah aktif Navy `2.5 px` dan ikon tipis.
class _VeloraTopNavTab extends StatefulWidget {
  final VeloraShellNavItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _VeloraTopNavTab({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_VeloraTopNavTab> createState() => _VeloraTopNavTabState();
}

class _VeloraTopNavTabState extends State<_VeloraTopNavTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    const Color navy = AppColors.primary;
    const Color cobalt = AppColors.cobalt;
    final Color fgColor = widget.isSelected
        ? navy
        : (_hovered ? cobalt : AppTypography.inkMuted);
    final Color iconColor = widget.isSelected
        ? cobalt
        : (_hovered ? cobalt : AppTypography.inkMuted);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        hoverColor: const Color(0xFFF3F8FF),
        splashColor: const Color(0x121554B5),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: widget.isSelected
                    ? const Color(0xFFF0F6FF)
                    : Colors.transparent,
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    widget.isSelected
                        ? widget.item.activeIcon
                        : widget.item.icon,
                    size: 15.5,
                    color: iconColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.subtitle(
                      fontSize: 13,
                      fontWeight:
                          widget.isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: fgColor,
                    ),
                  ),
                  if (widget.item.badgeCount > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        widget.item.badgeCount > 99
                            ? '99+'
                            : '${widget.item.badgeCount}',
                        style: AppTypography.caption(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.isSelected)
              Positioned(
                left: 8,
                right: 8,
                bottom: 0,
                child: Container(
                  height: 3,
                  decoration: const BoxDecoration(
                    gradient: AppColors.brandAccentGradient,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(3),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VeloraHeaderUtilityButton extends StatefulWidget {
  final IconData icon;
  final String? label;
  final String tooltip;
  final bool isActive;
  final VoidCallback onTap;

  const _VeloraHeaderUtilityButton({
    super.key,
    required this.icon,
    this.label,
    required this.tooltip,
    this.isActive = false,
    required this.onTap,
  });

  @override
  State<_VeloraHeaderUtilityButton> createState() =>
      _VeloraHeaderUtilityButtonState();
}

class _VeloraHeaderUtilityButtonState
    extends State<_VeloraHeaderUtilityButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    const Color cobalt = AppColors.cobalt;
    final bool hasLabel =
        widget.label != null && widget.label!.trim().isNotEmpty;
    final Color bgColor = widget.isActive
        ? AppColors.skySoft
        : (_hovered ? const Color(0xFFF3F7FD) : Colors.white);
    final Color borderColor = widget.isActive
        ? cobalt.withValues(alpha: 0.42)
        : (_hovered ? const Color(0xFFBDD4F2) : AppColors.border);
    final Color fgColor = widget.isActive
        ? cobalt
        : (_hovered ? AppColors.primary : AppTypography.inkSecondary);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(9),
            child: Container(
              height: 36,
              padding: EdgeInsets.symmetric(horizontal: hasLabel ? 11 : 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(widget.icon, size: 16.5, color: fgColor),
                  if (hasLabel) ...[
                    const SizedBox(width: 6),
                    Text(
                      widget.label!,
                      style: AppTypography.subtitle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: fgColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopSearchTrigger extends StatefulWidget {
  final VoidCallback onTap;

  const _DesktopSearchTrigger({required this.onTap});

  @override
  State<_DesktopSearchTrigger> createState() => _DesktopSearchTriggerState();
}

class _DesktopSearchTriggerState extends State<_DesktopSearchTrigger> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: _hovered ? const Color(0xFFEAF3FF) : const Color(0xFFF4F8FF),
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: _hovered
                    ? const Color(0xFF93C5FD)
                    : AppColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: AppColors.cobalt,
                ),
                const SizedBox(width: 7),
                Text(
                  'Cari cepat...',
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    'Ctrl+K',
                    style: AppTypography.groupLabel(
                      fontSize: 10,
                      color: AppTypography.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawerShortcutButton extends StatefulWidget {
  final VeloraSidebarShortcutItem item;
  final VoidCallback onAfterTap;

  const _DrawerShortcutButton({
    required this.item,
    required this.onAfterTap,
  });

  @override
  State<_DrawerShortcutButton> createState() => _DrawerShortcutButtonState();
}

class _DrawerShortcutButtonState extends State<_DrawerShortcutButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    const Color navy = Color(0xFF0B1F4B);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: _hovered ? const Color(0xFFF1F5F9) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            widget.onAfterTap();
            widget.item.onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: <Widget>[
                Icon(
                  widget.item.icon,
                  size: 17,
                  color: _hovered ? navy : AppTypography.inkMuted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.supporting(
                      fontSize: 13,
                      fontWeight: _hovered ? FontWeight.w500 : FontWeight.w400,
                      color: _hovered ? navy : AppTypography.inkSecondary,
                    ),
                  ),
                ),
                if (widget.item.badgeCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.item.badgeCount > 99
                          ? '99+'
                          : '${widget.item.badgeCount}',
                      style: AppTypography.dataValue(
                        fontSize: 10.5,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
