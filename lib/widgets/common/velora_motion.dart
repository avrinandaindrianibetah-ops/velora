import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import 'velora_3d_icon.dart';

/// Animasi kemunculan halus satu kali (*staggered reveal*) untuk elemen halaman:
/// `opacity: 0 -> 1`, `offsetY: 10 px -> 0`, durasi `260 ms`, `Curves.easeOutCubic`.
class VeloraFadeSlideIn extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offsetY;

  const VeloraFadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 260),
    this.offsetY = 10.0,
  });

  /// Shortcut berbasis indeks urutan (transisi instan tanpa jeda bertingkat).
  factory VeloraFadeSlideIn.stagger({
    Key? key,
    required int index,
    required Widget child,
    double offsetY = 0.0,
  }) {
    return VeloraFadeSlideIn(
      key: key,
      delay: Duration.zero,
      duration: const Duration(milliseconds: 120),
      offsetY: 0.0,
      child: child,
    );
  }

  @override
  State<VeloraFadeSlideIn> createState() => _VeloraFadeSlideInState();
}

class _VeloraFadeSlideInState extends State<VeloraFadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _translateY;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    final CurvedAnimation curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _translateY = Tween<double>(begin: widget.offsetY, end: 0.0).animate(curved);

    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _delayTimer = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        return Opacity(
          opacity: _opacity.value,
          child: Transform.translate(
            offset: Offset(0, _translateY.value),
            child: child,
          ),
        );
      },
    );
  }
}

/// Kartu interaktif enterprise VELORA dengan mikro-interaksi hover presisi:
/// Latar `#FFFFFF`, border `1 px #E2E8F0`, `radius: 14`, kursor klik.
/// Saat di-hover (`160 ms`): naik `-2 px`, border `#BFDBFE`, bayangan lembut
/// `Color(0xFF0B1F4B).withValues(alpha: 0.07) blur 16 offset (0, 6)`.
class VeloraInteractiveCard extends StatefulWidget {
  final Widget Function(BuildContext context, bool isHovered)? builder;
  final Widget? child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color backgroundColor;
  final Color borderColor;
  final Color hoverBorderColor;

  const VeloraInteractiveCard({
    super.key,
    this.builder,
    this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = 10,
    this.backgroundColor = Colors.white,
    this.borderColor = const Color(0xFFE2E8F0),
    this.hoverBorderColor = const Color(0xFFCBD5E1),
  }) : assert(builder != null || child != null);

  /// Varian cepat kartu menu dengan wadah ikon datar bersih dan hover halus.
  factory VeloraInteractiveCard.menuTile({
    Key? key,
    required IconData icon,
    required Velora3DIconTone tone,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    int? badgeCount,
    bool compact = false,
  }) {
    return VeloraInteractiveCard(
      key: key,
      onTap: onTap,
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
          : const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      builder: (BuildContext context, bool hovered) {
        return Row(
          children: <Widget>[
            Velora3DIconBadge(
              icon: icon,
              tone: tone,
              size: Velora3DIconSize.medium,
              hovered: hovered,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.cardTitle(
                            fontSize: 13.5,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                      ),
                      if (badgeCount != null && badgeCount > 0) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDC2626),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            style: AppTypography.dataValue(
                              fontSize: 10.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.supporting(
                      fontSize: 12,
                      color: AppTypography.inkMuted,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: hovered
                  ? const Color(0xFF0B1F4B)
                  : AppTypography.inkHint,
            ),
          ],
        );
      },
    );
  }

  @override
  State<VeloraInteractiveCard> createState() => _VeloraInteractiveCardState();
}

class _VeloraInteractiveCardState extends State<VeloraInteractiveCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool interactive = widget.onTap != null;
    final bool activeHover = interactive && _hovered;

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        if (interactive && !_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: activeHover
              ? const Color(0xFFF8FAFC)
              : widget.backgroundColor,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(
            color: activeHover ? widget.hoverBorderColor : widget.borderColor,
            width: 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            hoverColor: Colors.transparent,
            splashColor: const Color(0x0D0B1F4B),
            highlightColor: const Color(0x070B1F4B),
            child: Padding(
              padding: widget.padding,
              child: widget.builder != null
                  ? widget.builder!(context, activeHover)
                  : widget.child!,
            ),
          ),
        ),
      ),
    );
  }
}

/// Penghitung angka KPI & persentase halus (`450 ms`, `Curves.easeOutCubic`).
class VeloraAnimatedCounter extends StatelessWidget {
  final num value;
  final TextStyle style;
  final String prefix;
  final String suffix;
  final int decimals;
  final Duration duration;

  const VeloraAnimatedCounter({
    super.key,
    required this.value,
    required this.style,
    this.prefix = '',
    this.suffix = '',
    this.decimals = 0,
    this.duration = const Duration(milliseconds: 450),
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double animatedVal, Widget? _) {
        final String formatted = decimals > 0
            ? animatedVal.toStringAsFixed(decimals)
            : animatedVal.round().toString();
        return Text(
          '$prefix$formatted$suffix',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }
}

/// Indikator tanggal/waktu WITA datar & tenang untuk Top Bar Desktop.
class VeloraLiveStatusPill extends StatelessWidget {
  final String label;
  final Color dotColor;

  const VeloraLiveStatusPill({
    super.key,
    required this.label,
    this.dotColor = const Color(0xFF10B981),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFCFE2FA)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: dotColor.withValues(alpha: 0.4),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: AppTypography.supporting(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0B1F4B),
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder shimmer abu lembut (`#EEF2F6` ↔ `#F8FAFC`) untuk status muat data.
class VeloraSkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final double borderRadius;

  const VeloraSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 10,
  });

  @override
  State<VeloraSkeletonBox> createState() => _VeloraSkeletonBoxState();
}

class _VeloraSkeletonBoxState extends State<VeloraSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? _) {
        final Color color = Color.lerp(
          const Color(0xFFEEF2F6),
          const Color(0xFFF8FAFC),
          Curves.easeInOut.transform(_controller.value),
        )!;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(widget.borderRadius),
          ),
        );
      },
    );
  }
}
