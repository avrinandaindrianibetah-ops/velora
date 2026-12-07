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

  /// Shortcut berbasis indeks urutan dengan jeda kelipatan `45 ms`.
  factory VeloraFadeSlideIn.stagger({
    Key? key,
    required int index,
    required Widget child,
    double offsetY = 10.0,
  }) {
    final int safeIndex = index < 0 ? 0 : (index > 10 ? 10 : index);
    return VeloraFadeSlideIn(
      key: key,
      delay: Duration(milliseconds: safeIndex * 45),
      offsetY: offsetY,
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
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 14,
    this.backgroundColor = Colors.white,
    this.borderColor = const Color(0xFFE2E8F0),
    this.hoverBorderColor = const Color(0xFFBFDBFE),
  }) : assert(builder != null || child != null);

  /// Varian cepat kartu menu dengan [Velora3DIconBadge] yang ikut terangkat
  /// dan chevron `>` yang bergeser `3 px` ke kanan saat di-hover.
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
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 13)
          : const EdgeInsets.all(16),
      builder: (BuildContext context, bool hovered) {
        return Row(
          children: <Widget>[
            Velora3DIconBadge(
              icon: icon,
              tone: tone,
              size: Velora3DIconSize.large,
              hovered: hovered,
            ),
            const SizedBox(width: 14),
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
                            fontSize: 14.5,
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
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.subtitle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppTypography.inkSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(hovered ? 3.0 : 0.0, 0, 0),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: hovered
                    ? const Color(0xFF1D4ED8)
                    : AppTypography.inkHint,
              ),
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
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, activeHover ? -2.0 : 0.0, 0),
        decoration: BoxDecoration(
          color: widget.backgroundColor,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(
            color: activeHover ? widget.hoverBorderColor : widget.borderColor,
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

/// Pil indikator waktu aktif (`Aktif • HH:mm WITA`) dengan titik hijau (`8 px`)
/// berdenyut tenang (`2400 ms`).
class VeloraLiveStatusPill extends StatefulWidget {
  final String label;
  final Color dotColor;

  const VeloraLiveStatusPill({
    super.key,
    required this.label,
    this.dotColor = const Color(0xFF10B981),
  });

  @override
  State<VeloraLiveStatusPill> createState() => _VeloraLiveStatusPillState();
}

class _VeloraLiveStatusPillState extends State<VeloraLiveStatusPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _pulse = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AnimatedBuilder(
            animation: _pulse,
            builder: (BuildContext context, Widget? _) {
              final double haloOpacity = 0.14 + (_pulse.value * 0.24);
              final double scale = 0.92 + (_pulse.value * 0.14);
              return SizedBox(
                width: 12,
                height: 12,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Transform.scale(
                      scale: 1.0 + (_pulse.value * 0.45),
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: widget.dotColor.withValues(alpha: haloOpacity),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: widget.dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 7),
          Text(
            widget.label,
            style: AppTypography.subtitle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppTypography.inkSecondary,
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
