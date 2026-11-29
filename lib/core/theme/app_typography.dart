import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Sistem tipografi institusional modern untuk VELORA (SMA Negeri 2 Tondano).
///
/// Pairing font lintas seluruh role (Admin, Guru, Siswa, Shared) serta Android & Web:
/// - **Display, Headline, Title & Button:** `Plus Jakarta Sans` (`w600`–`w700`,
///   letter-spacing negatif halus `-0.4` s/d `-0.2`, tinta utama `#0B1F4B`).
/// - **Body & Label:** `IBM Plex Sans` (line-height lega `1.35`–`1.5`, tinta `#0F172A`
///   dan slate `#475569` / `#64748B`, tanpa `#000000` mentah).
/// - **Angka Presisi:** `FontFeature.tabularFigures()` via [tabularNumStyle] /
///   [tabularFeatures] untuk jam pelajaran (`WITA`), persentase EWS, countdown,
///   dan jarak/akurasi GPS (meter).
class AppTypography {
  AppTypography._();

  static const Color inkPrimary = Color(0xFF0B1F4B);
  static const Color inkBody = Color(0xFF0F172A);
  static const Color inkSecondary = Color(0xFF475569);
  static const Color inkMuted = Color(0xFF64748B);
  static const Color inkHint = Color(0xFF94A3B8);

  static const List<FontFeature> tabularFeatures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Helper angka presisi dengan lebar digit seragam (`tabular-nums`) agar
  /// persentase EWS, jam WITA, countdown, dan jarak GPS tidak bergeser saat berubah.
  static TextStyle tabularNumStyle({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkPrimary,
    double? height,
    double? letterSpacing,
    bool useDisplayFont = false,
  }) {
    final TextStyle base = useDisplayFont
        ? GoogleFonts.plusJakartaSans(
            fontSize: fontSize,
            fontWeight: fontWeight,
            color: color,
            height: height,
            letterSpacing: letterSpacing,
          )
        : GoogleFonts.ibmPlexSans(
            fontSize: fontSize,
            fontWeight: fontWeight,
            color: color,
            height: height,
            letterSpacing: letterSpacing,
          );
    return base.copyWith(fontFeatures: tabularFeatures);
  }

  /// Helper judul / subjudul menggunakan `Plus Jakarta Sans` dengan bobot terkontrol.
  static TextStyle headingStyle({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkPrimary,
    double? height,
    double letterSpacing = -0.2,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Helper teks isi menggunakan `IBM Plex Sans` yang tajam pada 12–15sp.
  static TextStyle bodyStyle({
    double fontSize = 13.5,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkBody,
    double height = 1.45,
    double? letterSpacing,
  }) {
    return GoogleFonts.ibmPlexSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Membangun [TextTheme] lengkap Material 3 berbasis pairing
  /// `Plus Jakarta Sans` (Display/Headline/Title/Button) + `IBM Plex Sans` (Body/Label).
  static TextTheme buildTextTheme([TextTheme? base]) {
    final TextTheme ibmBase = GoogleFonts.ibmPlexSansTextTheme(base);
    return ibmBase.copyWith(
      displayLarge: GoogleFonts.plusJakartaSans(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.2,
        color: inkPrimary,
      ),
      displayMedium: GoogleFonts.plusJakartaSans(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.22,
        color: inkPrimary,
      ),
      displaySmall: GoogleFonts.plusJakartaSans(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.25,
        color: inkPrimary,
      ),
      headlineLarge: GoogleFonts.plusJakartaSans(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.26,
        color: inkPrimary,
      ),
      headlineMedium: GoogleFonts.plusJakartaSans(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
        height: 1.28,
        color: inkPrimary,
      ),
      headlineSmall: GoogleFonts.plusJakartaSans(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
        height: 1.3,
        color: inkPrimary,
      ),
      titleLarge: GoogleFonts.plusJakartaSans(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        height: 1.3,
        color: inkPrimary,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.35,
        color: inkPrimary,
      ),
      titleSmall: GoogleFonts.plusJakartaSans(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        height: 1.35,
        color: inkPrimary,
      ),
      bodyLarge: GoogleFonts.ibmPlexSans(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: inkBody,
      ),
      bodyMedium: GoogleFonts.ibmPlexSans(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: inkBody,
      ),
      bodySmall: GoogleFonts.ibmPlexSans(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: inkSecondary,
      ),
      labelLarge: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        height: 1.35,
        color: inkPrimary,
      ),
      labelMedium: GoogleFonts.ibmPlexSans(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: inkSecondary,
      ),
      labelSmall: GoogleFonts.ibmPlexSans(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: inkMuted,
      ),
    );
  }

  /// Membangun [ThemeData] global VELORA (Android Mobile & Web) dengan
  /// penyelarasan tipografi menyeluruh pada seluruh komponen Material 3.
  static ThemeData buildTheme() {
    final TextTheme textTheme = buildTextTheme();
    final String? defaultFontFamily = GoogleFonts.ibmPlexSans().fontFamily;

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.secondary,
        surface: Colors.white,
      ),
      fontFamily: defaultFontFamily,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: Colors.white,
        ),
        toolbarTextStyle: GoogleFonts.ibmPlexSans(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, AppColors.buttonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppColors.borderRadius),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.secondary,
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        labelStyle: GoogleFonts.ibmPlexSans(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: inkSecondary,
          height: 1.35,
        ),
        floatingLabelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
          color: inkPrimary,
        ),
        hintStyle: GoogleFonts.ibmPlexSans(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: inkHint,
          height: 1.4,
        ),
        helperStyle: GoogleFonts.ibmPlexSans(
          fontSize: 11.5,
          fontWeight: FontWeight.w400,
          color: inkMuted,
          height: 1.35,
        ),
        errorStyle: GoogleFonts.ibmPlexSans(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: AppColors.danger,
          height: 1.35,
        ),
      ),
      chipTheme: ChipThemeData(
        labelStyle: GoogleFonts.ibmPlexSans(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: inkPrimary,
          height: 1.3,
        ),
        secondaryLabelStyle: GoogleFonts.ibmPlexSans(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          height: 1.3,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: inkMuted,
        selectedLabelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
        ),
        unselectedLabelStyle: GoogleFonts.ibmPlexSans(
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: AppColors.primary,
              );
            }
            return GoogleFonts.ibmPlexSans(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: inkMuted,
            );
          },
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentTextStyle: GoogleFonts.ibmPlexSans(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: Colors.white,
          height: 1.4,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        titleTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: inkPrimary,
        ),
        contentTextStyle: GoogleFonts.ibmPlexSans(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: inkSecondary,
          height: 1.45,
        ),
      ),
    );
  }
}
