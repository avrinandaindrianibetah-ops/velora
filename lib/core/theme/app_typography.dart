import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Sistem tipografi institusional global VELORA (SMA Negeri 2 Tondano).
///
/// Kombinasi **Plus Jakarta Sans + Inter (bergaya SF Pro)** lintas seluruh layar
/// (Auth, Admin, Guru, Siswa, Shared, dan Widgets) pada Android & Web:
///
/// 1. **Plus Jakarta Sans (Judul & Informasi Utama — Menonjol):**
///    - [pageTitle], [heroMetric], [sectionTitle], [primaryInfo], [button].
/// 2. **Inter (Subjudul, Deskripsi, & Jam/Status Bergaya SF Pro):**
///    - [subtitle], [groupLabel], [body], [supporting], [clockStatus].
/// 3. **Angka & Jam Presisi (`tabular-nums`):**
///    - [clockStatus], [heroMetric], dan [tabularNumStyle] wajib menyertakan
///      `FontFeature.tabularFigures()` agar jam live WITA, persentase EWS,
///      jarak GPS (`m`/`km`), NIP/NISN, dan hitungan sesi stabil tidak bergetar.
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

  static const SystemUiOverlayStyle navyStatusBarOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  // ==================== KELOMPOK PLUS JAKARTA SANS ====================

  /// Judul AppBar / Layar (`Plus Jakarta Sans`, Bold `w700`, `20–22 sp`, `letterSpacing: -0.4`).
  static TextStyle pageTitle({
    double fontSize = 20,
    FontWeight fontWeight = FontWeight.w700,
    Color color = Colors.white,
    double letterSpacing = -0.4,
    double height = 1.2,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Angka Utama / Persentase EWS & Hero Beranda
  /// (`Plus Jakarta Sans`, Bold `w700`, `24–32 sp`, `letterSpacing: -0.5`, `tabularFigures`).
  static TextStyle heroMetric({
    double fontSize = 28,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkPrimary,
    double letterSpacing = -0.5,
    double height = 1.1,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    ).copyWith(fontFeatures: tabularFeatures);
  }

  /// Judul Seksi / Kartu (`Plus Jakarta Sans`, SemiBold `w600`, `15–16 sp`, `letterSpacing: -0.25`).
  static TextStyle sectionTitle({
    double fontSize = 15.5,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkPrimary,
    double letterSpacing = -0.25,
    double height = 1.3,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Informasi Utama: Nama Pengguna, Nama Mapel, Judul Aktivitas, Inisial Avatar
  /// (`Plus Jakarta Sans`, SemiBold `w600`, `15–16 sp`, `letterSpacing: -0.2`).
  static TextStyle primaryInfo({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w600,
    Color color = inkPrimary,
    double letterSpacing = -0.2,
    double height = 1.3,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Teks Tombol Aksi (`Plus Jakarta Sans`, SemiBold `w600`, `14–15 sp`, `letterSpacing: -0.1`).
  static TextStyle button({
    double fontSize = 14.5,
    FontWeight fontWeight = FontWeight.w600,
    Color color = Colors.white,
    double letterSpacing = -0.1,
    double height = 1.25,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  // ==================== KELOMPOK INTER (BERGAYA SF PRO) ====================

  /// Subjudul AppBar (`SMA Negeri 2 Tondano`), label chip/badge, dan subjudul ringan
  /// (`Inter`, Medium `w500`, `12–14 sp`, `letterSpacing: -0.1`).
  static TextStyle subtitle({
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w500,
    Color color = inkSecondary,
    double letterSpacing = -0.1,
    double height = 1.3,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Label Grup Kapital Kecil (`PEMANTAUAN HARIAN`, `KELOLA DATA`, `SESI PRESENSI AKTIF`)
  /// (`Inter`, Medium `w500`, `12 sp`, `letterSpacing: 0.5`).
  static TextStyle groupLabel({
    double fontSize = 12,
    FontWeight fontWeight = FontWeight.w500,
    Color color = inkMuted,
    double letterSpacing = 0.5,
    double height = 1.25,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Teks Isi / Nilai Data Standar seperti Email, Alamat, Alasan Izin
  /// (`Inter`, Regular `w400`, `14 sp`, `height: 1.45`).
  static TextStyle body({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkBody,
    double height = 1.45,
    double? letterSpacing,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Deskripsi & Informasi Pendukung: `Guru belum ditetapkan`, `Belum ada presensi hari ini`,
  /// label baris `NIP`/`Email`, ruang, catatan kaki `© 2026 VELORA`
  /// (`Inter`, Regular `w400`, `12–13 sp`, `height: 1.4`, `#64748B`).
  static TextStyle supporting({
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkMuted,
    double height = 1.4,
    double? letterSpacing,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// Jam WITA, durasi jadwal, status bar internal (`Aktif • 06:35 WITA`), jam live kamera,
  /// jarak `m`/`km`, angka NIP/NISN & hitungan sesi
  /// (`Inter`, Medium–SemiBold `w500`–`w600`, `letterSpacing: -0.25` bergaya SF Pro, `tabularFigures`).
  static TextStyle clockStatus({
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w500,
    Color color = inkPrimary,
    double letterSpacing = -0.25,
    double? height,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    ).copyWith(fontFeatures: tabularFeatures);
  }

  // ==================== HELPER HEADER APPBAR SERAGAM ====================

  /// Widget judul + subjudul AppBar seragam lintas role (Admin, Guru, Siswa)
  /// menggunakan [pageTitle] (`Plus Jakarta Sans` Bold 20sp) + jarak 2.5px +
  /// [subtitle] (`Inter` Medium 12sp putih alpha 0.78).
  static Widget buildAppBarTitle({
    required String title,
    String subtitle = 'SMA Negeri 2 Tondano',
    double titleFontSize = 20,
    double subtitleFontSize = 12,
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
            color: Colors.white,
          ),
        ),
        if (subtitle.trim().isNotEmpty) ...[
          const SizedBox(height: 2.5),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.subtitle(
              fontSize: subtitleFontSize,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.78),
              height: 1.2,
            ),
          ),
        ],
      ],
    );
  }

  // ==================== ALIAS KOMPATIBEL (ZERO REGRESSION) ====================

  /// Helper angka presisi dengan lebar digit seragam (`tabular-nums`).
  /// Menggunakan `Plus Jakarta Sans` bila [useDisplayFont] bernilai `true`,
  /// atau `Inter` bergaya SF Pro (`letterSpacing: -0.25`) untuk jam/status/metrik kecil.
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
            letterSpacing: letterSpacing ?? -0.35,
          )
        : GoogleFonts.inter(
            fontSize: fontSize,
            fontWeight: fontWeight,
            color: color,
            height: height,
            letterSpacing: letterSpacing ?? -0.25,
          );
    return base.copyWith(fontFeatures: tabularFeatures);
  }

  /// Helper judul / informasi utama menggunakan `Plus Jakarta Sans`.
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

  /// Helper teks isi / label menggunakan `Inter`.
  static TextStyle bodyStyle({
    double fontSize = 13.5,
    FontWeight fontWeight = FontWeight.w400,
    Color color = inkBody,
    double height = 1.45,
    double? letterSpacing,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  // ==================== TEXT THEME & THEME DATA GLOBAL ====================

  /// Membangun [TextTheme] lengkap Material 3 berbasis `GoogleFonts.interTextTheme(...)`
  /// dengan seluruh slot judul (`display*`, `headline*`, `title*`, `labelLarge`)
  /// dikunci ke `Plus Jakarta Sans` sehingga mustahil jatuh ke font sistem Roboto.
  static TextTheme buildTextTheme([TextTheme? base]) {
    final TextTheme interBase = GoogleFonts.interTextTheme(base);
    return interBase.copyWith(
      displayLarge: GoogleFonts.plusJakartaSans(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.15,
        color: inkPrimary,
      ),
      displayMedium: GoogleFonts.plusJakartaSans(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.18,
        color: inkPrimary,
      ),
      displaySmall: GoogleFonts.plusJakartaSans(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.45,
        height: 1.2,
        color: inkPrimary,
      ),
      headlineLarge: GoogleFonts.plusJakartaSans(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.2,
        color: inkPrimary,
      ),
      headlineMedium: GoogleFonts.plusJakartaSans(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.2,
        color: inkPrimary,
      ),
      headlineSmall: GoogleFonts.plusJakartaSans(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.25,
        color: inkPrimary,
      ),
      titleLarge: GoogleFonts.plusJakartaSans(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        height: 1.3,
        color: inkPrimary,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.32,
        color: inkPrimary,
      ),
      titleSmall: GoogleFonts.plusJakartaSans(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        height: 1.35,
        color: inkPrimary,
      ),
      bodyLarge: GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: inkBody,
      ),
      bodyMedium: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: inkBody,
      ),
      bodySmall: GoogleFonts.inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: inkMuted,
      ),
      labelLarge: GoogleFonts.plusJakartaSans(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        height: 1.25,
        color: inkPrimary,
      ),
      labelMedium: GoogleFonts.inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
        height: 1.3,
        color: inkSecondary,
      ),
      labelSmall: GoogleFonts.inter(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
        height: 1.3,
        color: inkMuted,
      ),
    );
  }

  /// Membangun [ThemeData] global VELORA (Android Mobile & Web) dengan basis
  /// `Inter` dan hierarki judul `Plus Jakarta Sans` di seluruh komponen Material 3.
  static ThemeData buildTheme() {
    final TextTheme textTheme = buildTextTheme();
    final String? defaultFontFamily = GoogleFonts.inter().fontFamily;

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
        systemOverlayStyle: navyStatusBarOverlay,
        titleTextStyle: pageTitle(color: Colors.white),
        toolbarTextStyle: subtitle(
          fontSize: 13,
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
          textStyle: button(color: Colors.white),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          textStyle: button(color: Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: button(fontSize: 14, color: AppColors.primary),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.secondary,
          textStyle: button(fontSize: 14, color: AppColors.secondary),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        labelStyle: subtitle(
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
        hintStyle: body(
          fontSize: 13.5,
          color: inkHint,
          height: 1.4,
        ),
        helperStyle: supporting(
          fontSize: 12,
          color: inkMuted,
          height: 1.35,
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
          color: inkPrimary,
        ),
        secondaryLabelStyle: subtitle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: inkMuted,
        selectedLabelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        unselectedLabelStyle: GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.1,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return GoogleFonts.plusJakartaSans(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
                color: AppColors.primary,
              );
            }
            return GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.1,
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
          color: inkPrimary,
        ),
        contentTextStyle: body(
          fontSize: 14,
          color: inkSecondary,
          height: 1.45,
        ),
      ),
    );
  }
}
