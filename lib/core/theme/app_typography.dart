import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';

/// Ekstensi kompatibel agar pemanggilan `.tabularFigures()` yang tersisa
/// tetap mengembalikan [TextStyle] normal tanpa `fontFeatures`.
extension VeloraTypographyCompatExtension on TextStyle {
  TextStyle tabularFigures() => this;
}

/// Sistem tipografi institusional global VELORA (`SMA Negeri 2 Tondano`)
/// berbasis **Roboto native standar Android (Material 3)** — 100% offline,
/// tanpa `GoogleFonts` maupun `FontFeature.tabularFigures()`.
///
/// Hierarki bobot 4 lapis profesional di seluruh role (`Admin`, `Guru`, `Siswa`,
/// `Auth`, `Splash`, `Dialog`, `BottomSheet`, dan `Widgets`):
/// 1. **Judul (`FontWeight.w700` Bold):** [pageTitle], [appBarTitle], [sectionTitle],
///    [cardTitle], [headingStyle], [primaryInfo], [heroMetric].
/// 2. **Subjudul & Kontrol UI (`FontWeight.w500` Medium):** [subtitle], [groupLabel],
///    subjudul AppBar, chip filter, tab aktif, badge status, tombol sekunder.
/// 3. **Nilai Data Kunci & Tombol Utama (`FontWeight.w600` SemiBold):**
///    [dataValue], [button], [clockStatus], [tabularNumStyle].
/// 4. **Label Field, Paragraf & Metadata Ringan (`FontWeight.w400` Regular):**
///    [body], [bodyStyle], [supporting].
class AppTypography {
  AppTypography._();

  /// Font Display institusional untuk Judul, Header, KPI & Nama Utama (bundled offline).
  static const String displayFontFamily = 'PlusJakartaSans';

  /// Font UI & Data presisi untuk Tabel, Label, Status, Timestamp & Formulir (bundled offline).
  static const String uiFontFamily = 'Inter';

  /// Palet tinta kontras tinggi (WCAG AA/AAA) agar seluruh teks tegas terpisah dari latar belakang.
  static const Color inkPrimary = Color(0xFF0B1F4B);
  static const Color inkHeading = Color(0xFF0A1429);
  static const Color inkBody = Color(0xFF1E293B);
  static const Color inkSecondary = Color(0xFF334155);
  static const Color inkMuted = Color(0xFF475569);
  static const Color inkHint = Color(0xFF64748B);

  /// Dipertahankan kosong demi kompatibilitas mundur tanpa `FontFeature.tabularFigures()`.
  static const List<FontFeature> tabularFeatures = <FontFeature>[];

  static const SystemUiOverlayStyle navyStatusBarOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  // ==================== LAPIS 1: JUDUL (BOLD w700) ====================

  /// Judul AppBar / Layar (`Roboto`, Bold `w700`, `20 sp` Desktop / `18.5 sp` Mobile, `height: 1.2`).
  static TextStyle pageTitle({
    double fontSize = 18.5,
    FontWeight fontWeight = FontWeight.w700,
    Color color = Colors.white,
    double? letterSpacing,
    double height = 1.2,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing ?? (fontSize >= 20 ? -0.3 : -0.1),
      height: height,
    );
  }

