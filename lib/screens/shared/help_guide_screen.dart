import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class _GuideStep {
  final String title;
  final String description;
  final IconData icon;

  const _GuideStep({
    required this.title,
    required this.description,
    required this.icon,
  });
}

class HelpGuideScreen extends StatelessWidget {
  final String role;

  const HelpGuideScreen({
    super.key,
    required this.role,
  });

  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);

  String get _normalizedRole {
    final String r = role.toLowerCase().trim();
    if (r == 'admin' || r == 'operator') return 'admin';
    if (r == 'kepsek' ||
        r == 'wakasek' ||
        r == 'kepala sekolah' ||
        r == 'wakil kepala sekolah' ||
        r == 'pimpinan') {
      return 'kepsek';
    }
    if (r == 'ortu' || r == 'orang tua' || r == 'wali') return 'ortu';
    if (r == 'guru') return 'guru';
    return 'siswa';
  }

  String get _roleBadgeLabel {
    switch (_normalizedRole) {
      case 'admin':
        return 'Panduan Administrator';
      case 'kepsek':
        return 'Panduan Pimpinan Sekolah';
      case 'ortu':
        return 'Panduan Orang Tua / Wali';
      case 'guru':
        return 'Panduan Guru Pengampu';
      default:
        return 'Panduan Siswa';
    }
  }

  String get _roleIntro {
    switch (_normalizedRole) {
      case 'admin':
        return 'Ikuti panduan berikut untuk mengelola data akun, jadwal pelajaran, perangkat siswa, dan kebijakan keamanan VELORA di SMA Negeri 2 Tondano.';
      case 'kepsek':
        return 'Ikuti panduan berikut untuk memantau ringkasan kehadiran sekolah, mendeteksi siswa berisiko (EWS), memeriksa kehadiran guru, dan mengunduh laporan eksekutif.';
      case 'ortu':
        return 'Ikuti panduan berikut untuk memantau kehadiran putra/putri Anda secara real-time, mengajukan izin atau sakit resmi, serta berkomunikasi dengan wali kelas.';
      case 'guru':
        return 'Ikuti panduan berikut untuk membuka sesi presensi kelas, memantau kehadiran siswa secara real-time, serta mengekspor laporan rekapitulasi.';
      default:
        return 'Ikuti panduan berikut untuk memeriksa jadwal pelajaran, mencatat kehadiran dengan GPS dan kamera, serta mengajukan izin apabila berhalangan hadir.';
    }
  }

  List<_GuideStep> get _steps {
    switch (_normalizedRole) {
      case 'admin':
        return const <_GuideStep>[
          _GuideStep(
            icon: Icons.people_alt_rounded,
            title: 'Kelola Akun Pengguna',
            description:
                'Buka tab Pengguna lalu tekan tombol "+ Tambah" untuk membuat akun Siswa, Guru, atau Admin secara manual maupun melalui impor data CSV. Ketuk kartu pengguna untuk memperbarui data.',
          ),
          _GuideStep(
            icon: Icons.calendar_month_rounded,
            title: 'Kelola Jadwal Pelajaran',
            description:
                'Pada tab Beranda, buka kartu "Kelola Jadwal" untuk menambahkan atau menghapus jadwal mata pelajaran setiap kelas dari hari Senin hingga Jumat.',
          ),
          _GuideStep(
            icon: Icons.devices_rounded,
            title: 'Manajemen Perangkat Siswa',
            description:
                'Buka tab Perangkat untuk memantau perangkat yang tertaut pada akun siswa. Gunakan tombol "Lepas Tautan" apabila siswa mengganti ponsel atau membutuhkan slot perangkat baru.',
          ),
          _GuideStep(
            icon: Icons.tune_rounded,
            title: 'Atur Pengaturan Sistem',
            description:
                'Pada tab Beranda, buka kartu "Pengaturan Sistem" untuk mengatur penguncian perangkat siswa, batas perangkat, radius lokasi sekolah, akurasi GPS, dan deteksi lokasi palsu.',
          ),
          _GuideStep(
            icon: Icons.history_rounded,
            title: 'Pantau Aktivitas & Audit Sistem',
            description:
                'Buka tab Aktivitas untuk memantau riwayat masuk, pengelolaan data, pelepasan perangkat, dan laporan keamanan secara langsung.',
          ),
        ];
      case 'kepsek':
        return const <_GuideStep>[
          _GuideStep(
            icon: Icons.analytics_outlined,
            title: 'Pantau Ringkasan Eksekutif Harian',
            description:
                'Pada Beranda Pimpinan, pantau persentase kehadiran seluruh kelas hari ini, jumlah sesi aktif, serta kedatangan gerbang siswa secara real-time.',
          ),
          _GuideStep(
            icon: Icons.warning_amber_rounded,
            title: 'Tindak Lanjut Early Warning System (EWS)',
            description:
                'Buka menu Analitik & EWS untuk meninjau siswa dengan kehadiran di bawah 75% atau Alpa berulang serta mencetak surat panggilan orang tua resmi.',
          ),
          _GuideStep(
            icon: Icons.badge_outlined,
            title: 'Monitor Kehadiran Harian Guru',
            description:
                'Pantau ketepatan waktu Check-In/Check-Out pendidik, penugasan Dinas Luar, serta rekap skor kedisiplinan bulanan guru.',
          ),
          _GuideStep(
            icon: Icons.picture_as_pdf_rounded,
            title: 'Unduh Laporan Resmi Ber-QR',
            description:
                'Gunakan tombol ekspor PDF pada Ringkasan Pimpinan atau Rekap e-Rapor untuk menghasilkan dokumen resmi berkop sekolah dengan QR verifikasi keaslian.',
          ),
        ];
      case 'ortu':
        return const <_GuideStep>[
          _GuideStep(
            icon: Icons.family_restroom_rounded,
            title: 'Pantau Kehadiran Anak Real-Time',
            description:
                'Pada tab Beranda, lihat status kehadiran gerbang dan sesi kelas putra/putri Anda hari ini beserta ringkasan Hadir, Izin, Sakit, dan Alpa.',
          ),
          _GuideStep(
            icon: Icons.note_add_outlined,
            title: 'Ajukan Izin atau Sakit Resmi',
            description:
                'Gunakan fitur "Ajukan Izin / Sakit" di Beranda untuk mengirimkan surat keterangan orang tua agar segera ditinjau oleh Wali Kelas dan Admin.',
          ),
          _GuideStep(
            icon: Icons.history_rounded,
            title: 'Tinjau Riwayat & Poin Kedisiplinan',
            description:
                'Buka tab Riwayat untuk menyaring catatan kehadiran per status (Hadir, Terlambat, Izin, Sakit, Alpa) serta memantau catatan poin tata tertib dan prestasi.',
          ),
          _GuideStep(
            icon: Icons.forum_outlined,
            title: 'Komunikasi Resmi dengan Sekolah',
            description:
                'Gunakan fitur Pesan Resmi Sekolah untuk berkoordinasi langsung dengan Wali Kelas atau BK secara terarsip di dalam aplikasi VELORA.',
          ),
        ];
      case 'guru':
        return const <_GuideStep>[
          _GuideStep(
            icon: Icons.class_outlined,
            title: 'Pilih Kelas & Atur Jam Sesi',
            description:
                'Pada tab Beranda, pilih kelas mengajar dan mata pelajaran aktif, lalu sesuaikan waktu mulai dan waktu tutup sesi sesuai jam pelajaran (WITA).',
          ),
          _GuideStep(
            icon: Icons.play_circle_outline_rounded,
            title: 'Buka dan Tutup Sesi Presensi',
            description:
                'Tekan tombol "BUKA SESI" agar siswa di kelas tersebut dapat melakukan presensi. Setelah jam pelajaran berakhir, tekan "TUTUP SESI" agar status jadwal berubah menjadi Selesai.',
          ),
          _GuideStep(
            icon: Icons.assignment_rounded,
            title: 'Pantau & Koreksi Rekap Kelas',
            description:
                'Buka tab Rekap Kelas untuk melihat statistik kehadiran, mencari siswa, serta memperbarui status kehadiran (Hadir, Izin, Sakit, atau Alpa) apabila diperlukan.',
          ),
          _GuideStep(
            icon: Icons.download_rounded,
            title: 'Ekspor Laporan Kehadiran',
            description:
                'Tekan tombol "EKSPOR LAPORAN KEHADIRAN" pada tab Rekap Kelas untuk menghasilkan dan membagikan berkas laporan CSV ke penyimpanan ponsel atau WhatsApp.',
          ),
          _GuideStep(
            icon: Icons.report_problem_outlined,
            title: 'Laporkan Kendala Teknis',
            description:
                'Akun Guru mendukung akses multiperangkat. Apabila mengalami kendala jadwal, sesi, atau sistem, gunakan menu "Lapor Kendala" di halaman Profil Guru.',
          ),
        ];
      default:
        return const <_GuideStep>[
          _GuideStep(
            icon: Icons.gps_fixed_rounded,
            title: 'Aktifkan Layanan GPS Sekolah',
            description:
                'Pastikan GPS ponsel aktif dan Anda berada dalam radius area SMA Negeri 2 Tondano dengan akurasi sinyal stabil sesuai kebijakan sekolah, tanpa menggunakan aplikasi lokasi palsu.',
          ),
          _GuideStep(
            icon: Icons.calendar_today_rounded,
            title: 'Periksa Jadwal Pelajaran',
            description:
                'Buka tab Jadwal untuk melihat seluruh mata pelajaran kelas Anda dari Senin hingga Jumat. Status "Berlangsung" tampil saat Guru membuka sesi hari ini.',
          ),
          _GuideStep(
            icon: Icons.camera_alt_rounded,
            title: 'Lakukan Presensi Kehadiran',
            description:
                'Ketika sesi dibuka Guru dan banner GPS terverifikasi, tekan tombol "MULAI PRESENSI" di Beranda. Posisikan wajah di tengah bingkai kamera lalu tekan tombol kamera.',
          ),
          _GuideStep(
            icon: Icons.note_add_outlined,
            title: 'Ajukan Izin atau Sakit',
            description:
                'Jika berhalangan hadir, buka tab Riwayat lalu tekan tombol "Izin / Sakit" di pojok kanan bawah untuk mengirimkan keterangan izin atau sakit kepada Guru pengampu.',
          ),
          _GuideStep(
            icon: Icons.support_agent_rounded,
            title: 'Perangkat & Bantuan Kendala',
            description:
                'Akun siswa dilindungi kebijakan penguncian perangkat sekolah. Jika berganti ponsel atau mengalami kendala GPS/absen, gunakan menu "Lapor Kendala" di halaman Profil.',
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<_GuideStep> guideSteps = _steps;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const VeloraAdaptivePageHeader(
        title: 'Panduan Penggunaan',
        subtitle: 'SMA Negeri 2 Tondano',
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: ResponsiveLayout.isDesktop(context) ? 24 : 16,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Kartu Header Panduan sesuai Peran
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.menu_book_rounded,
                          color: _brightBlue,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _roleBadgeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.cardTitle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'VELORA • SMA Negeri 2 Tondano',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.subtitle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: AppTypography.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _roleIntro,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF475569),
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Daftar Kartu Langkah Panduan
            ...List<Widget>.generate(guideSteps.length, (index) {
              final _GuideStep step = guideSteps[index];
              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14.0),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _navyDark,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(step.icon, size: 16, color: _brightBlue),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  step.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: _navyDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            step.description,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF475569),
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
      ),
    );
  }
}
