import 'dart:math' as math;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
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
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    label: Text(
                      'Kembali',
                      style: AppTypography.subtitle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: backEnabled
                            ? const Color(0xFF0B1F4B)
                            : AppTypography.inkHint,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Container(
                  width: 1,
                  height: 24,
                  color: const Color(0xFFE2E8F0),
                ),
                const SizedBox(width: 14),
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
                        fontSize: isDesktop ? 19.5 : 17.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    if (subtitle.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.supporting(
                          fontSize: 12.5,
                          color: AppTypography.inkMuted,
                          height: 1.25,
                        ),
                      ),
                    ],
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

/// Menentukan apakah modal tampil sebagai **Bottom Sheet** (khusus HP)
/// atau **Dialog terpusat di tengah layar** (Chrome, Laptop, PC, dan Tablet).
///
/// - **Laptop / PC / Chrome Desktop (`windows`, `macOS`, `linux`)**: SELALU
///   tampil sebagai `Dialog` di tengah layar pada lebar jendela berapa pun
///   (termasuk saat Chrome dibuka setengah layar / split-screen `< 640 px`).
/// - **Tablet / Layar Lebar (`>= 640 px`)**: SELALU `Dialog` di tengah layar.
/// - **HP (`android` / `iOS` dengan lebar `< 640 px`)**: `showModalBottomSheet`
///   ergonomis di tepi bawah.
bool veloraUsesBottomSheetModal(BuildContext context) {
  final bool isHandheldPlatform =
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (!isHandheldPlatform) {
    return false;
  }
  return ResponsiveLayout.isMobile(context);
}

/// Menampilkan modal secara adaptif mengikuti standar UX profesional lintas platform:
/// - **HP (`android`/`iOS` dengan `< 640 px`)**: membuka `showModalBottomSheet` ergonomis
///   yang mudah dijangkau ibu jari (sudut atas melengkung `20 px`, mendukung swipe-to-dismiss).
/// - **Chrome / Laptop / PC / Tablet**: SELALU membuka `showDialog` terpusat
///   di tengah layar (`Dialog` berbingkai `1 px #E2E8F0`, radius `16 px`, elevasi halus,
///   tanpa drag handle mobile dan tidak pernah menempel di tepi bawah layar).
Future<T?> showVeloraAdaptiveModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 520,
  double maxHeightFactor = 0.86,
  bool isDismissible = true,
  bool enableDrag = true,
  Color backgroundColor = Colors.white,
  bool useRootNavigator = false,
}) {
  if (veloraUsesBottomSheetModal(context)) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: useRootNavigator,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: backgroundColor,
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints(
        maxWidth: maxWidth,
        maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: builder,
    );
  }

  return showDialog<T>(
    context: context,
    barrierDismissible: isDismissible,
    useRootNavigator: useRootNavigator,
    barrierColor: const Color(0x730F172A),
    builder: (BuildContext dialogContext) {
      final Size viewport = MediaQuery.sizeOf(dialogContext);
      final double horizontalInset = viewport.width < 520 ? 16 : 24;
      final double availableWidth =
          math.max(260.0, viewport.width - (horizontalInset * 2));
      final double resolvedMaxWidth = math.min(maxWidth, availableWidth);
      final double maxHeight = viewport.height * maxHeightFactor;
      return Dialog(
        alignment: Alignment.center,
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 14,
        shadowColor: const Color(0x280F172A),
        insetPadding: EdgeInsets.symmetric(
          horizontal: horizontalInset,
          vertical: 24,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: resolvedMaxWidth,
            maxHeight: maxHeight,
          ),
          child: SizedBox(
            width: double.infinity,
            child: builder(dialogContext),
          ),
        ),
      );
    },
  );
}

/// Indikator tarik (*drag handle*) khusus tampilan **Bottom Sheet HP** (`android`/`iOS` `< 640 px`).
/// Pada Chrome / Laptop / PC / Tablet modal tampil sebagai `Dialog` terpusat sehingga
/// drag handle disembunyikan otomatis dan diganti spasi atas yang simetris.
class VeloraModalDragHandle extends StatelessWidget {
  final EdgeInsetsGeometry mobileMargin;
  final double desktopTopSpacing;

  const VeloraModalDragHandle({
    super.key,
    this.mobileMargin = const EdgeInsets.only(top: 10, bottom: 8),
    this.desktopTopSpacing = 12,
  });

  @override
  Widget build(BuildContext context) {
    if (!veloraUsesBottomSheetModal(context)) {
      return SizedBox(height: desktopTopSpacing);
    }
    return Center(
      child: Container(
        key: const ValueKey<String>('velora_modal_drag_handle'),
        margin: mobileMargin,
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: const Color(0xFFCBD5E1),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