  /// Alias eksplisit judul AppBar (`18.5 sp`, Bold `w700`, `height: 1.2`).
  static TextStyle appBarTitle({
    double fontSize = 18.5,
    FontWeight fontWeight = FontWeight.w700,
    Color color = Colors.white,
    double? letterSpacing,
    double height = 1.2,
  }) {
    return pageTitle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Angka KPI / Statistik Besar (`PlusJakartaSans`, ExtraBold/Bold `w700–w800`, `26–28 sp`).
  static TextStyle heroMetric({
    double fontSize = 27,
    FontWeight fontWeight = FontWeight.w800,
    Color color = inkHeading,
    double letterSpacing = -0.45,
    double height = 1.12,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Judul Seksi (`Informasi Akun`, `Jadwal Hari Ini`, `Ringkasan Kehadiran`).
  static TextStyle sectionTitle({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkHeading,
    double letterSpacing = -0.15,
    double height = 1.25,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Judul Kartu / Nama Utama / Nama Mapel / Judul Dialog & BottomSheet.
  static TextStyle cardTitle({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkHeading,
    double letterSpacing = -0.1,
    double height = 1.25,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Informasi Utama: Nama Pengguna, Nama Mapel, Judul Kartu, Judul Aktivitas.
  static TextStyle primaryInfo({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkHeading,
    double letterSpacing = -0.1,
    double height = 1.25,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Helper judul / heading utama (`PlusJakartaSans`, Bold `w700`).
  static TextStyle headingStyle({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkHeading,
    double height = 1.25,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing ?? (fontSize >= 20 ? -0.3 : -0.1),
    );
  }

  // ==================== LAPIS 2: SUBJUDUL & KONTROL UI (MEDIUM w500) ====================

  /// Subjudul AppBar, Subjudul Kartu, chip filter, tab, badge status, dan tombol sekunder (`Inter`).
  static TextStyle subtitle({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w500,
    Color color = inkSecondary,
    double letterSpacing = -0.05,
    double height = 1.32,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Label Grup & Header Kolom Tabel Uppercase (`Inter`, Bold `w700`, `#334155`).
  static TextStyle groupLabel({
    double fontSize = 11.5,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkSecondary,
    double letterSpacing = 0.65,
    double height = 1.25,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  // ==================== LAPIS 3: NILAI DATA KUNCI & TOMBOL UTAMA (SEMIBOLD w600) ====================

  /// Nilai Data Kunci pada tabel & baris informasi (`Inter`, SemiBold `w600`, `#0A1429`).
  static TextStyle dataValue({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkHeading,
    double letterSpacing = -0.05,
    double height = 1.32,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Teks Tombol Aksi Utama (`PlusJakartaSans`, SemiBold/Bold `w600–w700`).
  static TextStyle button({
    double fontSize = 14.5,
    FontWeight fontWeight = FontWeight.w600,
    Color color = Colors.white,
    double letterSpacing = 0.0,
    double height = 1.25,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Nilai waktu WITA, durasi jadwal, jarak GPS, kode NIP/NISN, dan hitungan sesi (`Inter`).
  static TextStyle clockStatus({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkHeading,
    double letterSpacing = 0.0,
    double? height,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Alias kompatibel untuk angka/kode data (`Inter`, SemiBold `w600`).
  static TextStyle tabularNumStyle({
    double fontSize = 13.5,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkHeading,
    double? height,
    double? letterSpacing,
    bool useDisplayFont = false,
  }) {
    return TextStyle(
      fontFamily: useDisplayFont ? displayFontFamily : uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing ?? 0.0,
    );
  }

  // ==================== LAPIS 4: LABEL FIELD, PARAGRAF & METADATA (REGULAR w400) ====================

  /// Teks Isi / Paragraf / Input Standar (`Inter`, Regular `w400`, `#1E293B`).
  static TextStyle body({
    double fontSize = 13.5,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkBody,
    double height = 1.48,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing ?? 0.0,
    );
  }

  /// Alias teks isi standar (`Inter`, Regular `w400`, `#1E293B`).
  static TextStyle bodyStyle({
    double fontSize = 13.5,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkBody,
    double height = 1.48,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing ?? 0.0,
    );
  }

  /// Label kiri baris info, deskripsi, catatan bantuan, placeholder, dan metadata (`Inter`).
  static TextStyle supporting({
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkMuted,
    double height = 1.45,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing ?? 0.0,
    );
  }

  // ==================== HELPER HEADER APPBAR SERAGAM ====================

  /// Widget judul + subjudul AppBar seragam lintas role (Admin, Guru, Siswa):
  /// - Judul: `Roboto` Bold `w700`, `18.5 sp`, `height: 1.2`, putih.
  /// - Subjudul: `Roboto` Medium `w500`, `12 sp`, putih opacity `0.85`.
  static Widget buildAppBarTitle({
    required String title,
    String subtitle = 'SMA Negeri 2 Tondano',
    double titleFontSize = 18.5,
    double subtitleFontSize = 12.0,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: pageTitle(
            fontSize: titleFontSize,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: 0.0,
            height: 1.2,
          ),
        ),
        if (subtitle.trim().isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.subtitle(
              fontSize: subtitleFontSize,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.85),
              letterSpacing: 0.0,
              height: 1.2,
            ),
          ),
        ],
      ],
    );
  }

  // ==================== TEXT THEME & THEME DATA GLOBAL (ROBOTO MATERIAL 3) ====================

  /// Membangun [TextTheme] global berbasis **Roboto native Material 3** dengan
  /// hierarki bobot 4 lapis (`titleLarge`/`titleMedium` = `w700`, `titleSmall`/`labelLarge`
  /// = `w500`–`w600`, `bodyMedium`/`bodySmall` = `w400`).
  static TextTheme buildTextTheme([TextTheme? base]) {
    final TextTheme root = base ?? ThemeData.light(useMaterial3: true).textTheme;
    return root.copyWith(
      displayLarge: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.45,
        height: 1.15,
        color: inkHeading,
      ),
      displayMedium: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        height: 1.15,
        color: inkHeading,
      ),
      displaySmall: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.2,
        color: inkHeading,
      ),
      headlineLarge: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
        height: 1.2,
        color: inkHeading,
      ),
      headlineMedium: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        height: 1.2,
        color: inkHeading,
      ),
      headlineSmall: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 18.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        height: 1.2,
        color: inkHeading,
      ),
      titleLarge: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        height: 1.25,
        color: inkHeading,
      ),
      titleMedium: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.05,
        height: 1.25,
        color: inkHeading,
      ),
      titleSmall: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.0,
        height: 1.32,
        color: inkSecondary,
      ),
      bodyLarge: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.48,
        color: inkBody,
      ),
      bodyMedium: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.48,
        color: inkBody,
      ),
      bodySmall: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.42,
        color: inkMuted,
      ),
      labelLarge: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.0,
        height: 1.25,
        color: inkHeading,
      ),
      labelMedium: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.0,
        height: 1.3,
        color: inkSecondary,
      ),
      labelSmall: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.65,
        height: 1.25,
        color: inkSecondary,
      ),
    );
  }

