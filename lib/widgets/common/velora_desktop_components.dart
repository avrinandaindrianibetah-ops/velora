import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import 'velora_3d_icon.dart';
import 'velora_motion.dart';

/// Kartu KPI Desktop anti-kaku VELORA:
/// Latar putih bersih `#FFFFFF`, border halus `1 px #E2E8F0`, radius `12`,
/// rata kiri (label `13 sp w500` di atas, angka bold `26 sp w700` beranimasi di bawah,
/// lencana ikon 3D taktil `Velora3DIconBadge` `38×38 px` di kanan).
class DesktopKpiCard extends StatefulWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? iconColor;
  final Velora3DIconTone? iconTone;
  final Color? valueColor;
  final String? subtitle;
  final bool isActive;
  final VoidCallback? onTap;

  const DesktopKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.iconColor,
    this.iconTone,
    this.valueColor,
    this.subtitle,
    this.isActive = false,
    this.onTap,
  });

  @override
  State<DesktopKpiCard> createState() => _DesktopKpiCardState();
}

class _DesktopKpiCardState extends State<DesktopKpiCard> {
  static const Color _borderDefault = AppColors.border;

  bool _hovered = false;

  Color _resolveIconAccent() {
    if (widget.iconColor != null) return widget.iconColor!;
    switch (widget.iconTone ?? Velora3DIconTone.primary) {
      case Velora3DIconTone.primary:
        return AppColors.cobalt;
      case Velora3DIconTone.info:
        return AppColors.skyAccent;
      case Velora3DIconTone.success:
        return const Color(0xFF047857);
      case Velora3DIconTone.warning:
        return const Color(0xFFB45309);
      case Velora3DIconTone.danger:
        return const Color(0xFFB91C1C);
      case Velora3DIconTone.neutral:
        return const Color(0xFF334155);
    }
  }

