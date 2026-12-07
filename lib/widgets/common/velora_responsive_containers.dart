import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';

enum ResponsivePageWidth {
  /// Dashboard, tabel data, jadwal, monitoring, rekap, perangkat, aktivitas (`maxWidth: 1680`, full-width laptop).
  wide,

  /// Halaman form, pengaturan, profil, ganti sandi, panduan, detail sesi (`maxWidth: 1440`, full-width workspace).
  form,

  /// Tampilan siswa pada layar lebar (`maxWidth: 1080`).
  studentTablet,
}

/// Pembungkus konten halaman adaptif agar tidak pernah melar tak terkendali di monitor lebar,
/// sekaligus mempertahankan tata letak penuh dan ergonomis pada ponsel Android (`< 640 px`).
class ResponsivePageContainer extends StatelessWidget {
  final Widget child;
  final ResponsivePageWidth type;
  final double? maxWidthOverride;
  final EdgeInsetsGeometry? padding;
  final bool applyHorizontalPadding;
  final AlignmentGeometry alignment;

  const ResponsivePageContainer({
    super.key,
    required this.child,
    this.type = ResponsivePageWidth.wide,
    this.maxWidthOverride,
    this.padding,
    this.applyHorizontalPadding = false,
    this.alignment = Alignment.topCenter,
  });

  double get _resolvedMaxWidth {
    if (maxWidthOverride != null) return maxWidthOverride!;
    switch (type) {
      case ResponsivePageWidth.wide:
        return ResponsiveLayout.wideMaxWidth;
      case ResponsivePageWidth.form:
        return ResponsiveLayout.formMaxWidth;
      case ResponsivePageWidth.studentTablet:
        return ResponsiveLayout.studentTabletMaxWidth;
    }
  }

  @override
  Widget build(BuildContext context) {
    final double maxW = _resolvedMaxWidth;
    final EdgeInsetsGeometry? effectivePadding = padding ??
        (applyHorizontalPadding
            ? EdgeInsets.symmetric(
                horizontal: ResponsiveLayout.horizontalPadding(context),
              )
            : null);

    Widget content = child;
    if (effectivePadding != null) {
      content = Padding(padding: effectivePadding, child: content);
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth > maxW) {
          return Align(
            alignment: alignment,
            // Penting: saat berada di slot tinggi bebas (seperti Scaffold.bottomNavigationBar
            // atau SingleChildScrollView), heightFactor=1.0 mencegah Align meluas penuh
            // menutupi body dengan layar putih kosong.
            heightFactor: constraints.hasTightHeight ? null : 1.0,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxW),
              child: SizedBox(width: maxW, child: content),
            ),
          );
        }
        return content;
      },
    );
  }
}

