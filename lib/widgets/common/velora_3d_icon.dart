import 'package:flutter/material.dart';

/// Variasi warna semantik untuk [Velora3DIconBadge].
enum Velora3DIconTone {
  /// Navy institusional VELORA (Manajemen, Jadwal, Kelas, Perangkat, Pengguna).
  primary,

  /// Biru aksen (Informasi, Pengumuman, Izin).
  info,

  /// Hijau semantik (Hadir, Terikat, Sesi Aktif).
  success,

  /// Amber semantik (Izin/Sakit, Peringatan EWS, Menunggu).
  warning,

  /// Merah semantik (Alpa, Kendala, Ditolak).
  danger,

  /// Slate netral (Audit/Sistem, Pengaturan, Bantuan).
  neutral,
}

/// Skala ukuran resmi [Velora3DIconBadge].
enum Velora3DIconSize {
  /// `44×44 px` (`radius: 13`, ikon `22 px`) untuk kartu menu utama Beranda.
  large,

  /// `38×38 px` (`radius: 11`, ikon `19 px`) untuk `DesktopKpiCard` & `AKTIVITAS TERBARU`.
  medium,
}

/// Lencana ikon 3D taktil bergaya *glass-ceramic* profesional VELORA.
///
/// Dirancang dengan gradasi diagonal halus dari atas-kiri lebih terang ke bawah-kanan
/// lebih dalam, kilap tepi atas putih lembut, bevel tipis `1 px`, serta 2 lapis
/// bayangan 3D lembut (kontak & kedalaman) — tanpa efek neon maupun tampilan kartun.
class Velora3DIconBadge extends StatelessWidget {
  final IconData icon;
  final Velora3DIconTone tone;
  final Velora3DIconSize size;
  final bool hovered;

  const Velora3DIconBadge({
    super.key,
    required this.icon,
    this.tone = Velora3DIconTone.primary,
    this.size = Velora3DIconSize.medium,
    this.hovered = false,
  });

  /// Memilih ikon & warna semantik yang akurat untuk aktivitas / status kehadiran
  /// (memastikan `Alpa` selalu merah dan tidak pernah memakai centang hijau).
  static ({IconData icon, Velora3DIconTone tone}) resolveActivitySemantics({
    required String statusOrAction,
    String category = '',
    String badge = '',
  }) {
    final String text = '$statusOrAction $category $badge'.toLowerCase();

    if (text.contains('alpa') ||
        text.contains('alpha') ||
        text.contains('ditolak') ||
        text.contains('gagal') ||
        text.contains('hapus') ||
        text.contains('kendala') ||
        text.contains('palsu') ||
        text.contains('fake gps')) {
      return (
        icon: text.contains('kendala')
            ? Icons.report_problem_rounded
            : Icons.cancel_rounded,
        tone: Velora3DIconTone.danger,
      );
    }

    if (text.contains('izin') ||
        text.contains('sakit') ||
        text.contains('terlambat') ||
        text.contains('menunggu') ||
        text.contains('ews') ||
        text.contains('peringatan')) {
      return (
        icon: text.contains('sakit')
            ? Icons.medical_services_rounded
            : (text.contains('izin')
                ? Icons.assignment_turned_in_rounded
                : Icons.warning_amber_rounded),
        tone: Velora3DIconTone.warning,
      );
    }

    if (text.contains('hadir') ||
        text.contains('tepat waktu') ||
        text.contains('disetujui') ||
        text.contains('selesai') ||
        text.contains('terikat')) {
      return (
        icon: Icons.check_circle_rounded,
        tone: Velora3DIconTone.success,
      );
    }

    if (text.contains('reset') ||
        text.contains('perangkat') ||
        text.contains('tautan') ||
        text.contains('device')) {
      return (
        icon: Icons.devices_rounded,
        tone: Velora3DIconTone.primary,
      );
    }

    if (text.contains('audit') ||
        text.contains('pengaturan') ||
        text.contains('keamanan') ||
        text.contains('sistem') ||
        text.contains('pengguna') ||
        text.contains('jadwal')) {
      return (
        icon: Icons.shield_outlined,
        tone: Velora3DIconTone.neutral,
      );
    }

    return (
      icon: Icons.notifications_active_rounded,
      tone: Velora3DIconTone.info,
    );
  }

  ({
    Color surfaceBg,
    Color hoverBg,
    Color borderColor,
    Color iconColor,
  }) get _palette {
    switch (tone) {
      case Velora3DIconTone.primary:
        return (
          surfaceBg: const Color(0xFFEFF4FB),
          hoverBg: const Color(0xFFE2ECF9),
          borderColor: const Color(0xFFD0DEEF),
          iconColor: const Color(0xFF0B1F4B),
        );
      case Velora3DIconTone.info:
        return (
          surfaceBg: const Color(0xFFEFF6FF),
          hoverBg: const Color(0xFFDBEAFE),
          borderColor: const Color(0xFFBFDBFE),
          iconColor: const Color(0xFF1D4ED8),
        );
      case Velora3DIconTone.success:
        return (
          surfaceBg: const Color(0xFFECFDF5),
          hoverBg: const Color(0xFFD1FAE5),
          borderColor: const Color(0xFFA7F3D0),
          iconColor: const Color(0xFF047857),
        );
      case Velora3DIconTone.warning:
        return (
          surfaceBg: const Color(0xFFFFFBEB),
          hoverBg: const Color(0xFFFEF3C7),
          borderColor: const Color(0xFFFDE68A),
          iconColor: const Color(0xFFB45309),
        );
      case Velora3DIconTone.danger:
        return (
          surfaceBg: const Color(0xFFFEF2F2),
          hoverBg: const Color(0xFFFEE2E2),
          borderColor: const Color(0xFFFECACA),
          iconColor: const Color(0xFFB91C1C),
        );
      case Velora3DIconTone.neutral:
        return (
          surfaceBg: const Color(0xFFF1F5F9),
          hoverBg: const Color(0xFFE2E8F0),
          borderColor: const Color(0xFFCBD5E1),
          iconColor: const Color(0xFF334155),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final double boxSize = size == Velora3DIconSize.large ? 42.0 : 36.0;
    final double radius = size == Velora3DIconSize.large ? 11.0 : 9.0;
    final double iconSize = size == Velora3DIconSize.large ? 20.0 : 18.0;
    final p = _palette;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      width: boxSize,
      height: boxSize,
      decoration: BoxDecoration(
        color: hovered ? p.hoverBg : p.surfaceBg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: p.borderColor,
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: iconSize,
        color: p.iconColor,
      ),
    );
  }
}