  Widget _buildAnimatedMetric(TextStyle style) {
    final String raw = widget.value.trim();
    final RegExpMatch? match = RegExp(r'^(-?\d+)(%?)$').firstMatch(raw);
    if (match != null) {
      final int? parsed = int.tryParse(match.group(1) ?? '');
      final String suffix = match.group(2) ?? '';
      if (parsed != null) {
        return VeloraAnimatedCounter(
          value: parsed,
          suffix: suffix,
          style: style,
        );
      }
    }
    return Text(
      widget.value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool interactive = widget.onTap != null;
    final bool activeHover = interactive && _hovered;
    final Color accent = _resolveIconAccent();
    final Color effectiveValueColor =
        widget.valueColor ?? AppTypography.inkHeading;
    final TextStyle valueStyle = AppTypography.heroMetric(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      color: effectiveValueColor,
      height: 1.12,
      letterSpacing: -0.55,
    );

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              widget.isActive
                  ? accent.withValues(alpha: 0.11)
                  : (activeHover
                      ? accent.withValues(alpha: 0.08)
                      : accent.withValues(alpha: 0.04)),
              Colors.white,
            ],
            stops: const <double>[0.0, 0.58],
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.isActive
                ? accent
                : (activeHover
                    ? accent.withValues(alpha: 0.45)
                    : _borderDefault),
            width: widget.isActive ? 1.5 : 1,
          ),
          boxShadow: activeHover
              ? <BoxShadow>[
                  BoxShadow(
                    color: accent.withValues(alpha: 0.12),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x080B1F4B),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            hoverColor: Colors.transparent,
            splashColor: accent.withValues(alpha: 0.08),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  height: 3.5,
                  color: accent,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(17, 13, 17, 15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.subtitle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppTypography.inkSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.24),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              widget.icon,
                              size: 17,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildAnimatedMetric(valueStyle),
                      if (widget.subtitle != null &&
                          widget.subtitle!.trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          widget.subtitle!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption(
                            fontSize: 11.5,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ],
                    ],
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

class DesktopFilterOption {
  final String value;
  final String label;
  final int? count;

  const DesktopFilterOption({
    required this.value,
    required this.label,
    this.count,
  });
}

/// Toolbar filter satu baris untuk halaman data Desktop:
/// - Kiri: tab filter ringkas beserta hitungan angka (`Semua 18 | Terikat 3 | Belum Terikat 15`).
/// - Kanan: search bar proporsional (`width: 300–360 px`) + aksi kontekstual opsional.
class DesktopFilterToolbar extends StatelessWidget {
  final List<DesktopFilterOption> options;
  final String selectedValue;
  final ValueChanged<String> onSelected;
  final TextEditingController? searchController;
  final FocusNode? searchFocusNode;
  final String searchHint;
  final ValueChanged<String>? onSearchChanged;
  final VoidCallback? onClearSearch;
  final double searchWidth;
  final Widget? leadingExtra;
  final Widget? trailingAction;

  const DesktopFilterToolbar({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
    this.searchController,
    this.searchFocusNode,
    this.searchHint = 'Cari data...',
    this.onSearchChanged,
    this.onClearSearch,
    this.searchWidth = 330,
    this.leadingExtra,
    this.trailingAction,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasSearchText =
        searchController != null && searchController!.text.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x070B1F4B),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leadingExtra != null) ...[
                    leadingExtra!,
                    const SizedBox(width: 10),
                  ],
                  ...options.map((DesktopFilterOption opt) {
                    final bool selected = opt.value == selectedValue;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _DesktopFilterTabButton(
                        option: opt,
                        selected: selected,
                        onTap: () => onSelected(opt.value),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          if (searchController != null || onSearchChanged != null) ...[
            const SizedBox(width: 12),
            SizedBox(
              width: searchWidth.clamp(240, 380).toDouble(),
              height: 38,
              child: TextField(
                controller: searchController,
                focusNode: searchFocusNode,
                textInputAction: TextInputAction.search,
                onChanged: onSearchChanged,
                onSubmitted: (_) => searchFocusNode?.unfocus(),
                style: AppTypography.body(
                  fontSize: 13,
                  color: AppTypography.inkHeading,
                ),
                decoration: InputDecoration(
                  hintText: searchHint,
                  hintStyle: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkHint,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: AppColors.cobalt,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  suffixIcon: hasSearchText
                      ? IconButton(
                          tooltip: 'Hapus pencarian',
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: AppTypography.inkMuted,
                          ),
                          onPressed: onClearSearch ??
                              () {
                                searchController?.clear();
                                onSearchChanged?.call('');
                              },
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.surfaceSubtle,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(
                      color: AppColors.cobalt,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (trailingAction != null) ...[
            const SizedBox(width: 10),
            trailingAction!,
          ],
        ],
      ),
    );
  }
}

class _DesktopFilterTabButton extends StatefulWidget {
  final DesktopFilterOption option;
  final bool selected;
  final VoidCallback onTap;

  const _DesktopFilterTabButton({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_DesktopFilterTabButton> createState() =>
      _DesktopFilterTabButtonState();
}

class _DesktopFilterTabButtonState extends State<_DesktopFilterTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color labelColor = widget.selected
        ? Colors.white
        : (_hovered ? AppColors.cobalt : AppTypography.inkSecondary);
    final Color countColor = widget.selected
        ? Colors.white.withValues(alpha: 0.90)
        : AppColors.cobalt;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          gradient: widget.selected ? AppColors.brandHeroGradient : null,
          color: widget.selected
              ? null
              : (_hovered ? AppColors.skySoft : Colors.transparent),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.option.label,
                    style: AppTypography.subtitle(
                      fontSize: 12.5,
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w500,
                      color: labelColor,
                    ),
                  ),
                  if (widget.option.count != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: widget.selected
                            ? Colors.white.withValues(alpha: 0.22)
                            : AppColors.skySoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        '${widget.option.count}',
                        style: AppTypography.dataValue(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: countColor,
                        ),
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

/// Indikator status bersih berupa titik warna `7×7 px` + teks tanpa kapsul berat.
class DesktopStatusDot extends StatelessWidget {
  final String label;
  final Color color;
  final Color? textColor;

  const DesktopStatusDot({
    super.key,
    required this.label,
    required this.color,
    this.textColor,
  });

  factory DesktopStatusDot.active({String label = 'Aktif'}) => DesktopStatusDot(
        label: label,
        color: const Color(0xFF10B981),
        textColor: const Color(0xFF065F46),
      );

  factory DesktopStatusDot.inactive({String label = 'Tidak Aktif'}) =>
      DesktopStatusDot(
        label: label,
        color: const Color(0xFF64748B),
        textColor: const Color(0xFF334155),
      );

  factory DesktopStatusDot.attendance(String status) {
    final String s = status.trim().toLowerCase();
    if (s == 'hadir' || s == 'tepat waktu') {
      return DesktopStatusDot(
        label: status,
        color: const Color(0xFF10B981),
        textColor: const Color(0xFF065F46),
      );
    }
    if (s.contains('terlambat')) {
      return DesktopStatusDot(
        label: status,
        color: const Color(0xFFF59E0B),
        textColor: const Color(0xFF92400E),
      );
    }
    if (s.contains('dinas luar') || s == 'dinas_luar') {
      return DesktopStatusDot(
        label: status,
        color: const Color(0xFF0284C7),
        textColor: const Color(0xFF075985),
      );
    }
    if (s == 'izin' ||
        s == 'sakit' ||
        s == 'izin/sakit' ||
        s.contains('izin') ||
        s.contains('sakit')) {
      return DesktopStatusDot(
        label: status,
        color: const Color(0xFF2563EB),
        textColor: const Color(0xFF1E40AF),
      );
    }
    if (s == 'alpa' || s == 'alpha' || s == 'ditolak') {
      return DesktopStatusDot(
        label: status,
        color: const Color(0xFFEF4444),
        textColor: const Color(0xFF991B1B),
      );
    }
    return DesktopStatusDot(
      label: status,
      color: const Color(0xFFD97706),
      textColor: const Color(0xFF92400E),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.subtitle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor ?? AppTypography.inkBody,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DesktopTableColumn {
  final String label;
  final int flex;
  final double? fixedWidth;
  final AlignmentGeometry alignment;

  const DesktopTableColumn({
    required this.label,
    this.flex = 1,
    this.fixedWidth,
    this.alignment = Alignment.centerLeft,
  });
}

class DesktopTableRowData {
  final List<Widget> cells;
  final VoidCallback? onTap;

  const DesktopTableRowData({
    required this.cells,
    this.onTap,
  });
}

/// Kontainer tabel Desktop standar VELORA:
/// Latar `#FFFFFF`, border `1 px #E2E8F0`, radius `12`, header `#F8FAFC` (`11.5 sp w600`),
/// tinggi baris seragam, hover baris `#F8FAFC`.
class DesktopDataTableCard extends StatelessWidget {
  final List<DesktopTableColumn> columns;
  final List<DesktopTableRowData> rows;
  final String emptyTitle;
  final String? emptySubtitle;
  final IconData emptyIcon;
  final Widget? emptyAction;
  final EdgeInsetsGeometry rowPadding;

  const DesktopDataTableCard({
    super.key,
    required this.columns,
    required this.rows,
    this.emptyTitle = 'Belum ada data untuk ditampilkan',
    this.emptySubtitle,
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyAction,
    this.rowPadding = const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
  });

  Widget _wrapCell(DesktopTableColumn col, Widget child) {
    final Widget aligned = Align(alignment: col.alignment, child: child);
    if (col.fixedWidth != null) {
      return SizedBox(width: col.fixedWidth, child: aligned);
    }
    return Expanded(flex: col.flex, child: aligned);
  }

  @override
  Widget build(BuildContext context) {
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Tabel Ice-Blue Khas VELORA
          Container(
            color: AppColors.surfaceSubtle,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(
              children: [
                for (int c = 0; c < columns.length; c++) ...[
                  _wrapCell(
                    columns[c],
                    Text(
                      columns[c].label.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.groupLabel(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF334E73),
                        letterSpacing: 0.75,
                      ),
                    ),
                  ),
                  if (c < columns.length - 1) const SizedBox(width: 12),
                ],
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: AppColors.border),

          // Isi Baris atau Empty State
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      emptyIcon,
                      size: 24,
                      color: AppTypography.inkHint,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    emptyTitle,
                    textAlign: TextAlign.center,
                    style: AppTypography.cardTitle(
                      fontSize: 14.5,
                      color: AppTypography.inkHeading,
                    ),
                  ),
                  if (emptySubtitle != null &&
                      emptySubtitle!.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Text(
                        emptySubtitle!.trim(),
                        textAlign: TextAlign.center,
                        style: AppTypography.supporting(
                          fontSize: 12.5,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    ),
                  ],
                  if (emptyAction != null) ...[
                    const SizedBox(height: 14),
                    emptyAction!,
                  ],
                ],
              ),
            )
          else
            for (int r = 0; r < rows.length; r++) ...[
              if (r > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFF1F5F9),
                ),
              _DesktopTableRowWidget(
                columns: columns,
                row: rows[r],
                padding: rowPadding,
                wrapCell: _wrapCell,
              ),
            ],
        ],
      ),
    );
  }
}

class _DesktopTableRowWidget extends StatelessWidget {
  final List<DesktopTableColumn> columns;
  final DesktopTableRowData row;
  final EdgeInsetsGeometry padding;
  final Widget Function(DesktopTableColumn, Widget) wrapCell;

  const _DesktopTableRowWidget({
    required this.columns,
    required this.row,
    required this.padding,
    required this.wrapCell,
  });

  @override
  Widget build(BuildContext context) {
    final Widget content = Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (int c = 0; c < columns.length; c++) ...[
            wrapCell(
              columns[c],
              c < row.cells.length ? row.cells[c] : const SizedBox.shrink(),
            ),
            if (c < columns.length - 1) const SizedBox(width: 12),
          ],
        ],
      ),
    );

    if (row.onTap == null) {
      return content;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: row.onTap,
          hoverColor: const Color(0xFFF3F8FF),
          splashColor: const Color(0x0E1554B5),
          child: content,
        ),
      ),
    );
  }
}

/// Tombol aksi teks/ghost ringan di dalam baris tabel tanpa kotak garis tebal berulang.
class DesktopGhostAction extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback? onPressed;

  const DesktopGhostAction({
    super.key,
    required this.label,
    this.icon,
    this.color = const Color(0xFF1E5AA8),
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.subtitle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
