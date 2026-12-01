import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_typography.dart';
import '../../data/repositories/data_migration_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/device_binding_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/responsive_container.dart';

class _LoginAccessResult {
  final bool allowed;
  final String? blockedTitle;
  final String? blockedMessage;
  final IconData blockedIcon;
  final bool showAsSnackBar;

  const _LoginAccessResult.allow()
      : allowed = true,
        blockedTitle = null,
        blockedMessage = null,
        blockedIcon = Icons.check_circle_outline,
        showAsSnackBar = false;

  const _LoginAccessResult.block({
    required String title,
    required String message,
    this.blockedIcon = Icons.phonelink_lock,
    this.showAsSnackBar = false,
  })  : allowed = false,
        blockedTitle = title,
        blockedMessage = message;
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const String _prefRememberMeKey = 'remember_me';
  static const String _prefRememberedEmailKey = 'remembered_email';

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocusNode = FocusNode();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _rememberMe = false;

  static const Color navyBlue = Color(0xFF0B2454);
  static const Color brightBlue = Color(0xFF1769D2);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color dangerRed = Color(0xFFDC2626);

  @override
  void initState() {
    super.initState();
    _loadRememberedEmail();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadRememberedEmail() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 3));
      final bool remember = prefs.getBool(_prefRememberMeKey) ?? false;
      final String savedEmail =
          (prefs.getString(_prefRememberedEmailKey) ?? '').trim();
      if (!mounted) return;
      if (remember && savedEmail.isNotEmpty) {
        setState(() {
          _rememberMe = true;
          _emailController.text = savedEmail;
        });
      }
    } catch (_) {
      // Abaikan kegagalan baca preferensi agar halaman login tetap terbuka normal
    }
  }

  Future<void> _persistRememberMePreference(String emailInput) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 3));
      if (_rememberMe && emailInput.trim().isNotEmpty) {
        await prefs.setBool(_prefRememberMeKey, true);
        await prefs.setString(_prefRememberedEmailKey, emailInput.trim());
      } else {
        await prefs.setBool(_prefRememberMeKey, false);
        await prefs.remove(_prefRememberedEmailKey);
      }
    } catch (_) {
      // Jangan menghambat alur login jika penyimpanan lokal gagal sesaat
    }
  }

  String _detectFallbackRole(String identifier) {
    final String lower = identifier.toLowerCase();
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

  static const String _studentWebBlockedMessage =
      'Akun Siswa tidak dapat diakses melalui browser. Silakan masuk menggunakan aplikasi mobile VELORA di ponsel Anda.';

  /// Memverifikasi role, larangan akses Web bagi siswa, status akun, serta penguncian perangkat khusus siswa.
  Future<_LoginAccessResult> _verifyRoleAndHardwareBinding(
    User user,
    String identifier,
  ) async {
    try {
      final DocumentReference<Map<String, dynamic>> userRef =
          FirebaseFirestore.instance.collection('users').doc(user.uid);
      final DocumentSnapshot<Map<String, dynamic>> doc = await userRef
          .get(const GetOptions(source: Source.serverAndCache))
          .timeout(const Duration(seconds: 6));

      final Map<String, dynamic>? rawData = doc.data();

      // Tolak masuk jika dokumen pengguna sudah dihapus permanen oleh Administrator
      if (!doc.exists || rawData == null) {
        return const _LoginAccessResult.block(
          title: 'Akses Akun Ditolak',
          message:
              'Akun ini telah dihapus atau dinonaktifkan oleh Administrator.',
          blockedIcon: Icons.person_off_rounded,
        );
      }

      String role = _detectFallbackRole(identifier);
      final String dbRole =
          (rawData['role'] ?? '').toString().toLowerCase().trim();
      if (dbRole.isNotEmpty) {
        role = dbRole;
      }

      final String accountStatus =
          (rawData['status_akun'] ?? rawData['status'] ?? 'Aktif')
              .toString()
              .toLowerCase()
              .trim();
      if (accountStatus == 'nonaktif') {
        return const _LoginAccessResult.block(
          title: 'Akses Akun Ditolak',
          message:
              'Akun ini telah dihapus atau dinonaktifkan oleh Administrator.',
          blockedIcon: Icons.block_rounded,
        );
      }

      // Blokir akses role `siswa` di browser (Web)
      if (kIsWeb && role == 'siswa') {
        return const _LoginAccessResult.block(
          title: 'Akses Browser Ditolak',
          message: _studentWebBlockedMessage,
          blockedIcon: Icons.smartphone_rounded,
          showAsSnackBar: true,
        );
      }

      // Role Admin, Guru & Operator: lewati sepenuhnya DeviceBindingService (bebas multi-perangkat Mobile & Web)
      if (!DeviceBindingService.shouldEnforceForRole(role)) {
        return const _LoginAccessResult.allow();
      }

      // Role Siswa (non-Web): hanya diizinkan melalui aplikasi mobile (Android atau iOS)
      if (!DeviceBindingService.isMobilePlatform) {
        return const _LoginAccessResult.block(
          title: 'Perangkat Tidak Didukung',
          message:
              'Akun Siswa hanya dapat digunakan melalui aplikasi seluler (Android atau iPhone) untuk validasi GPS dan kamera presensi.',
          blockedIcon: Icons.smartphone_rounded,
        );
      }

      // Cek status akun siswa: tolak jika berstatus Lulus
      if (accountStatus == 'lulus') {
        return const _LoginAccessResult.block(
          title: 'Akses Akun Ditolak',
          message:
              'Akun Anda berstatus Lulus/Nonaktif dan tidak dapat mengakses aplikasi. Hubungi Admin jika ini kesalahan.',
          blockedIcon: Icons.block_rounded,
        );
      }

      final SecuritySettings securitySettings =
          await SecuritySettingsService.fetchSettings();

      // Jika penguncian perangkat siswa dinonaktifkan oleh Admin, lewati validasi batas perangkat
      if (!securitySettings.deviceBindingEnabled) {
        await userRef.set({
          'last_login': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        return const _LoginAccessResult.allow();
      }

      // Ekstrak info perangkat HANYA untuk role `siswa` di perangkat seluler
      CurrentDeviceInfo currentDevice;
      try {
        currentDevice = await DeviceBindingService.extractCurrentDeviceInfo()
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        currentDevice = CurrentDeviceInfo(
          deviceId:
              'VELORA-FALLBACK-${DateTime.now().millisecondsSinceEpoch}',
          deviceName: 'Perangkat Terdaftar',
        );
      }

      // Role Siswa: Validasi batas perangkat dinamis dari settings/security (maksimal 2 perangkat)
      final int maxAllowedDevices = securitySettings.maxStudentDevices;
      final List<RegisteredDevice> existingDevices =
          DeviceBindingService.parseStudentDevices(rawData);
      final int existingIndex = existingDevices.indexWhere(
        (d) => d.deviceId == currentDevice.deviceId,
      );

      if (existingIndex != -1) {
        // Perangkat sudah terdaftar: tetap izinkan masuk (aman meski batas diturunkan)
        final RegisteredDevice matched = existingDevices[existingIndex];
        final bool shouldUpgradeName =
            matched.deviceName == 'Ponsel Android' ||
                matched.deviceName == 'Perangkat iOS Siswa' ||
                matched.deviceName == 'Perangkat Terdaftar';
        existingDevices[existingIndex] = matched.copyWith(
          deviceName: shouldUpgradeName
              ? currentDevice.deviceName
              : matched.deviceName,
          lastActive: Timestamp.now(),
        );
        await userRef.set(
          DeviceBindingService.buildFirestorePayload(
            existingDevices,
            updateLastLogin: true,
          ),
          SetOptions(merge: true),
        );
        return const _LoginAccessResult.allow();
      }

      if (existingDevices.length < maxAllowedDevices) {
        // Perangkat belum terdaftar dan kuota masih tersedia: tambahkan otomatis
        existingDevices.add(
          RegisteredDevice(
            deviceId: currentDevice.deviceId,
            deviceName: currentDevice.deviceName,
            lastActive: Timestamp.now(),
          ),
        );
        await userRef.set(
          DeviceBindingService.buildFirestorePayload(
            existingDevices,
            updateLastLogin: true,
          ),
          SetOptions(merge: true),
        );
        return const _LoginAccessResult.allow();
      }

      // Kuota perangkat sudah >= maxAllowedDevices: tolak masuk dan catat ke audit_trail
      await FirebaseFirestore.instance.collection('audit_trail').add({
        'uid': user.uid,
        'identifier': identifier,
        'jenis_pelanggaran':
            'Percobaan Masuk Melebihi Batas $maxAllowedDevices Perangkat (Titip Presensi)',
        'uuid_terdaftar': existingDevices.map((d) => d.deviceId).join(', '),
        'perangkat_terdaftar': existingDevices.map((d) => d.deviceId).toList(),
        'uuid_percobaan': currentDevice.deviceId,
        'nama_perangkat_percobaan': currentDevice.deviceName,
        'waktu': FieldValue.serverTimestamp(),
      });
      return _LoginAccessResult.block(
        title: 'Akses Perangkat Ditolak',
        message:
            'Batas maksimal $maxAllowedDevices perangkat untuk akun ini telah tercapai. Hubungi Admin untuk melepas salah satu perangkat.',
        blockedIcon: Icons.phonelink_lock,
      );
    } catch (e, st) {
      debugPrint('LOGIN VERIFY ERROR: $e\n$st');
      if (kIsWeb && _detectFallbackRole(identifier) == 'siswa') {
        return const _LoginAccessResult.block(
          title: 'Akses Browser Ditolak',
          message: _studentWebBlockedMessage,
          blockedIcon: Icons.smartphone_rounded,
          showAsSnackBar: true,
        );
      }
      return const _LoginAccessResult.allow();
    }
  }

  Future<void> _showAccessBlockedDialog({
    required String title,
    required String message,
    required IconData icon,
  }) async {
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(icon, color: dangerRed, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: dangerRed,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            message,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF334155),
              height: 1.4,
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: navyBlue,
                minimumSize: const Size(100, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(
                'MENGERTI',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openForgotPasswordDialog() async {
    FocusScope.of(context).unfocus();
    final bool? sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ForgotPasswordDialog(
        initialEmail: _emailController.text.trim(),
      ),
    );

    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          backgroundColor: greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Tautan atur ulang kata sandi telah dikirim ke email Anda. Periksa kotak masuk atau folder spam. Jika terkendala, hubungi Administrator sekolah.',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ),
      );
    }
  }

  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus();

    final String inputUser = _emailController.text.trim();
    final String password = _passwordController.text.trim();

    if (inputUser.isEmpty || password.isEmpty) {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text('Email dan kata sandi tidak boleh kosong.'),
          backgroundColor: dangerRed,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final String emailToAuth = inputUser.contains('@')
          ? inputUser
          : '$inputUser@velora.sman2tondano.sch.id';

      final UserCredential credential =
          await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailToAuth,
        password: password,
      );

      final User? loggedInUser = credential.user;
      if (loggedInUser != null) {
        final _LoginAccessResult accessResult =
            await _verifyRoleAndHardwareBinding(
          loggedInUser,
          inputUser,
        );

        if (!accessResult.allowed) {
          try {
            NotificationService.stopListening();
          } catch (_) {}
          await FirebaseAuth.instance.signOut();

          if (accessResult.showAsSnackBar) {
            final ScaffoldMessengerState? messenger =
                NotificationService.scaffoldMessengerKey.currentState ??
                    (mounted ? ScaffoldMessenger.of(context) : null);
            messenger?.clearSnackBars();
            messenger?.showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 6),
                backgroundColor: dangerRed,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                content: Text(
                  accessResult.blockedMessage ?? _studentWebBlockedMessage,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            );
            if (mounted) {
              setState(() {
                _isLoading = false;
              });
            }
            return;
          }

          if (!mounted) return;
          HapticFeedback.heavyImpact();
          setState(() {
            _isLoading = false;
          });
          await _showAccessBlockedDialog(
            title: accessResult.blockedTitle ?? 'Akses Ditolak',
            message: accessResult.blockedMessage ??
                'Akun tidak dapat mengakses aplikasi.',
            icon: accessResult.blockedIcon,
          );
          return;
        }

        // Login berhasil & terverifikasi: simpan atau bersihkan email (tanpa menyimpan kata sandi)
        await _persistRememberMePreference(inputUser);

        // Lewati inisialisasi notifikasi native di Web agar login Admin/Guru di browser tidak gagal
        if (!kIsWeb) {
          try {
            await NotificationService.initialize();
          } catch (e, st) {
            debugPrint('LOGIN ERROR: $e\n$st');
          }
        }

        try {
          await DataMigrationService.runOnceIfNeeded();
        } catch (e, st) {
          debugPrint('LOGIN ERROR: $e\n$st');
        }
      }
    } on FirebaseAuthException catch (e, st) {
      debugPrint('LOGIN ERROR: $e\n$st');
      if (!mounted) return;
      HapticFeedback.heavyImpact();

      String errorMessage = 'Gagal masuk ke akun. Silakan coba lagi.';
      if (e.code == 'user-not-found' ||
          e.code == 'invalid-credential' ||
          e.code == 'wrong-password') {
        errorMessage = 'Email atau kata sandi tidak sesuai.';
      } else if (e.code == 'invalid-email') {
        errorMessage = 'Format alamat email tidak valid.';
      } else if (e.code == 'user-disabled') {
        errorMessage =
            'Akun ini sedang dinonaktifkan. Hubungi Admin sekolah.';
      } else if (e.code == 'too-many-requests') {
        errorMessage =
            'Terlalu banyak percobaan masuk. Silakan coba beberapa saat lagi.';
      } else if (e.code == 'network-request-failed') {
        errorMessage = 'Koneksi internet terputus, silakan coba lagi.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(errorMessage),
          backgroundColor: dangerRed,
        ),
      );
    } catch (e, st) {
      debugPrint('LOGIN ERROR: $e\n$st');
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Terjadi kendala saat masuk. Periksa koneksi internet lalu coba lagi.',
          ),
          backgroundColor: dangerRed,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Logo VELORA murni transparan tanpa wadah/kotak putih
  Widget _buildAppLogo() {
    return Image.asset(
      'assets/app_logo.png',
      width: 92,
      height: 92,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return SizedBox(
          width: 92,
          height: 92,
          child: Center(
            child: Text(
              'V',
              style: AppTypography.pageTitle(
                fontSize: 48,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildInputPrefix(IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(left: 14, right: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFF0B1F4B), size: 20),
          const SizedBox(width: 10),
          Container(
            width: 1,
            height: 20,
            color: const Color(0xFFCBD5E1),
          ),
        ],
      ),
    );
  }

  InputDecoration _buildGlassInputDecoration({
    required String labelText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: labelText,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      labelStyle: AppTypography.subtitle(
        color: AppTypography.inkMuted,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      floatingLabelStyle: AppTypography.primaryInfo(
        color: brightBlue,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      prefixIcon: _buildInputPrefix(prefixIcon),
      prefixIconConstraints: const BoxConstraints(
        minWidth: 54,
        minHeight: 48,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: brightBlue, width: 1.7),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF061329),
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // LAPISAN 1: Foto Gerbang Sekolah dengan Blur Lembut (sigma 3.5)
            Positioned.fill(
              child: ClipRect(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: 3.5,
                    sigmaY: 3.5,
                    tileMode: TileMode.clamp,
                  ),
                  child: Image.asset(
                    'assets/login_bg_school.png',
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.15),
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0xFF061329),
                              Color(0xFF0B1F4B),
                              Color(0xFF050E1F),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),

            // LAPISAN 2: Atmospheric Navy Scrim seimbang agar logo V & teks tetap terbaca jelas
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.42, 1.0],
                      colors: [
                        const Color(0xFF061329).withValues(alpha: 0.66),
                        const Color(0xFF0B1F4B).withValues(alpha: 0.58),
                        const Color(0xFF050E1F).withValues(alpha: 0.78),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // LAPISAN 3: Konten Header Branding, Kartu Form Putih & Footer
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20.0,
                    vertical: 20.0,
                  ),
                  child: ResponsiveContainer(
                    maxWidth: 420,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // HEADER BRANDING
                        _buildAppLogo(),
                        const SizedBox(height: 12),
                        Text(
                          'VELORA',
                          textAlign: TextAlign.center,
                          style: AppTypography.pageTitle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 2.8,
                            height: 1.15,
                          ).copyWith(
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Pemantauan Kehadiran SMA Negeri 2 Tondano',
                          textAlign: TextAlign.center,
                          style: AppTypography.subtitle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.92),
                            height: 1.35,
                          ).copyWith(
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.30),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // KARTU FORM LOGIN (PERMUKAAN PUTIH BERSIH MENGAMBANG)
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.28),
                                blurRadius: 32,
                                offset: const Offset(0, 14),
                              ),
                              BoxShadow(
                                color: const Color(0xFF061329)
                                    .withValues(alpha: 0.22),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                              child: Container(
                                width: double.infinity,
                                padding:
                                    const EdgeInsets.fromLTRB(22, 26, 22, 24),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.96),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.80),
                                    width: 1.0,
                                  ),
                                ),
                                child: AutofillGroup(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // 1. KOLOM EMAIL
                                      TextFormField(
                                        controller: _emailController,
                                        enabled: !_isLoading,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        textInputAction: TextInputAction.next,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        autofillHints: const <String>[
                                          AutofillHints.email,
                                        ],
                                        onFieldSubmitted: (_) =>
                                            _passwordFocusNode.requestFocus(),
                                        style: AppTypography.body(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF0B1F4B),
                                        ),
                                        decoration: _buildGlassInputDecoration(
                                          labelText: 'Email',
                                          prefixIcon:
                                              Icons.mail_outline_rounded,
                                        ),
                                      ),
                                      const SizedBox(height: 16),

                                      // 2. KOLOM KATA SANDI
                                      TextFormField(
                                        controller: _passwordController,
                                        focusNode: _passwordFocusNode,
                                        enabled: !_isLoading,
                                        obscureText: _obscurePassword,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        textInputAction: TextInputAction.done,
                                        autofillHints: const <String>[
                                          AutofillHints.password,
                                        ],
                                        onFieldSubmitted: (_) {
                                          if (!_isLoading) _handleLogin();
                                        },
                                        style: AppTypography.body(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF0B1F4B),
                                        ),
                                        decoration: _buildGlassInputDecoration(
                                          labelText: 'Kata Sandi',
                                          prefixIcon:
                                              Icons.lock_outline_rounded,
                                          suffixIcon: IconButton(
                                            tooltip: _obscurePassword
                                                ? 'Tampilkan kata sandi'
                                                : 'Sembunyikan kata sandi',
                                            icon: Icon(
                                              _obscurePassword
                                                  ? Icons
                                                      .visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                              color: AppTypography.inkMuted,
                                              size: 20,
                                            ),
                                            onPressed: _isLoading
                                                ? null
                                                : () {
                                                    setState(() {
                                                      _obscurePassword =
                                                          !_obscurePassword;
                                                    });
                                                  },
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 14),

                                    // 3. BARIS OPSI: INGAT SAYA & LUPA KATA SANDI?
                                    Row(
                                      children: [
                                        Expanded(
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            onTap: _isLoading
                                                ? null
                                                : () {
                                                    setState(() {
                                                      _rememberMe = !_rememberMe;
                                                    });
                                                  },
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 4,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  SizedBox(
                                                    width: 22,
                                                    height: 22,
                                                    child: Checkbox(
                                                      value: _rememberMe,
                                                      activeColor: brightBlue,
                                                      checkColor: Colors.white,
                                                      side: const BorderSide(
                                                        color:
                                                            Color(0xFF94A3B8),
                                                        width: 1.5,
                                                      ),
                                                      shape:
                                                          RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(5),
                                                      ),
                                                      materialTapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                      onChanged: _isLoading
                                                          ? null
                                                          : (val) {
                                                              setState(() {
                                                                _rememberMe =
                                                                    val ??
                                                                        false;
                                                              });
                                                            },
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Flexible(
                                                    child: Text(
                                                      'Ingat Saya',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: AppTypography
                                                          .subtitle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: const Color(
                                                          0xFF0B1F4B,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Align(
                                            alignment: Alignment.centerRight,
                                            child: TextButton(
                                              style: TextButton.styleFrom(
                                                foregroundColor: brightBlue,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 4,
                                                ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: _isLoading
                                                  ? null
                                                  : _openForgotPasswordDialog,
                                              child: Text(
                                                'Lupa Kata Sandi?',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.subtitle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: brightBlue,
                                                ).copyWith(
                                                  decoration:
                                                      TextDecoration.underline,
                                                  decorationColor: brightBlue,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 22),

                                    // 4. TOMBOL UTAMA MASUK (GRADASI DARK NAVY -> BIRU AKSEN)
                                    Container(
                                      width: double.infinity,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(26),
                                        gradient: LinearGradient(
                                          colors: _isLoading
                                              ? [
                                                  navyBlue.withValues(
                                                    alpha: 0.7,
                                                  ),
                                                  brightBlue.withValues(
                                                    alpha: 0.7,
                                                  ),
                                                ]
                                              : const [navyBlue, brightBlue],
                                          begin: Alignment.centerLeft,
                                          end: Alignment.centerRight,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: navyBlue.withValues(
                                              alpha: 0.30,
                                            ),
                                            blurRadius: 14,
                                            offset: const Offset(0, 6),
                                          ),
                                        ],
                                      ),
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(26),
                                          onTap: _isLoading
                                              ? null
                                              : _handleLogin,
                                          child: Center(
                                            child: _isLoading
                                                ? const SizedBox(
                                                    width: 22,
                                                    height: 22,
                                                    child:
                                                        CircularProgressIndicator(
                                                      color: Colors.white,
                                                      strokeWidth: 2.5,
                                                    ),
                                                  )
                                                : Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        'MASUK',
                                                        style: AppTypography
                                                            .button(
                                                          fontSize: 15,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: Colors.white,
                                                          letterSpacing: 1.4,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      const Icon(
                                                        Icons
                                                            .arrow_forward_rounded,
                                                        color: Colors.white,
                                                        size: 20,
                                                      ),
                                                    ],
                                                  ),
                                          ),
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
                        const SizedBox(height: 20),

                        // FOOTER HAK CIPTA HALUS DI ATAS GRADIEN GELAP
                        Text(
                          '© 2026 VELORA',
                          textAlign: TextAlign.center,
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;

  const _ForgotPasswordDialog({required this.initialEmail});

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _dangerRed = Color(0xFFDC2626);

  late final TextEditingController _emailCtrl;
  bool _isSending = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  bool _isValidEmailFormat(String value) {
    final RegExp regex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    return regex.hasMatch(value);
  }

  Future<void> _sendResetLink() async {
    FocusScope.of(context).unfocus();
    final String email = _emailCtrl.text.trim();

    if (email.isEmpty) {
      setState(() => _errorText = 'Alamat email wajib diisi.');
      return;
    }
    if (!_isValidEmailFormat(email)) {
      setState(
        () => _errorText =
            'Format alamat email tidak valid. Masukkan alamat email yang benar.',
      );
      return;
    }

    setState(() {
      _isSending = true;
      _errorText = null;
    });

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      String message =
          'Gagal mengirim tautan atur ulang kata sandi. Silakan coba lagi.';
      switch (e.code) {
        case 'user-not-found':
          message =
              'Email tidak terdaftar di sistem. Periksa kembali atau hubungi Administrator sekolah.';
          break;
        case 'invalid-email':
          message = 'Format alamat email tidak valid.';
          break;
        case 'network-request-failed':
          message =
              'Koneksi internet terputus. Periksa jaringan Anda lalu coba lagi.';
          break;
        case 'too-many-requests':
          message =
              'Terlalu banyak permintaan. Silakan tunggu beberapa saat lalu coba lagi.';
          break;
      }
      setState(() {
        _isSending = false;
        _errorText = message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _errorText =
            'Terjadi kendala saat mengirim tautan. Periksa koneksi internet lalu coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.lock_reset_rounded,
              color: _brightBlue,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Lupa Kata Sandi?',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _navyDark,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan alamat email akun yang terdaftar untuk menerima tautan pengaturan ulang kata sandi.',
              style: TextStyle(
                fontSize: 12.5,
                color: Color(0xFF475569),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _emailCtrl,
              enabled: !_isSending,
              autofocus: widget.initialEmail.isEmpty,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) {
                if (!_isSending) _sendResetLink();
              },
              onChanged: (_) {
                if (_errorText != null) {
                  setState(() => _errorText = null);
                }
              },
              style: const TextStyle(
                fontSize: 14,
                color: _navyDark,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                labelText: 'Email Terdaftar',
                hintText: 'Masukkan alamat email',
                errorText: _errorText,
                errorMaxLines: 3,
                hintStyle: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xFF94A3B8),
                ),
                labelStyle: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xFF475569),
                  fontWeight: FontWeight.w600,
                ),
                floatingLabelStyle: const TextStyle(
                  fontSize: 13.5,
                  color: _navyDark,
                  fontWeight: FontWeight.bold,
                ),
                prefixIcon: const Icon(
                  Icons.mail_outline_rounded,
                  size: 19,
                  color: _navyDark,
                ),
                filled: true,
                fillColor: _bgSoft,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _brightBlue, width: 1.6),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _dangerRed, width: 1.4),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _dangerRed, width: 1.6),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSending ? null : () => Navigator.of(context).pop(false),
          child: const Text(
            'Batal',
            style: TextStyle(
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _navyDark,
            foregroundColor: Colors.white,
            minimumSize: const Size(124, 42),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _isSending ? null : _sendResetLink,
          icon: _isSending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.send_rounded, size: 16),
          label: Text(
            _isSending ? 'Mengirim...' : 'Kirim Tautan',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
