import 'package:flutter/material.dart';

/// Breakpoint responsif tunggal proyek VELORA (`SMA Negeri 2 Tondano`):
/// - Mobile (Android APK & Browser HP): `width < 640`
/// - Tablet / Chrome jendela sedang: `640 <= width < 1024`
/// - Desktop / Chrome Laptop & PC: `width >= 1024`
class ResponsiveLayout {
  ResponsiveLayout._();

  static const double mobileBreakpoint = 640.0;
  static const double desktopBreakpoint = 1024.0;

  static const double wideMaxWidth = 1680.0;
  static const double formMaxWidth = 1440.0;
  static const double studentTabletMaxWidth = 1080.0;

  static double screenWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width;

  static bool isMobile(BuildContext context) =>
      screenWidth(context) < mobileBreakpoint;

  static bool isTablet(BuildContext context) {
    final double w = screenWidth(context);
    return w >= mobileBreakpoint && w < desktopBreakpoint;
  }

  static bool isDesktop(BuildContext context) =>
      screenWidth(context) >= desktopBreakpoint;

  static double horizontalPadding(BuildContext context) {
    final double w = screenWidth(context);
    if (w >= desktopBreakpoint) return 32.0;
    if (w >= mobileBreakpoint) return 24.0;
    return 16.0;
  }

  static EdgeInsets pagePadding(
    BuildContext context, {
    double verticalMobile = 16.0,
    double verticalDesktop = 24.0,
  }) {
    final double h = horizontalPadding(context);
    final double v = isDesktop(context) ? verticalDesktop : verticalMobile;
    return EdgeInsets.symmetric(horizontal: h, vertical: v);
  }

  static int gridColumns(
    BuildContext context, {
    int mobile = 1,
    int tablet = 2,
    int desktop = 2,
  }) {
    final double w = screenWidth(context);
    if (w >= desktopBreakpoint) return desktop;
    if (w >= mobileBreakpoint) return tablet;
    return mobile;
  }
}