  /// Membangun [ThemeData] global VELORA (Dual Typeface Offline: PlusJakartaSans + Inter).
  static ThemeData buildTheme() {
    final TextTheme textTheme = buildTextTheme();

    return ThemeData(
      useMaterial3: true,
      fontFamily: uiFontFamily,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.secondary,
        surface: Colors.white,
      ),
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: navyStatusBarOverlay,
        titleTextStyle: pageTitle(
          fontSize: 18.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
        toolbarTextStyle: subtitle(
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
          textStyle: button(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          textStyle: button(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: subtitle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: AppColors.primary,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.secondary,
          textStyle: subtitle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: AppColors.secondary,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: Color(0xFF1D4ED8), width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.3),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
        labelStyle: supporting(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: inkMuted,
          height: 1.35,
        ),
        floatingLabelStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.0,
          color: inkPrimary,
        ),
        hintStyle: supporting(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: inkHint,
          height: 1.4,
        ),
        helperStyle: supporting(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: inkMuted,
          height: 1.4,
        ),
        errorStyle: subtitle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.danger,
          height: 1.35,
        ),
      ),
      chipTheme: ChipThemeData(
        labelStyle: subtitle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: inkHeading,
        ),
        secondaryLabelStyle: subtitle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: inkMuted,
        selectedLabelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.0,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w400,
          letterSpacing: 0.0,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.0,
                color: AppColors.primary,
              );
            }
            return const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w400,
              letterSpacing: 0.0,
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
        contentTextStyle: subtitle(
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
        titleTextStyle: sectionTitle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: inkHeading,
        ),
        contentTextStyle: body(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: inkSecondary,
          height: 1.4,
        ),
      ),
    );
  }
}
