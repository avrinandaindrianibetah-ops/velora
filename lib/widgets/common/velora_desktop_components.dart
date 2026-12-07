import 'package:flutter/material.dart';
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
  static const Color _borderDefault = Color(0xFFE2E8F0);
  static const Color _borderHover = Color(0xFFBFDBFE);

  bool _hovered = false;

  Velora3DIconTone _resolveTone() {
    if (widget.iconTone != null) return widget.iconTone!;
    final Color? c = widget.iconColor;
    if (c == null) return Velora3DIconTone.primary;
    final int r = (c.r * 255).round();
    final int g = (c.g * 255).round();
    final int b = (c.b * 255).round();
    if (r >= 190 && g <= 100 && b <= 100) return Velora3DIconTone.danger;
    if (r >= 180 && g >= 110 && b <= 65) return Velora3DIconTone.warning;
    if (g >= 140 && g > r + 25 && g > b) return Velora3DIconTone.success;
    if (b >= 150 && r <= 70 && g >= 70) return Velora3DIconTone.info;
    if ((r - g).abs() <= 25 && (g - b).abs() <= 35 && r >= 80 && r <= 165) {
      return Velora3DIconTone.neutral;
    }
    return Velora3DIconTone.primary;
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
    final Color effectiveValueColor =
        widget.valueColor ?? AppTypography.inkHeading;
    final TextStyle valueStyle = AppTypography.heroMetric(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      color: effectiveValueColor,
      height: 1.12,
      letterSpacing: -0.45,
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
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, activeHover ? -2.0 : 0.0, 0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.isActive
                ? const Color(0xFF94A3B8)
                : (activeHover ? _borderHover : _borderDefault),
            width: 1,
          ),
          boxShadow: activeHover
              ? <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFF0B1F4B).withValues(alpha: 0.07),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            hoverColor: Colors.transparent,
            splashColor: const Color(0x0D0B1F4B),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.subtitle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTypography.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _buildAnimatedMetric(valueStyle),
                        if (widget.subtitle != null &&
                            widget.subtitle!.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            widget.subtitle!.trim(),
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
                  const SizedBox(width: 12),
                  Velora3DIconBadge(
                    icon: widget.icon,
                    tone: _resolveTone(),
                    size: Velora3DIconSize.medium,
                    hovered: _hovered,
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
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
                    color: AppTypography.inkMuted,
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
                  fillColor: const Color(0xFFF8FAFC),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(
                      color: Color(0xFF1E5AA8),
                      width: 1.3,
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
  static const Color _navy = Color(0xFF0B1F4B);
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color bg = widget.selected
        ? _navy
        : (_hovered ? const Color(0xFFF1F5F9) : Colors.transparent);
    final Color labelColor = widget.selected
        ? Colors.white
        : (_hovered ? AppTypography.inkHeading : AppTypography.inkSecondary);
    final Color countColor = widget.selected
        ? Colors.white.withValues(alpha: 0.78)
        : AppTypography.inkMuted;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: bg,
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
                  Text(
                    '${widget.option.count}',
                    style: AppTypography.dataValue(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: countColor,
                    ),
                  ),
                ],
              ],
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
    if (s == 'izin' || s == 'sakit' || s == 'izin/sakit') {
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.subtitle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: textColor ?? AppTypography.inkBody,
            ),
          ),
        ),
      ],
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
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Tabel (#F1F5F9 kontras tegas dengan baris putih)
          Container(
            color: const Color(0xFFF1F5F9),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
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
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppTypography.inkSecondary,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                  if (c < columns.length - 1) const SizedBox(width: 12),
                ],
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFCBD5E1)),

          // Isi Baris atau Empty State
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(emptyIcon, size: 36, color: AppTypography.inkHint),
                  const SizedBox(height: 10),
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
                    Text(
                      emptySubtitle!.trim(),
                      textAlign: TextAlign.center,
                      style: AppTypography.supporting(
                        fontSize: 12.5,
                        color: AppTypography.inkMuted,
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
          hoverColor: const Color(0xFFF8FAFC),
          splashColor: const Color(0x0A0B1F4B),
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
