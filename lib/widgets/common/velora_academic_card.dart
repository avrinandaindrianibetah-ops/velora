import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

/// Dipertahankan demi kompatibilitas pemanggilan lama tanpa menggambar banner pola warna-warni.
enum VeloraBannerPattern {
  circles,
  facets,
  tiles,
  waves,
}

/// Palet aksen arsitektural selaras warna logo VELORA untuk kartu layanan & mata pelajaran.
enum VeloraAcademicTone {
  navy,
  steel,
  teal,
  amber,
  indigo,
  emerald,
  rose,
  slate,
}

/// Lembar kerja putih terpusat khas VELORA di atas kanvas Ice-Slate sejuk (`#EEF4FB`).
class VeloraPortalSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const VeloraPortalSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0A0B1F4B),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Kartu modul / mata pelajaran arsitektural original khas VELORA:
/// - Strip aksen vertikal bergradasi `4.5 px` di sisi kiri (ciri khas presisi VELORA)
/// - Sapuan warna lembut di bagian atas kartu yang menyatu ke putih bersih (anti monoton)
/// - Lencana ikon `38×38` bergradasi warna harmonis + ikon putih tegas
/// - Tag kategori bertona senada + footer bersekat tipis dengan aksi `Buka →`
class VeloraAcademicCoverCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final String? footerText;
  final String? categoryLabel;
  final IconData icon;
  final VeloraAcademicTone tone;
  final VeloraBannerPattern pattern;
  final int badgeCount;
  final VoidCallback onTap;
  final double bannerHeight;

  const VeloraAcademicCoverCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.footerText,
    this.categoryLabel,
    this.tone = VeloraAcademicTone.navy,
    this.pattern = VeloraBannerPattern.circles,
    this.badgeCount = 0,
    this.bannerHeight = 88,
  });

  @override
  State<VeloraAcademicCoverCard> createState() =>
      _VeloraAcademicCoverCardState();
}

class _VeloraAcademicCoverCardState extends State<VeloraAcademicCoverCard> {
  bool _hovered = false;

  ({Color accent, Color accentBright, Color softBg, Color softBorder})
      get _palette {
    switch (widget.tone) {
      case VeloraAcademicTone.navy:
        return (
          accent: const Color(0xFF0B1F4B),
          accentBright: const Color(0xFF1554B5),
          softBg: const Color(0xFFEAF2FE),
          softBorder: const Color(0xFFC5D9F8),
        );
      case VeloraAcademicTone.steel:
        return (
          accent: const Color(0xFF1554B5),
          accentBright: const Color(0xFF0EA5E9),
          softBg: const Color(0xFFE8F4FE),
          softBorder: const Color(0xFFBAE0FD),
        );
      case VeloraAcademicTone.teal:
        return (
          accent: const Color(0xFF0F766E),
          accentBright: const Color(0xFF0D9488),
          softBg: const Color(0xFFE8FAF6),
          softBorder: const Color(0xFF99F6E4),
        );
      case VeloraAcademicTone.amber:
        return (
          accent: const Color(0xFFB45309),
          accentBright: const Color(0xFFD97706),
          softBg: const Color(0xFFFFF6E4),
          softBorder: const Color(0xFFFCD34D),
        );
      case VeloraAcademicTone.indigo:
        return (
          accent: const Color(0xFF3730A3),
          accentBright: const Color(0xFF4F46E5),
          softBg: const Color(0xFFEEF2FF),
          softBorder: const Color(0xFFC7D2FE),
        );
      case VeloraAcademicTone.emerald:
        return (
          accent: const Color(0xFF047857),
          accentBright: const Color(0xFF10B981),
          softBg: const Color(0xFFE9FBF3),
          softBorder: const Color(0xFFA7F3D0),
        );
      case VeloraAcademicTone.rose:
        return (
          accent: const Color(0xFFBE123C),
          accentBright: const Color(0xFFE11D48),
          softBg: const Color(0xFFFFEFF2),
          softBorder: const Color(0xFFFECDD3),
        );
      case VeloraAcademicTone.slate:
        return (
          accent: const Color(0xFF1E3A5F),
          accentBright: const Color(0xFF3B6998),
          softBg: const Color(0xFFEDF3FA),
          softBorder: const Color(0xFFCBD9EA),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _palette;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              p.softBg.withValues(alpha: _hovered ? 0.72 : 0.45),
              Colors.white,
              Colors.white,
            ],
            stops: const <double>[0.0, 0.48, 1.0],
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _hovered ? p.accent.withValues(alpha: 0.48) : p.softBorder,
            width: 1,
          ),
          boxShadow: _hovered
              ? <BoxShadow>[
                  BoxShadow(
                    color: p.accent.withValues(alpha: 0.14),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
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
            splashColor: p.accent.withValues(alpha: 0.08),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Strip Aksen Vertikal Bergradasi Khas VELORA
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: _hovered ? 5.5 : 4.5,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[p.accent, p.accentBright],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 15, 16, 13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              // Baris Atas: Lencana Ikon Bergradasi + Tag Kategori / Badge Hitungan
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: <Widget>[
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: <Color>[
                                          p.accent,
                                          p.accentBright,
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: <BoxShadow>[
                                        BoxShadow(
                                          color:
                                              p.accent.withValues(alpha: 0.24),
                                          blurRadius: 8,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      widget.icon,
                                      size: 19,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (widget.badgeCount > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF2F2),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: const Color(0xFFFCA5A5),
                                        ),
                                      ),
                                      child: Text(
                                        widget.badgeCount > 99
                                            ? '99+ perlu tinjauan'
                                            : '${widget.badgeCount} perlu tinjauan',
                                        style: AppTypography.caption(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFFB91C1C),
                                        ),
                                      ),
                                    )
                                  else if (widget.categoryLabel != null &&
                                      widget.categoryLabel!.trim().isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8.5,
                                        vertical: 3.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.softBg,
                                        borderRadius: BorderRadius.circular(7),
                                        border: Border.all(color: p.softBorder),
                                      ),
                                      child: Text(
                                        widget.categoryLabel!.trim(),
                                        style: AppTypography.caption(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: p.accent,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),

                              // Judul & Deskripsi
                              Text(
                                widget.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.cardTitle(
                                  fontSize: 14.5,
                                  color: _hovered
                                      ? p.accent
                                      : AppTypography.inkHeading,
                                  height: 1.28,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                widget.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.supporting(
                                  fontSize: 12.5,
                                  color: AppTypography.inkMuted,
                                  height: 1.42,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Strip Footer Metadata Bertona Lembut & Aksi Jelas
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: p.softBg.withValues(
                              alpha: _hovered ? 0.55 : 0.32,
                            ),
                            border: Border(
                              top: BorderSide(
                                color: p.softBorder.withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  widget.footerText ?? 'SMA Negeri 2 Tondano',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.caption(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppTypography.inkSecondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    'Buka',
                                    style: AppTypography.caption(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: p.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 13.5,
                                    color: p.accent,
                                  ),
                                ],
                              ),
                            ],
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
    );
  }
}
