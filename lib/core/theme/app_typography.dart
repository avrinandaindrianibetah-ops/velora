import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';

/// Ekstensi kompatibel agar pemanggilan `.tabularFigures()` yang tersisa
/// tetap mengembalikan [TextStyle] aman di semua perangkat.
extension VeloraTypographyCompatExtension on TextStyle {
  TextStyle tabularFigures() => this;
}

/// Sistem tipografi & desain institusional global VELORA (`SMA Negeri 2 Tondano`)
/// menggunakan pasangan dual-typeface offline yang profesional:
/// - **Display (`PlusJakartaSans`)**: Judul halaman, judul seksi, angka KPI, dan tombol utama.
/// - **UI & Data (`Inter`)**: Label formulir, sel tabel, paragraf, timestamp, dan badge status.
///
/// Dirancang dengan **Modular Enterprise Type Scale** dan kontras WCAG AA/AAA
/// agar setiap tingkat informasi (Judul → Seksi → Kartu → Data → Paragraf → Metadata)
/// langsung terbaca sekilas tanpa saling bertabrakan.
class AppTypography {
  AppTypography._();

  /// Font Display institusional untuk Judul, Header, KPI & Nama Utama (bundled offline).
  static const String displayFontFamily = 'PlusJakartaSans';

  /// Font UI & Data presisi untuk Tabel, Label, Status, Timestamp & Formulir (bundled offline).
  static const String uiFontFamily = 'Inter';

  /// Palet tinta institusional kontras tinggi (Slate 900 → Slate 500, WCAG AA/AAA).
  static const Color inkPrimary = Color(0xFF0B1F4B);
  static const Color inkHeading = Color(0xFF0F172A);
  static const Color inkBody = Color(0xFF1E293B);
  static const Color inkSecondary = Color(0xFF334155);
  static const Color inkMuted = Color(0xFF475569);
  static const Color inkHint = Color(0xFF64748B);

  /// Dipertahankan kosong demi kompatibilitas aman lintas mesin rendering Android/Web.
  static const List<FontFeature> tabularFeatures = <FontFeature>[];

  static const SystemUiOverlayStyle navyStatusBarOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  // ==================== LAPIS 1: DISPLAY & JUDUL (PlusJakartaSans) ====================

