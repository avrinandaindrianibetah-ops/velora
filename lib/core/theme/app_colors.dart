import 'package:flutter/material.dart';

class AppColors {
  static const Color primary = Color(0xFF0B1F4B); // Institutional VELORA Navy
  static const Color primaryHover = Color(0xFF132E6B); // Navy Hover
  static const Color cobalt = Color(0xFF1554B5); // VELORA Logo Cobalt Blue
  static const Color secondary = Color(0xFF1D4ED8); // Crisp Action Blue
  static const Color skyAccent = Color(0xFF0EA5E9); // VELORA Logo Orbital Sky Cyan
  static const Color skySoft = Color(0xFFEAF4FF); // VELORA Soft Sky Tint
  static const Color accent = Color(0xFF0F766E); // Institutional Teal
  static const Color background = Color(0xFFEEF4FB); // Cool VELORA Ice-Slate Canvas
  static const Color surface = Color(0xFFFFFFFF); // Pure Card Surface
  static const Color surfaceSubtle = Color(0xFFF3F7FD); // Soft VELORA Header/Table Tint
  static const Color border = Color(0xFFDCE6F2); // Cool Hairline Border
  static const Color borderStrong = Color(0xFFC5D4E6); // Input Cool Border

  static const Color success = Color(0xFF059669); // Emerald-600 Hadir
  static const Color warning = Color(0xFFD97706); // Amber-600 Izin / Perhatian
  static const Color danger = Color(0xFFDC2626); // Red-600 Alpa / Error

  /// Gradasi identitas resmi yang ditarik langsung dari logo VELORA
  /// (Deep Navy -> Cobalt Blue -> Orbital Sky Cyan).
  static const LinearGradient brandAccentGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: <Color>[primary, cobalt, skyAccent],
  );

  /// Gradasi permukaan hero khas VELORA untuk kartu utama dan avatar monogram.
  static const LinearGradient brandHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[primary, Color(0xFF12367A), cobalt],
  );

  static const double buttonHeight = 46.0;
  static const double borderRadius = 10.0;
}