/// AppBar adaptif untuk halaman sub-halaman/form/pengaturan/detail VELORA:
/// - **Desktop (`>= 1024 px`)**: Header putih bersih full-width (`height: 68 px`,
///   border bawah `1 px #E2E8F0`) dengan tombol kembali ringkas, judul `20 sp w700`,
///   subjudul kontekstual, dan tombol aksi langsung di sebelah kanan.
/// - **Mobile / Tablet (`< 1024 px`)**: AppBar Navy institusional standar (`#0B1F4B`).
class VeloraAdaptivePageHeader extends StatelessWidget
    implements PreferredSizeWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onBack;
  final bool showBackButton;
  final bool backEnabled;
  final List<Widget> desktopActions;
  final List<Widget> mobileActions;

  const VeloraAdaptivePageHeader({
    super.key,
    required this.title,
    this.subtitle = 'SMA Negeri 2 Tondano',
    this.onBack,
    this.showBackButton = true,
    this.backEnabled = true,
    this.desktopActions = const <Widget>[],
    this.mobileActions = const <Widget>[],
  });

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final bool isMobile = ResponsiveLayout.isMobile(context);
    final VoidCallback? effectiveBack = !showBackButton || !backEnabled
        ? null
        : (onBack ?? () => Navigator.of(context).maybePop());

    if (isMobile) {
      return AppBar(
        backgroundColor: const Color(0xFF0B1F4B),
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        systemOverlayStyle: AppTypography.navyStatusBarOverlay,
        leading: showBackButton
            ? IconButton(
                tooltip: 'Kembali',
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: backEnabled
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.45),
                ),
                onPressed: effectiveBack,
              )
            : null,
        title: AppTypography.buildAppBarTitle(
          title: title,
          subtitle: subtitle,
        ),
        actions: mobileActions,
      );
    }

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    return Material(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 64,
          padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
            ),
          ),
          child: Row(
            children: <Widget>[
              if (showBackButton) ...<Widget>[
                MouseRegion(
                  cursor: backEnabled
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  child: OutlinedButton.icon(
                    onPressed: effectiveBack,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0B1F4B),
                      disabledForegroundColor:
                          const Color(0xFF0B1F4B).withValues(alpha: 0.4),
                      backgroundColor: const Color(0xFFF8FAFC),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 17),
                    label: Text(
                      'Kembali',
                      style: AppTypography.subtitle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: backEnabled
                            ? const Color(0xFF0B1F4B)
                            : AppTypography.inkHint,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Container(
                  width: 1,
                  height: 26,
                  color: const Color(0xFFE2E8F0),
                ),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.pageTitle(
                        fontSize: isDesktop ? 19 : 17.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    if (subtitle.trim().isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: AppTypography.inkMuted,
                          height: 1.2,
                        ),
                      ),
                  ],
                ),
              ),
              if (desktopActions.isNotEmpty) ...<Widget>[
                const SizedBox(width: 16),
                ...desktopActions,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Baris 2-kolom adaptif untuk field formulir enterprise:
/// Pada lebar `>= 768 px` menampilkan 2 kolom sejajar, pada Mobile menumpuk vertikal rapi.
class VeloraFormFieldRow extends StatelessWidget {
  final Widget left;
  final Widget? right;
  final double gap;
  final double runGap;

  const VeloraFormFieldRow({
    super.key,
    required this.left,
    this.right,
    this.gap = 18,
    this.runGap = 14,
  });

  @override
  Widget build(BuildContext context) {
    if (right == null) return left;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth >= 620) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: left),
              SizedBox(width: gap),
              Expanded(child: right!),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            left,
            SizedBox(height: runGap),
            right!,
          ],
        );
      },
    );
  }
}

/// Footer aksi yang menempel langsung di bagian bawah kartu formulir Desktop
/// (menghilangkan ruang kosong jauh antara kartu form dan tombol simpan di dasar layar).
class VeloraFormActionFooter extends StatelessWidget {
  final VoidCallback? onCancel;
  final String cancelLabel;
  final Widget primaryAction;
  final String? helperNote;

  const VeloraFormActionFooter({
    super.key,
    this.onCancel,
    this.cancelLabel = 'Batal',
    required this.primaryAction,
    this.helperNote,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 22),
        const Divider(height: 1, color: Color(0xFFE2E8F0)),
        const SizedBox(height: 18),
        Row(
          children: <Widget>[
            if (helperNote != null && helperNote!.trim().isNotEmpty)
              Expanded(
                child: Text(
                  helperNote!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
              )
            else
              const Spacer(),
            if (onCancel != null) ...<Widget>[
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTypography.inkSecondary,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                child: Text(
                  cancelLabel,
                  style: AppTypography.subtitle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: AppTypography.inkSecondary,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 190),
              child: primaryAction,
            ),
          ],
        ),
      ],
    );
  }
}

