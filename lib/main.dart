import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'core/theme/app_colors.dart';
import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/teacher_dashboard_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'services/notification_service.dart';
import 'services/data_migration_service.dart';
import 'services/device_binding_service.dart';
import 'widgets/responsive_container.dart';

class _VeloraScrollBehavior extends MaterialScrollBehavior {
  const _VeloraScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (Firebase.apps.isEmpty) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await Firebase.initializeApp();
      } else {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    }
  } catch (_) {
    // Mencegah error [core/duplicate-app] jika sudah diinisialisasi oleh native Android
  }
  await NotificationService.initialize();
  runApp(const VeloraApp());
}

class VeloraApp extends StatelessWidget {
  const VeloraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VELORA',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _VeloraScrollBehavior(),
      scaffoldMessengerKey: NotificationService.scaffoldMessengerKey,
      builder: (context, child) {
        return MediaQuery.withClampedTextScaling(
          minScaleFactor: 0.85,
          maxScaleFactor: 1.2,
          child: child ?? const SizedBox.shrink(),
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          primary: AppColors.primary,
          secondary: AppColors.secondary,
        ),
        fontFamily: 'Poppins',
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, AppColors.buttonHeight),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppColors.borderRadius),
            ),
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  String _detectFallbackRole(String email) {
    final String lower = email.toLowerCase();
    if (lower.contains('admin')) {
      return 'admin';
    }
    if (lower.contains('operator')) {
      return 'operator';
    }
    if (lower.contains('guru') ||
        lower.contains('dosen') ||
        lower.contains('nip')) {
      return 'guru';
    }
    return 'siswa';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        final User? currentUser = authSnapshot.data;
        if (currentUser == null) {
          NotificationService.stopListening();
          return const LoginScreen(key: ValueKey<String>('login_screen'));
        }

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .snapshots(),
          builder: (context, userSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              );
            }

            // Jika dokumen pengguna sudah dihapus dari Firestore, langsung keluarkan akun
            if (!userSnapshot.hasError &&
                (!userSnapshot.hasData || !userSnapshot.data!.exists)) {
              return _RevokedAccountSignOutGate(
                key: ValueKey<String>('revoked_${currentUser.uid}'),
                message:
                    'Akun ini telah dihapus atau dinonaktifkan oleh Administrator.',
              );
            }

            String role = _detectFallbackRole(currentUser.email ?? '');

            if (userSnapshot.hasData && userSnapshot.data!.exists) {
              final Map<String, dynamic>? rawData = userSnapshot.data!.data();
              if (rawData != null) {
                final String accountStatus =
                    (rawData['status_akun'] ?? rawData['status'] ?? 'Aktif')
                        .toString()
                        .toLowerCase()
                        .trim();
                if (accountStatus == 'nonaktif' || accountStatus == 'lulus') {
                  return _RevokedAccountSignOutGate(
                    key: ValueKey<String>('disabled_${currentUser.uid}'),
                    message:
                        'Akun ini telah dihapus atau dinonaktifkan oleh Administrator.',
                  );
                }

                final String dbRole =
                    (rawData['role'] ?? '').toString().toLowerCase().trim();
                if (dbRole == 'admin' ||
                    dbRole == 'guru' ||
                    dbRole == 'operator' ||
                    dbRole == 'siswa') {
                  role = dbRole;
                }
              }
            }

            // Jalankan penyelarasan data Kurikulum Merdeka, jadwal Senin–Jumat, & pembersihan akun uji coba
            DataMigrationService.runOnceIfNeeded();

            if (role == 'admin' || role == 'operator') {
              return AdminDashboardScreen(
                key: ValueKey<String>('admin_${currentUser.uid}'),
              );
            }
            if (role == 'guru') {
              return TeacherDashboardScreen(
                key: ValueKey<String>('guru_${currentUser.uid}'),
              );
            }
            if (!DeviceBindingService.isMobilePlatform) {
              return _StudentMobileOnlyScreen(
                key: ValueKey<String>('siswa_blocked_${currentUser.uid}'),
              );
            }
            return DashboardScreen(
              key: ValueKey<String>('siswa_${currentUser.uid}'),
            );
          },
        );
      },
    );
  }
}

class _RevokedAccountSignOutGate extends StatefulWidget {
  final String message;

  const _RevokedAccountSignOutGate({
    super.key,
    required this.message,
  });

  @override
  State<_RevokedAccountSignOutGate> createState() =>
      _RevokedAccountSignOutGateState();
}

class _RevokedAccountSignOutGateState
    extends State<_RevokedAccountSignOutGate> {
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _forceSignOut();
    });
  }

  Future<void> _forceSignOut() async {
    if (_triggered) return;
    _triggered = true;
    NotificationService.stopListening();
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    final ScaffoldMessengerState? messenger =
        NotificationService.scaffoldMessengerKey.currentState;
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        backgroundColor: const Color(0xFFDC2626),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Text(
          widget.message,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );
  }
}

class _StudentMobileOnlyScreen extends StatelessWidget {
  const _StudentMobileOnlyScreen({super.key});

  Future<void> _signOutSafely() async {
    NotificationService.stopListening();
    NotificationService.scaffoldMessengerKey.currentState?.clearSnackBars();
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 460,
          alignment: Alignment.center,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.smartphone_rounded,
                        size: 36,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Akses Khusus Perangkat Seluler',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B2454),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Akun Siswa hanya dapat digunakan melalui aplikasi seluler (Android atau iPhone) untuk validasi GPS dan kamera presensi.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF475569),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _signOutSafely,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text(
                          'Kembali ke Halaman Login',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}