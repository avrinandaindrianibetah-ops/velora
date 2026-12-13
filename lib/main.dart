import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChrome;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_typography.dart';
import 'firebase_options.dart';
import 'screens/shared/login_screen.dart';
import 'screens/shared/splash_screen.dart';
import 'screens/student/dashboard_screen.dart';
import 'screens/teacher/teacher_dashboard_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/executive_dashboard_screen.dart';
import 'screens/parent/parent_dashboard_screen.dart';
import 'screens/auth/biometric_lock_screen.dart';
import 'data/repositories/data_migration_service.dart';
import 'services/fcm_service.dart';
import 'services/notification_service.dart';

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
      FirebaseMessaging.onBackgroundMessage(veloraFcmBackgroundHandler);
    } catch (_) {}
    try {
      await NotificationService.initialize();
    } catch (_) {}
    try {
      await FcmService.initialize();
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
      home: (kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          ? const _AndroidWebWarningScreen()
          : const VeloraSplashScreen(
              resolveNextScreen: _resolveInitialDestination,
              minimumDisplayDuration: Duration(milliseconds: 1100),
            ),
    );
  }
}

class _AndroidWebWarningScreen extends StatelessWidget {
  const _AndroidWebWarningScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 64,
                color: AppColors.warning,
              ),
              const SizedBox(height: 20),
              Text(
                'Peringatan',
                style: AppTypography.pageTitle(
                  fontSize: 22,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Anda mengakses aplikasi via browser di perangkat Android. '
                'Untuk pengalaman terbaik dan performa yang lebih stabil, sangat disarankan untuk mengunduh dan menginstal aplikasi native Velora.\n\n'
                'Akses melalui browser ini dikhususkan bagi pengguna iOS.',
                textAlign: TextAlign.center,
                style: AppTypography.body(
                  fontSize: 14.5,
                  color: AppTypography.inkSecondary,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => const VeloraSplashScreen(
                        resolveNextScreen: VeloraApp._resolveInitialDestination,
                        minimumDisplayDuration: Duration(milliseconds: 1100),
                      ),
                    ),
                  );
                },
                child: Text(
                  'Lanjutkan ke Browser',
                  style: AppTypography.button(
                    fontSize: 14.5,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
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
    if (lower.contains('wakasek')) {
      return 'wakasek';
    }
    if (lower.contains('kepsek')) {
      return 'kepsek';
    }
    if (lower.contains('ortu') || lower.contains('wali')) {
      return 'ortu';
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
    return ValueListenableBuilder<bool>(
      valueListenable: LoginScreen.isVerifyingLogin,
      builder: (context, bool isVerifyingLogin, _) {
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
            // Tahan transisi ke Dashboard selama LoginScreen masih memverifikasi
            // status akun & penguncian perangkat agar dialog penolakan tidak ter-unmount.
            if (currentUser == null || isVerifyingLogin) {
              if (currentUser == null) {
                NotificationService.stopListening();
              }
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
            String? userKelas;
            String? linkedChildUid;

            if (userSnapshot.hasData && userSnapshot.data!.exists) {
              final Map<String, dynamic>? rawData = userSnapshot.data!.data();
              if (rawData != null) {
                final String accountStatus =
                    (rawData['status_akun'] ?? rawData['status'] ?? 'Aktif')
                        .toString()
                        .toLowerCase()
                        .trim();
                final String academicStatus =
                    (rawData['status_akademik'] ?? '')
                        .toString()
                        .toLowerCase()
                        .trim();
                if (accountStatus == 'nonaktif' ||
                    accountStatus == 'lulus' ||
                    academicStatus == 'lulus') {
                  return _RevokedAccountSignOutGate(
                    key: ValueKey<String>('disabled_${currentUser.uid}'),
                    message:
                        'Akun ini berstatus Nonaktif atau Lulus dan tidak lagi aktif di sistem.',
                  );
                }

                final String dbRole =
                    (rawData['role'] ?? '').toString().toLowerCase().trim();
                if (dbRole == 'admin' ||
                    dbRole == 'guru' ||
                    dbRole == 'operator' ||
                    dbRole == 'siswa' ||
                    dbRole == 'ortu' ||
                    dbRole == 'kepsek' ||
                    dbRole == 'wakasek') {
                  role = dbRole;
                }
                userKelas = (rawData['kelas'] ?? '').toString().trim();
                linkedChildUid =
                    (rawData['child_uid'] ?? rawData['siswa_id'] ?? '')
                        .toString()
                        .trim();
              }
            }

            // Sinkronisasi token & topik push FCM (non-blocking, terdeduplikasi)
            FcmService.syncUserRegistration(
              uid: currentUser.uid,
              role: role,
              kelas: userKelas,
              childUid: linkedChildUid,
            ).catchError((_) {});

            // Siswa, Guru, dan Admin diizinkan penuh pada Android APK maupun Chrome Web (Mobile & Desktop)

            // Jalankan penyelarasan data Kurikulum Merdeka & jadwal khusus untuk peran Admin/Operator
            if (role == 'admin' || role == 'operator') {
              DataMigrationService.runOnceIfNeeded().catchError((_) {});
            }

            if (role == 'admin' || role == 'operator') {
              return BiometricLockScreen(
                child: AdminDashboardScreen(
                  key: ValueKey<String>('admin_${currentUser.uid}'),
                ),
              );
            }
            if (role == 'guru') {
              return BiometricLockScreen(
                child: TeacherDashboardScreen(
                  key: ValueKey<String>('guru_${currentUser.uid}'),
                ),
              );
            }
            if (role == 'kepsek' || role == 'wakasek') {
              return BiometricLockScreen(
                child: ExecutiveDashboardScreen(
                  key: ValueKey<String>('kepsek_${currentUser.uid}'),
                  standaloneMode: true,
                ),
              );
            }
            if (role == 'ortu') {
              return BiometricLockScreen(
                child: ParentDashboardScreen(
                  key: ValueKey<String>('ortu_${currentUser.uid}'),
                ),
              );
            }
            return BiometricLockScreen(
              child: DashboardScreen(
                key: ValueKey<String>('siswa_${currentUser.uid}'),
              ),
            );
          },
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
    await FcmService.clearOnLogout(
      uid: FirebaseAuth.instance.currentUser?.uid,
    );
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