/// Bilah aksi bawah standar untuk seluruh halaman Form, Pengaturan, dan Detail VELORA.
/// Menjamin `mainAxisSize: MainAxisSize.min` dan tinggi ringkas (~72 px) sehingga
/// tidak pernah meluas memenuhi layar (anti bug layar putih tombol Simpan mengambang).
///
/// - **Desktop (`>= 1024 px`)**: konten sejajar `maxWidth: 780 px` di dalam bar putih
///   tipis dengan border atas `1 px #E2E8F0`.
/// - **Mobile / APK (`< 640 px`)**: penuh selebar layar dengan padding ergonomis
///   `EdgeInsets.fromLTRB(16, 12, 16, 16)` + `SafeArea(top: false)`.
class VeloraFormBottomBar extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final bool alignRightOnDesktop;
  final double desktopActionMinWidth;

  const VeloraFormBottomBar({
    super.key,
    required this.child,
    this.maxWidth = ResponsiveLayout.formMaxWidth,
    this.alignRightOnDesktop = false,
    this.desktopActionMinWidth = 220,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final EdgeInsets padding = isDesktop
        ? const EdgeInsets.symmetric(horizontal: 20, vertical: 12)
        : const EdgeInsets.fromLTRB(16, 12, 16, 16);

    Widget content = child;
    if (isDesktop && alignRightOnDesktop) {
      content = Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: desktopActionMinWidth,
              maxWidth: 320,
            ),
            child: child,
          ),
        ],
      );
    }

    return Material(
      color: Colors.white,
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                heightFactor: 1.0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Padding(
                    padding: padding,
                    child: content,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu interaktif dengan kursor klik dan efek hover halus (`#E2E8F0` → `#CBD5E1` / `#EFF6FF`)
/// untuk ergonomi Desktop Chrome tanpa mengubah sentuhan native Android APK.
class VeloraHoverCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final Color backgroundColor;
  final Color hoverBackgroundColor;
  final Color borderColor;
  final Color hoverBorderColor;

  const VeloraHoverCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.backgroundColor = Colors.white,
    this.hoverBackgroundColor = const Color(0xFFF8FAFC),
    this.borderColor = const Color(0xFFE2E8F0),
    this.hoverBorderColor = const Color(0xFFCBD5E1),
  });

  @override
  State<VeloraHoverCard> createState() => _VeloraHoverCardState();
}

class _VeloraHoverCardState extends State<VeloraHoverCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool interactive = widget.onTap != null;
    final Color bg =
        (_hovered && interactive) ? widget.hoverBackgroundColor : widget.backgroundColor;
    final Color border =
        (_hovered && interactive) ? widget.hoverBorderColor : widget.borderColor;

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        if (interactive && !_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: widget.borderRadius,
          border: Border.all(color: border),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: widget.borderRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: widget.borderRadius,
            hoverColor: const Color(0x080B1F4B),
            splashColor: const Color(0x120B1F4B),
            child: Padding(
              padding: widget.padding,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Grid responsif multi-kolom berbasis `LayoutBuilder` (aman di dalam `SingleChildScrollView`
/// tanpa membutuhkan tinggi tetap seperti `GridView.count` yang rentan overflow).
class ResponsiveCardGrid extends StatelessWidget {
  final List<Widget> children;
  final int mobileColumns;
  final int tabletColumns;
  final int desktopColumns;
  final double spacing;
  final double runSpacing;

  const ResponsiveCardGrid({
    super.key,
    required this.children,
    this.mobileColumns = 1,
    this.tabletColumns = 2,
    this.desktopColumns = 2,
    this.spacing = 12,
    this.runSpacing = 12,
  });

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    final int cols = ResponsiveLayout.gridColumns(
      context,
      mobile: mobileColumns,
      tablet: tabletColumns,
      desktop: desktopColumns,
    ).clamp(1, 6);

    if (cols <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1) SizedBox(height: runSpacing),
          ],
        ],
      );
    }

    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < children.length; i += cols) {
      final List<Widget> rowChildren = <Widget>[];
      for (int c = 0; c < cols; c++) {
        final int idx = i + c;
        if (idx < children.length) {
          rowChildren.add(Expanded(child: children[idx]));
        } else {
          rowChildren.add(const Expanded(child: SizedBox.shrink()));
        }
        if (c < cols - 1) {
          rowChildren.add(SizedBox(width: spacing));
        }
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rowChildren,
          ),
        ),
      );
      if (i + cols < children.length) {
        rows.add(SizedBox(height: runSpacing));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}
