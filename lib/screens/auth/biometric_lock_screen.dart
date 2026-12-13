import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../services/biometric_service.dart';
import '../../services/fcm_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/responsive_container.dart';

/// Gerbang kunci biometrik opsional (Sidik Jari / Face ID / PIN perangkat)
/// sebelum menampilkan dashboard sesuai peran pengguna.
class BiometricLockScreen extends StatefulWidget {
  final Widget child;

  const BiometricLockScreen({super.key, required this.child});

  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen>
    with WidgetsBindingObserver {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Duration _relockGracePeriod = Duration(seconds: 20);

  bool _isAuthenticated = false;
  bool _isChecking = true;
  bool _isAuthenticating = false;
  DateTime? _pausedAt;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkBiometric();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (_isAuthenticated && !_isAuthenticating) {
        _pausedAt = DateTime.now();
      }
    } else if (state == AppLifecycleState.resumed) {
      final DateTime? pausedAt = _pausedAt;
      _pausedAt = null;
      if (pausedAt != null &&
          _isAuthenticated &&
          !_isAuthenticating &&
          DateTime.now().difference(pausedAt) >= _relockGracePeriod) {
        _relockIfEnabled();
      }
    }
  }

  Future<void> _relockIfEnabled() async {
    final bool available = await BiometricService.isBiometricAvailable();
    final bool enabled =
        available ? await BiometricService.isBiometricEnabled() : false;
    if (!enabled || !mounted) return;
    setState(() {
      _isAuthenticated = false;
      _statusMessage = null;
    });
    await _authenticate();
  }

  Future<void> _checkBiometric() async {
    final bool available = await BiometricService.isBiometricAvailable();
    final bool enabled =
        available ? await BiometricService.isBiometricEnabled() : false;

    if (!enabled) {
      if (mounted) {
        setState(() {
          _isAuthenticated = true;
          _isChecking = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isChecking = false;
      });
    }

    await _authenticate();
  }

  Future<void> _authenticate() async {
    if (_isAuthenticating) return;
    setState(() {
      _isAuthenticating = true;
      _statusMessage = null;
    });

    final bool success = await BiometricService.authenticate(
      reason: 'Gunakan Sidik Jari atau Face ID untuk membuka aplikasi VELORA',
    );
    if (!mounted) return;

    setState(() {
      _isAuthenticating = false;
      if (success) {
        _isAuthenticated = true;
      } else {
        _statusMessage =
            'Verifikasi biometrik dibatalkan atau gagal. Ketuk "Buka Kunci" untuk mencoba lagi.';
      }
    });
  }

  Future<void> _logout() async {
    NotificationService.stopListening();
    await FcmService.clearOnLogout(
      uid: FirebaseAuth.instance.currentUser?.uid,
    );
    NotificationService.scaffoldMessengerKey.currentState?.clearSnackBars();
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: _navyPrimary),
        ),
      );
    }

    if (_isAuthenticated) {
      return widget.child;
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 420,
          alignment: Alignment.center,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF3FB),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFDCE5F2)),
                    ),
                    child: const Icon(
                      Icons.fingerprint_rounded,
                      size: 46,
                      color: _navyPrimary,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Aplikasi Terkunci',
                    textAlign: TextAlign.center,
                    style: AppTypography.pageTitle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppTypography.inkHeading,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Gunakan Sidik Jari, Face ID, atau kunci perangkat untuk membuka akses VELORA.',
                    textAlign: TextAlign.center,
                    style: AppTypography.body(
                      fontSize: 13.5,
                      color: AppTypography.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Text(
                        _statusMessage!,
                        textAlign: TextAlign.center,
                        style: AppTypography.supporting(
                          fontSize: 12.5,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _navyPrimary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isAuthenticating ? null : _authenticate,
                      icon: _isAuthenticating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.lock_open_rounded, size: 19),
                      label: Text(
                        _isAuthenticating ? 'Memverifikasi...' : 'Buka Kunci',
                        style: AppTypography.button(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _isAuthenticating ? null : _logout,
                    child: Text(
                      'Keluar Akun',
                      style: AppTypography.subtitle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
