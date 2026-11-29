import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/responsive_container.dart';
import '../../services/notification_service.dart';
import 'about_velora_screen.dart';
import 'change_password_screen.dart';
import 'help_guide_screen.dart';
import '../student/report_issue_screen.dart';

class SettingsMenuScreen extends StatelessWidget {
  final String role;
  final String? uid;
  final String? nama;
  final String? idNumber;
  final String? extraInfo;

  const SettingsMenuScreen({
    super.key,
    required this.role,
    this.uid,
    this.nama,
    this.idNumber,
    this.extraInfo,
  });

  String get _normalizedRole {
    final String r = role.toLowerCase().trim();
    if (r == 'admin' || r == 'operator') return 'admin';
    if (r == 'guru') return 'guru';
    return 'siswa';
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final String roleLabel = _normalizedRole == 'admin'
        ? 'Administrator VELORA'
        : _normalizedRole == 'guru'
            ? 'Guru VELORA'
            : 'VELORA';

    final NavigatorState rootNavigator = Navigator.of(
      context,
      rootNavigator: true,
    );

    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.logout_rounded,
              color: ProfileSharedWidgets.dangerRed,
              size: 22,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Konfirmasi Keluar',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: ProfileSharedWidgets.navyDark,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Apakah Anda yakin ingin keluar dari akun $roleLabel?',
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF334155),
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ProfileSharedWidgets.dangerRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(110, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Ya, Keluar',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // 1. Hentikan listener notifikasi aktif sebelum keluar
    NotificationService.stopListening();

    // 2. Bersihkan SnackBar melalui GlobalKey aplikasi (tidak menyentuh context halaman)
    NotificationService.scaffoldMessengerKey.currentState?.clearSnackBars();

    // 3. Tutup seluruh halaman pushed kembali ke root AuthGate SEBELUM signOut()
    //    agar StreamBuilder auth di AuthGate tidak membongkar tree di bawah route aktif
    if (rootNavigator.mounted) {
      rootNavigator.popUntil((route) => route.isFirst);
    }

    // 4. Beri waktu 1 frame agar animasi dialog & pop route melepas semua InheritedWidget dependent
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // 5. Keluar dari FirebaseAuth -> AuthGate otomatis menampilkan LoginScreen
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final String activeRole = _normalizedRole;

    return Scaffold(
      backgroundColor: ProfileSharedWidgets.bgSoft,
      appBar: AppBar(
        backgroundColor: ProfileSharedWidgets.navyDark,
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
          'Menu',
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
            // KARTU 1: AKUN & KEAMANAN
            ProfileSharedWidgets.buildSettingsSectionCard(
              headerIcon: Icons.shield_outlined,
              headerTitle: 'Akun & Keamanan',
              items: [
                ProfileSharedWidgets.buildSettingsMenuRow(
                  icon: Icons.lock_outline_rounded,
                  title: 'Ubah Kata Sandi',
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ChangePasswordScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),

            // KARTU 2: BANTUAN & INFORMASI
            ProfileSharedWidgets.buildSettingsSectionCard(
              headerIcon: Icons.help_outline_rounded,
              headerTitle: 'Bantuan & Informasi',
              items: [
                if (activeRole == 'guru' || activeRole == 'siswa')
                  ProfileSharedWidgets.buildSettingsMenuRow(
                    icon: Icons.report_problem_outlined,
                    title: 'Lapor Kendala',
                    onTap: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ReportIssueScreen(
                            role: activeRole,
                            uid: uid,
                            nama: nama,
                            idNumber: idNumber,
                            extraInfo: extraInfo,
                          ),
                        ),
                      );
                    },
                  ),
                ProfileSharedWidgets.buildSettingsMenuRow(
                  icon: Icons.menu_book_outlined,
                  title: 'Panduan Penggunaan',
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => HelpGuideScreen(role: activeRole),
                      ),
                    );
                  },
                ),
                ProfileSharedWidgets.buildSettingsMenuRow(
                  icon: Icons.info_outline_rounded,
                  title: 'Tentang VELORA',
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AboutVeloraScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),

            // TOMBOL KELUAR AKUN
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFF5F5),
                  foregroundColor: ProfileSharedWidgets.dangerRed,
                  minimumSize: const Size(0, 48),
                  side: const BorderSide(
                    color: Color(0xFFFCA5A5),
                    width: 1.4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => _confirmLogout(context),
                icon: const Icon(
                  Icons.logout_rounded,
                  size: 20,
                  color: ProfileSharedWidgets.dangerRed,
                ),
                label: const Text(
                  'Keluar Akun',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: ProfileSharedWidgets.dangerRed,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
        ),
      ),
    );
  }
}
