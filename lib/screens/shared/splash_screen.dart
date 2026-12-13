import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';

/// Layar pembuka minimalis **Horizontal Brand Lockup Reveal** untuk VELORA
/// (`SMA Negeri 2 Tondano`) di atas kanvas putih bersih `#FFFFFF`.
///
/// Menjalankan animasi bukaan horizontal (`~750 ms`) secara paralel dengan
/// resolusi sesi autentikasi awal melalui [resolveNextScreen] dengan durasi
/// tampil minimum `1100 ms`, lalu berpindah tenang menggunakan `PageRouteBuilder`
/// + `FadeTransition` (`220 ms`, `Curves.easeOut`).
class VeloraSplashScreen extends StatefulWidget {
  final Future<Widget> Function()? resolveNextScreen;
  final Duration minimumDisplayDuration;

  const VeloraSplashScreen({
    super.key,
    this.resolveNextScreen,
    this.minimumDisplayDuration = const Duration(milliseconds: 1100),
  });

  @override
  State<VeloraSplashScreen> createState() => _VeloraSplashScreenState();
}

class _VeloraSplashScreenState extends State<VeloraSplashScreen>
    with SingleTickerProviderStateMixin {
  static const Color _canvasWhite = Color(0xFFFFFFFF);
  static const Color _navyWordmark = Color(0xFF0B1F4B);
  static const Color _slateMuted = Color(0xFF64748B);
  static const Color _slateSubtle = Color(0xFF94A3B8);
  static const Color _verticalDividerColor = Color(0xFFE2E8F0);
  static const Color _footerHairlineColor = Color(0xFFEEF2F6);

  late final AnimationController _controller;
  late final Animation<double> _lockupReveal;
  late final Animation<double> _lockupOpacity;
  late final Animation<double> _footerOpacity;

  Timer? _slowAuthTimer;
  bool _showSlowAuthSpinner = false;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    // Total durasi koreografi 750 ms:
    // - 180 ms .. 680 ms: Horizontal Brand Lockup Reveal (Curves.easeOutExpo) + Fade
    // - 350 ms .. 750 ms: Editorial Split Footer Fade
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );

    _lockupReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(180 / 750, 680 / 750, curve: Curves.easeOutExpo),
    );
    _lockupOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(180 / 750, 680 / 750, curve: Curves.easeOutCubic),
    );
    _footerOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(350 / 750, 1.0, curve: Curves.easeOut),
    );

    // Tampilkan indikator progres tipis HANYA bila resolusi sesi melebihi 1500 ms
    if (widget.resolveNextScreen != null) {
      _slowAuthTimer = Timer(const Duration(milliseconds: 1500), () {
        if (!mounted || _hasNavigated) return;
        setState(() => _showSlowAuthSpinner = true);
      });
    }

    _controller.forward();
    _runParallelStartupAndNavigate();
  }

  Future<void> _runParallelStartupAndNavigate() async {
    final Future<Widget> Function()? resolver = widget.resolveNextScreen;
    if (resolver == null) return;

    final List<dynamic> results = await Future.wait<dynamic>(<Future<dynamic>>[
      Future<void>.delayed(widget.minimumDisplayDuration),
      resolver(),
    ]);

    _slowAuthTimer?.cancel();
    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;

    final Widget destination = results[1] as Widget;
    Navigator.of(context).pushReplacement<void, void>(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, __, ___) => destination,
        transitionsBuilder: (_, Animation<double> animation, __, Widget child) {
          final Animation<double> curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
          );
          return FadeTransition(opacity: curved, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _slowAuthTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildBrandLogo() {
    return Image.asset(
      'assets/app_logo.png',
      width: 56,
      height: 56,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => SizedBox(
        width: 56,
        height: 56,
        child: Center(
          child: Text(
            'V',
            style: AppTypography.pageTitle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: _navyWordmark,
              letterSpacing: -0.6,
              height: 1.0,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: _canvasWhite,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: _canvasWhite,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
              // Optical Center: sedikit di atas titik tengah (flex 5 vs flex 6)
              const Spacer(flex: 5),

              // Bagian Tengah: Horizontal Brand Lockup Reveal
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _buildBrandLogo(),
                        SizeTransition(
                          sizeFactor: _lockupReveal,
                          axis: Axis.horizontal,
                          alignment: Alignment.centerLeft,
                          child: FadeTransition(
                            opacity: _lockupOpacity,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const SizedBox(width: 14),
                                Container(
                                  width: 1.2,
                                  height: 36,
                                  color: _verticalDividerColor,
                                ),
                                const SizedBox(width: 14),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'VELORA',
                                      maxLines: 1,
                                      style: AppTypography.pageTitle(
                                        fontSize: 25,
                                        fontWeight: FontWeight.w700,
                                        color: _navyWordmark,
                                        letterSpacing: 0.0,
                                        height: 1.05,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Presensi Sekolah',
                                      maxLines: 1,
                                      style: AppTypography.subtitle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                        color: _slateMuted,
                                        letterSpacing: 0.05,
                                        height: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const Spacer(flex: 6),

              // Bagian Bawah: Editorial Split Footer (t = 350 ms - 750 ms)
              FadeTransition(
                opacity: _footerOpacity,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 1,
                        color: _footerHairlineColor,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              'SMA Negeri 2 Tondano',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.subtitle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: _slateMuted,
                                height: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (_showSlowAuthSpinner)
                            const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.6,
                                color: _slateSubtle,
                              ),
                            )
                          else
                            Text(
                              AcademicYearHelper.getCurrentAcademicYear(),
                              maxLines: 1,
                              style: AppTypography.supporting(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w400,
                                color: _slateSubtle,
                                letterSpacing: 0.0,
                                height: 1.2,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 0),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
