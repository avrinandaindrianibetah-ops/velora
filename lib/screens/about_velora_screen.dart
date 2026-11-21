import 'package:flutter/material.dart';
import '../widgets/profile_shared_widgets.dart';
import '../widgets/responsive_container.dart';

class AboutVeloraScreen extends StatelessWidget {
  const AboutVeloraScreen({super.key});

  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _greenSuccess = Color(0xFF19B77A);

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE2E8F0)),
      boxShadow: [
        BoxShadow(
          color: _navyDark.withValues(alpha: 0.03),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    );
  }

  Widget _buildAppLogo() {
    return Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: _brightBlue.withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Image.asset(
          'assets/app_logo.png',
          width: 84,
          height: 84,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [_navyDark, _brightBlue, Color(0xFF1B8A9E)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Center(
                child: Text(
                  'V',
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFeatureItem({
    required IconData icon,
    required Color color,
    required String text,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF334155),
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTechnicalRow({
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 6,
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: _navyDark,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTeamMemberRow({
    required String name,
    required String role,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF2FF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.person_outline_rounded,
            size: 20,
            color: _brightBlue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: _navyDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                role,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: AppBar(
        backgroundColor: _navyDark,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: Colors.white,
            size: 22,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Tentang VELORA',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
      body: ResponsiveContainer(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              // KARTU 1: IDENTITAS APLIKASI
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    _buildAppLogo(),
                    const SizedBox(height: 14),
                    const Text(
                      'VELORA',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: _navyDark,
                        letterSpacing: 1.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Sistem Presensi & Pemantauan Kehadiran Siswa',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF475569),
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF2FF),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _brightBlue.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Text(
                        'Versi 1.0.0',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _brightBlue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KARTU 2: MENGENAI APLIKASI & FITUR UTAMA
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16.0),
                decoration: _cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 19,
                          color: _brightBlue,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Mengenai Aplikasi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'VELORA adalah sistem presensi digital real-time berbasis validasi lokasi GPS, kamera, dan keamanan perangkat untuk memudahkan pemantauan serta rekapitulasi kehadiran siswa.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF475569),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Fitur Utama',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: _navyDark,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _buildFeatureItem(
                      icon: Icons.location_on_rounded,
                      color: _brightBlue,
                      text:
                          'Validasi radius lokasi GPS (geofencing) sesuai kebijakan aktif.',
                    ),
                    _buildFeatureItem(
                      icon: Icons.gpp_good_rounded,
                      color: const Color(0xFFDC2626),
                      text:
                          'Deteksi lokasi palsu (anti-fake GPS) untuk menjaga keakuratan presensi.',
                    ),
                    _buildFeatureItem(
                      icon: Icons.camera_alt_rounded,
                      color: _navyDark,
                      text:
                          'Verifikasi kamera langsung saat pencatatan kehadiran.',
                    ),
                    _buildFeatureItem(
                      icon: Icons.phonelink_lock_rounded,
                      color: const Color(0xFF7C3AED),
                      text:
                          'Penguncian perangkat pada akun siswa untuk mencegah titip presensi.',
                    ),
                    _buildFeatureItem(
                      icon: Icons.cloud_sync_rounded,
                      color: _greenSuccess,
                      text:
                          'Sinkronisasi antrean luring (offline) otomatis saat jaringan kembali stabil.',
                    ),
                    _buildFeatureItem(
                      icon: Icons.notifications_active_rounded,
                      color: const Color(0xFFF59E0B),
                      text:
                          'Peringatan dini tingkat kehadiran serta ekspor rekapitulasi kelas.',
                      isLast: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KARTU 3: INFORMASI PEMBARUAN
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16.0),
                decoration: _cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.update_rounded,
                          size: 19,
                          color: _brightBlue,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Informasi Pembaruan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildTechnicalRow(
                      label: 'Versi Aplikasi',
                      value: '1.0.0',
                    ),
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    _buildTechnicalRow(
                      label: 'Pembaruan Terakhir',
                      value: '21 November 2026',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KARTU 4: INSTANSI
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16.0),
                decoration: _cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.school_rounded,
                          size: 19,
                          color: _brightBlue,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Instansi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.account_balance_rounded,
                            size: 22,
                            color: _brightBlue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'SMA Negeri 2 Tondano',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KARTU 4: PENGEMBANG
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16.0),
                decoration: _cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.code_rounded,
                          size: 19,
                          color: _brightBlue,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Pengembang',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.person_rounded,
                            size: 22,
                            color: _brightBlue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Avrinanda Betah',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: _navyDark,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Perancang & Pengembang Utama',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KARTU 5: TIM PENDUKUNG
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16.0),
                decoration: _cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.groups_rounded,
                          size: 19,
                          color: _brightBlue,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tim Pendukung',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildTeamMemberRow(
                      name: 'Chersy Moningka',
                      role: 'Pendukung Pengembangan',
                    ),
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    _buildTeamMemberRow(
                      name: 'Eirene Sumeke',
                      role: 'Pendukung Pengembangan',
                    ),
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    _buildTeamMemberRow(
                      name: 'Christian Rambing',
                      role: 'Pendukung Pengembangan',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // FOOTER HAK CIPTA SERAGAM
              ProfileSharedWidgets.buildCopyrightFooter(),
            ],
          ),
        ),
      ),
    );
  }
}
