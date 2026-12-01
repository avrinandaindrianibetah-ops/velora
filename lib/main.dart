import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChrome;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_typography.dart';
import 'firebase_options.dart';
import 'screens/shared/login_screen.dart';
import 'screens/shared/splash_screen.dart';
import 'screens/student/dashboard_screen.dart';
import 'screens/teacher/teacher_dashboard_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'data/repositories/data_migration_service.dart';
import 'services/notification_service.dart';
import 'services/device_binding_service.dart';
import 'widgets/common/responsive_container.dart';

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
  if (!kIsWeb) {
    SystemChrome.setSystemUIOverlayStyle(AppTypography.navyStatusBarOverlay);
  }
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
  if (!kIsWeb) {
    try {
      await NotificationService.initialize();
    } catch (_) {}
  }
  runApp(const VeloraApp());
}

class VeloraApp extends StatelessWidget {
  const VeloraApp({super.key});

  /// Resolusi awal sesi Firebase Auth & dokumen peran pengguna secara paralel
  /// bersama animasi [VeloraSplashScreen] agar transisi menuju Login atau
  /// Dashboard berlangsung langsung tanpa kedipan loading tambahan.
  static Future<Widget> _resolveInitialDestination() async {
    User? initialUser = FirebaseAuth.instance.currentUser;
    try {
      initialUser = await FirebaseAuth.instance
          .authStateChanges()
          .first
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      initialUser = FirebaseAuth.instance.currentUser;
    }

    DocumentSnapshot<Map<String, dynamic>>? initialUserDoc;
    if (initialUser != null) {
      try {
        initialUserDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(initialUser.uid)
            .get()
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }

    return AuthGate(
      initialUser: initialUser,
      initialUserDoc: initialUserDoc,
      hasResolvedInitialAuth: true,
    );
  }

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
      theme: AppTypography.buildTheme(),
      home: const VeloraSplashScreen(
        resolveNextScreen: _resolveInitialDestination,
        minimumDisplayDuration: Duration(milliseconds: 1100),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  final User? initialUser;
  final DocumentSnapshot<Map<String, dynamic>>? initialUserDoc;
  final bool hasResolvedInitialAuth;

  const AuthGate({
    super.key,
    this.initialUser,
    this.initialUserDoc,
    this.hasResolvedInitialAuth = false,
  });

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
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      initialData: initialUser,
      builder: (context, authSnapshot) {
        if (!hasResolvedInitialAuth &&
            authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFF081636),
            body: Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          );
        }

        final User? currentUser = authSnapshot.data;
        if (currentUser == null) {
          NotificationService.stopListening();
          return const LoginScreen(key: ValueKey<String>('login_screen'));
        }

        final DocumentSnapshot<Map<String, dynamic>>? seedUserDoc =
            (initialUserDoc != null && initialUserDoc!.id == currentUser.uid)
                ? initialUserDoc
                : null;

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .snapshots(),
          initialData: seedUserDoc,
          builder: (context, userSnapshot) {
            if (userSnapshot.connectionState == ConnectionState.waiting &&
                !userSnapshot.hasData) {
              return const Scaffold(
                backgroundColor: AppColors.background,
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

            // Blokir & keluarkan otomatis sesi role `siswa` di browser (Web)
            if (kIsWeb && role == 'siswa') {
              return _RevokedAccountSignOutGate(
                key: ValueKey<String>('web_siswa_blocked_${currentUser.uid}'),
                message:
                    'Akun Siswa tidak dapat diakses melalui browser. Silakan masuk menggunakan aplikasi mobile VELORA di ponsel Anda.',
              );
            }

            // Jalankan penyelarasan data Kurikulum Merdeka, jadwal Senin–Jumat, & pembersihan akun uji coba
            DataMigrationService.runOnceIfNeeded().catchError((_) {});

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
          style: AppTypography.subtitle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Colors.white,
            height: 1.4,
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
                    Text(
                      'Akses Khusus Perangkat Seluler',
                      textAlign: TextAlign.center,
                      style: AppTypography.sectionTitle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Akun Siswa hanya dapat digunakan melalui aplikasi seluler (Android atau iPhone) untuk validasi GPS dan kamera presensi.',
                      textAlign: TextAlign.center,
                      style: AppTypography.body(
                        fontSize: 13.5,
                        color: AppTypography.inkSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _signOutSafely,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: Text(
                          'Kembali ke Halaman Login',
                          style: AppTypography.button(color: Colors.white),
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