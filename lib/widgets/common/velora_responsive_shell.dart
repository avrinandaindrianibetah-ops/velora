import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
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

/// Shell navigasi adaptif tunggal untuk seluruh peran VELORA (`Admin`, `Guru`, `Siswa`, dan `Orang Tua`):
/// - **Mobile (`< 640 px` / Android APK):** `Scaffold` + `AppBar` Navy opsional + `BottomNavigationBar` (utuh seperti native HP).
/// - **Tablet (`640 – 1023 px`):** `NavigationRail` kiri (`80 px`) + Top Bar bersih + area konten lega.
/// - **Desktop (`>= 1024 px` / Chrome Laptop):** Sidebar kiri tetap (`256 px`, latar `#FFFFFF`, border `#E2E8F0`) +
///   Top Bar bersih (`64 px`, judul halaman aktif tanpa duplikasi subjudul sekolah + indikator `Aktif • HH:mm WITA` + aksi kontekstual)
///   tanpa `BottomNavigationBar` dan tanpa ikon drawer `☰`.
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
    this.backgroundColor = const Color(0xFFF8FAFC),
    this.floatingActionButton,
    this.commandItems = const <VeloraCommandItem>[],
    this.includeDirectorySearch = false,
    this.onDirectoryUserSelected,
  });

  @override
  State<VeloraResponsiveShell> createState() => _VeloraResponsiveShellState();
}

class _VeloraResponsiveShellState extends State<VeloraResponsiveShell> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _borderColor = Color(0xFFE2E8F0);
  static const Color _activeTint = Color(0xFFEFF6FF);

  Timer? _clockTimer;
  DateTime _nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));
  bool _isPaletteOpen = false;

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
    final String h = _nowWita.hour.toString().padLeft(2, '0');
    final String m = _nowWita.minute.toString().padLeft(2, '0');
    return 'Aktif • $h:$m WITA';
  }

  Widget _buildSidebarLogo({double size = 32}) {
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

  Widget _buildDesktopSidebar() {
    final String initials = ProfileSharedWidgets.extractInitials(widget.userName);

    return Container(
      width: 256,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: _borderColor, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Sidebar: Logo 32x32 + VELORA + SMA Negeri 2 Tondano
          Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _borderColor, width: 1)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildSidebarLogo(size: 32),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VELORA',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.pageTitle(
                          fontSize: 16.5,
                          color: _navyPrimary,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'SMA Negeri 2 Tondano',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.subtitle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkMuted,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Daftar Menu Navigasi Vertikal
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
              itemCount: widget.navItems.length,
              separatorBuilder: (_, __) => const SizedBox(height: 4),
              itemBuilder: (BuildContext context, int index) {
                final VeloraShellNavItem item = widget.navItems[index];
                final bool isSelected = widget.selectedIndex == index;
                return _SidebarNavButton(
                  item: item,
                  isSelected: isSelected,
                  onTap: () => widget.onSelectedIndexChanged(index),
                );
              },
            ),
          ),

          // Footer Sidebar: Ringkasan Profil Singkat (padding lega 16 px + SafeArea agar tidak terpotong)
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _borderColor, width: 1)),
              ),
              child: MouseRegion(
                cursor: widget.onProfileTap != null
                    ? SystemMouseCursors.click
                    : MouseCursor.defer,
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    hoverColor: const Color(0xFFF8FAFC),
                    onTap: widget.onProfileTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: _navyPrimary,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              initials.isNotEmpty ? initials : 'V',
                              style: AppTypography.dataValue(
                                fontSize: 12.5,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.userName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.dataValue(
                                    fontSize: 13,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (widget.secondaryRoleBadge != null &&
                                          widget.secondaryRoleBadge!
                                              .trim()
                                              .isNotEmpty)
                                      ? '${widget.roleBadge} • ${widget.secondaryRoleBadge!.trim()}'
                                      : widget.roleBadge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.supporting(
                                    fontSize: 11.5,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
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
            child: _buildSidebarLogo(size: 30),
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

  Widget _buildCleanTopBar({required bool isDesktop}) {
    // Hindari duplikasi subjudul "SMA Negeri 2 Tondano" pada Top Bar Desktop karena sudah tampil di Sidebar
    final String rawSub = (widget.activePageSubtitle ?? '').trim();
    final bool showSubtitle = !isDesktop &&
        rawSub.isNotEmpty &&
        rawSub.toLowerCase() != 'sma negeri 2 tondano';

    return Container(
      height: 64,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 20),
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
                    fontSize: isDesktop ? 20 : 18.5,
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
          if (!isDesktop &&
              (widget.commandItems.isNotEmpty ||
                  widget.includeDirectorySearch)) ...[
            const SizedBox(width: 8),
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
          if (isDesktop) ...[
            const SizedBox(width: 12),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: InkWell(
                onTap: _openCommandPalette,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        size: 16,
                        color: AppTypography.inkMuted,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Cari cepat...',
                        style: AppTypography.supporting(
                          fontSize: 12.5,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: _borderColor),
                        ),
                        child: Text(
                          'Ctrl+K',
                          style: AppTypography.groupLabel(
                            fontSize: 10.5,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 12),
          // Status waktu aktif (Aktif • HH:mm WITA) dengan denyut halus tenang
          VeloraLiveStatusPill(label: _witaClockLabel),
          if (widget.desktopTopBarActions.isNotEmpty) ...[
            const SizedBox(width: 10),
            ...widget.desktopTopBarActions,
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isMobile = ResponsiveLayout.isMobile(context);
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    // 1. MODE MOBILE (< 640 px / Android APK) — Utuh seperti native ponsel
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

    // 2. MODE TABLET (640 – 1023 px) & DESKTOP (>= 1024 px) — Tanpa BottomNavigationBar
    // Mempertahankan widget.body (IndexedStack) secara langsung agar state & stream Firestore tidak di-reset saat berpindah tab.
    return Scaffold(
      backgroundColor: widget.backgroundColor,
      floatingActionButton: widget.floatingActionButton,
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isDesktop)
              _buildDesktopSidebar()
            else
              _buildTabletNavigationRail(),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCleanTopBar(isDesktop: isDesktop),
                  Expanded(child: widget.body),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarNavButton extends StatefulWidget {
  final VeloraShellNavItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _SidebarNavButton({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_SidebarNavButton> createState() => _SidebarNavButtonState();
}

class _SidebarNavButtonState extends State<_SidebarNavButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    const Color navy = Color(0xFF0B1F4B);
    final Color bgColor = widget.isSelected
        ? navy
        : (_hovered ? const Color(0xFFEFF6FF) : Colors.transparent);
    final Color fgColor = widget.isSelected
        ? Colors.white
        : (_hovered ? navy : const Color(0xFF1E293B));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    widget.isSelected ? widget.item.activeIcon : widget.item.icon,
                    size: 20,
                    color: fgColor,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      widget.item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.subtitle(
                        fontSize: 13.5,
                        fontWeight:
                            widget.isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: fgColor,
                      ),
                    ),
                  ),
                  if (widget.item.badgeCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: widget.isSelected
                            ? Colors.white.withValues(alpha: 0.2)
                            : const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        widget.item.badgeCount > 99
                            ? '99+'
                            : '${widget.item.badgeCount}',
                        style: AppTypography.dataValue(
                          fontSize: 11,
                          color: widget.isSelected
                              ? Colors.white
                              : const Color(0xFFDC2626),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