  /// Judul Halaman / AppBar (`PlusJakartaSans`, Bold `w700`, tracking rapat presisi).
  static TextStyle pageTitle({
    double fontSize = 19,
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
      letterSpacing:
          letterSpacing ?? (fontSize >= 22 ? -0.45 : (fontSize >= 19 ? -0.3 : -0.15)),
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

  /// Angka KPI / Statistik Besar (`PlusJakartaSans`, ExtraBold `w800`, `28–32 sp`).
  static TextStyle heroMetric({
    double fontSize = 28,
    FontWeight fontWeight = FontWeight.w800,
    Color color = inkHeading,
    double letterSpacing = -0.6,
    double height = 1.1,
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
    double fontSize = 16.5,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkHeading,
    double letterSpacing = -0.25,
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

  /// Judul Kartu / Nama Mapel / Judul Dialog (`PlusJakartaSans`, Bold `w700`, `15 sp`).
  static TextStyle cardTitle({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkHeading,
    double letterSpacing = -0.15,
    double height = 1.28,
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

  /// Informasi Utama: Nama Siswa/Guru, Judul Baris Utama (`PlusJakartaSans`, SemiBold `w600`).
  static TextStyle primaryInfo({
    double fontSize = 14.5,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkHeading,
    double letterSpacing = -0.1,
    double height = 1.3,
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

  /// Helper judul / heading umum (`PlusJakartaSans`).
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
      letterSpacing: letterSpacing ?? (fontSize >= 20 ? -0.35 : -0.15),
    );
  }

  // ==================== LAPIS 2: SUBJUDUL, OVERLINE & KONTROL UI (Inter) ====================

  /// Subjudul AppBar, Subjudul Kartu, chip filter, tab, badge status, dan tombol sekunder.
  static TextStyle subtitle({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w500,
    Color color = inkSecondary,
    double letterSpacing = -0.05,
    double height = 1.35,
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

  /// Label Grup & Header Kolom Tabel Uppercase (`Inter`, SemiBold `w600`, tracking `+0.75`).
  static TextStyle groupLabel({
    double fontSize = 11,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkMuted,
    double letterSpacing = 0.75,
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

  // ==================== LAPIS 3: NILAI DATA KUNCI & TOMBOL UTAMA ====================

  /// Nilai Data Kunci pada tabel & baris informasi (`Inter`, SemiBold `w600`, `#0F172A`).
  static TextStyle dataValue({
    double fontSize = 13.5,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkHeading,
    double letterSpacing = -0.05,
    double height = 1.35,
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

  /// Teks Tombol Aksi Utama (`PlusJakartaSans`, SemiBold `w600`).
  static TextStyle button({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w600,
    Color color = Colors.white,
    double letterSpacing = 0.0,
    double height = 1.2,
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
    double fontSize = 12.5,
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

  // ==================== LAPIS 4: PARAGRAF, INPUT & METADATA (Inter Regular) ====================

  /// Teks Isi / Paragraf / Input Standar (`Inter`, Regular `w400`, `14 sp`, `height: 1.52`).
  static TextStyle body({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkBody,
    double height = 1.52,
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

  /// Alias teks isi standar (`Inter`, Regular `w400`, `13.5 sp`, `height: 1.5`).
  static TextStyle bodyStyle({
    double fontSize = 13.5,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkBody,
    double height = 1.5,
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
    double height = 1.44,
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

  /// Metadata mikro & keterangan waktu sekunder (`Inter`, `11.5 sp`, `#64748B`).
  static TextStyle caption({
    double fontSize = 11.5,
    FontWeight fontWeight = FontWeight.w500,
    Color color = inkHint,
    double height = 1.35,
    double letterSpacing = 0.05,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  // ==================== HELPER HEADER APPBAR SERAGAM ====================

  /// Widget judul + subjudul AppBar seragam lintas role (Admin, Guru, Siswa, Orang Tua).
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
            letterSpacing: -0.15,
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
              color: Colors.white.withValues(alpha: 0.84),
              letterSpacing: 0.0,
              height: 1.2,
            ),
          ),
        ],
      ],
    );
  }

  // ==================== TEXT THEME & THEME DATA GLOBAL (ZERO LAVENDER M3) ====================

  /// Membangun [TextTheme] global berbasis dual-typeface offline (`PlusJakartaSans` + `Inter`).
  static TextTheme buildTextTheme([TextTheme? base]) {
    final TextTheme root = base ?? ThemeData.light(useMaterial3: true).textTheme;
    return root.copyWith(
      displayLarge: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 32,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.65,
        height: 1.12,
        color: inkHeading,
      ),
      displayMedium: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.55,
        height: 1.15,
        color: inkHeading,
      ),
      displaySmall: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.2,
        color: inkHeading,
      ),
      headlineLarge: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
        height: 1.22,
        color: inkHeading,
      ),
      headlineMedium: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.22,
        color: inkHeading,
      ),
      headlineSmall: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        height: 1.25,
        color: inkHeading,
      ),
      titleLarge: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 16.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        height: 1.25,
        color: inkHeading,
      ),
      titleMedium: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        height: 1.28,
        color: inkHeading,
      ),
      titleSmall: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.05,
        height: 1.32,
        color: inkSecondary,
      ),
      bodyLarge: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.52,
        color: inkBody,
      ),
      bodyMedium: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.5,
        color: inkBody,
      ),
      bodySmall: const TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.0,
        height: 1.44,
        color: inkMuted,
      ),
      labelLarge: const TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.0,
        height: 1.2,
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
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.75,
        height: 1.25,
        color: inkMuted,
      ),
    );
  }

  /// Membangun [ThemeData] global VELORA dengan ColorScheme institusional eksplisit
  /// (bebas tint ungu/lavender bawaan Material 3, kontrol seragam & tenang).
  static ThemeData buildTheme() {
    final TextTheme textTheme = buildTextTheme();

    const ColorScheme scheme = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFE8EFFA),
      onPrimaryContainer: AppColors.primary,
      secondary: AppColors.secondary,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFEFF6FF),
      onSecondaryContainer: Color(0xFF1D4ED8),
      tertiary: AppColors.accent,
      onTertiary: Colors.white,
      tertiaryContainer: Color(0xFFECFDF5),
      onTertiaryContainer: Color(0xFF065F46),
      error: AppColors.danger,
      onError: Colors.white,
      errorContainer: Color(0xFFFEF2F2),
      onErrorContainer: Color(0xFF991B1B),
      surface: Colors.white,
      onSurface: inkHeading,
      onSurfaceVariant: inkMuted,
      outline: AppColors.borderStrong,
      outlineVariant: AppColors.border,
      shadow: Color(0x140F172A),
      scrim: Color(0x660F172A),
      inverseSurface: Color(0xFF0F172A),
      onInverseSurface: Colors.white,
      inversePrimary: Color(0xFF93C5FD),
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Color(0xFFF8FAFC),
      surfaceContainer: Color(0xFFF1F5F9),
      surfaceContainerHigh: Color(0xFFE2E8F0),
      surfaceContainerHighest: Color(0xFFE2E8F0),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: uiFontFamily,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: scheme,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      splashFactory: InkRipple.splashFactory,
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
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
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(0, AppColors.buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppColors.borderRadius),
          ),
          textStyle: button(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppColors.borderRadius),
          ),
          textStyle: button(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          backgroundColor: Colors.white,
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          side: const BorderSide(color: AppColors.borderStrong),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppColors.borderRadius),
          ),
          textStyle: subtitle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColors.primary,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.secondary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: subtitle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColors.secondary,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.selected)) {
                return AppColors.cobalt;
              }
              return AppColors.surfaceSubtle;
            },
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.selected)) {
                return Colors.white;
              }
              return AppColors.primary;
            },
          ),
          side: WidgetStateProperty.all<BorderSide>(
            const BorderSide(color: AppColors.border),
          ),
          shape: WidgetStateProperty.all<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
          padding: WidgetStateProperty.all<EdgeInsetsGeometry>(
            const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          textStyle: WidgetStateProperty.all<TextStyle>(
            subtitle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          overlayColor: WidgetStateProperty.all<Color>(
            const Color(0x0D0B1F4B),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.secondary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.3),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.6),
        ),
        labelStyle: supporting(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: inkMuted,
          height: 1.3,
        ),
        floatingLabelStyle: const TextStyle(
          fontFamily: uiFontFamily,
          fontSize: 13,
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
        backgroundColor: AppColors.surfaceSubtle,
        selectedColor: AppColors.cobalt,
        disabledColor: const Color(0xFFF1F5F9),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        pressElevation: 0,
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        labelStyle: subtitle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: AppColors.primary,
        ),
        secondaryLabelStyle: subtitle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        checkmarkColor: Colors.white,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.primary,
        unselectedLabelColor: inkMuted,
        indicatorColor: AppColors.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: AppColors.border,
        labelStyle: subtitle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.primary,
        ),
        unselectedLabelStyle: subtitle(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: inkMuted,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: inkMuted,
        textColor: inkHeading,
        titleTextStyle: primaryInfo(fontSize: 14, color: inkHeading),
        subtitleTextStyle: supporting(fontSize: 12.5, color: inkMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? Colors.white : const Color(0xFF64748B),
        ),
        trackColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? AppColors.primary
              : const Color(0xFFE2E8F0),
        ),
        trackOutlineColor: WidgetStateProperty.all<Color>(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? AppColors.primary
              : Colors.white,
        ),
        checkColor: WidgetStateProperty.all<Color>(Colors.white),
        side: const BorderSide(color: AppColors.borderStrong, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shadowColor: const Color(0x1A0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.border),
        ),
        textStyle: body(fontSize: 13.5, color: inkHeading),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: body(fontSize: 13.5, color: inkHeading),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStateProperty.all<Color>(Colors.white),
          surfaceTintColor: WidgetStateProperty.all<Color>(Colors.transparent),
          shape: WidgetStateProperty.all<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: inkMuted,
        elevation: 0,
        selectedLabelStyle: TextStyle(
          fontFamily: uiFontFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.0,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: uiFontFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFFE8EFFA),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                fontFamily: uiFontFamily,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.0,
                color: AppColors.primary,
              );
            }
            return const TextStyle(
              fontFamily: uiFontFamily,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.0,
              color: inkMuted,
            );
          },
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 2,
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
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
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: const Color(0x220F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
        titleTextStyle: sectionTitle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: inkHeading,
        ),
        contentTextStyle: body(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: inkSecondary,
          height: 1.5,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
      ),
    );
  }
}
