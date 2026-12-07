import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/data_migration_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/device_binding_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/responsive_container.dart';
import '../../widgets/common/velora_motion.dart';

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
  })  : allowed = false,
        blockedTitle = title,
        blockedMessage = message,
        showAsSnackBar = false;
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
  final FocusNode _emailFocusNode = FocusNode();
  final FocusNode _passwordFocusNode = FocusNode();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _emailFocused = false;
  bool _passwordFocused = false;
  bool _emailHasText = false;
  bool _passwordHasText = false;

  static const Color navyBlue = Color(0xFF0B1F4B);
  static const Color brightBlue = Color(0xFF1D4ED8);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color dangerRed = Color(0xFFDC2626);

  @override
  void initState() {
    super.initState();
    _emailFocusNode.addListener(_onFocusChanged);
    _passwordFocusNode.addListener(_onFocusChanged);
    _emailController.addListener(_onTextPresenceChanged);
    _passwordController.addListener(_onTextPresenceChanged);
    _loadRememberedEmail();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    final bool ef = _emailFocusNode.hasFocus;
    final bool pf = _passwordFocusNode.hasFocus;
    if (ef != _emailFocused || pf != _passwordFocused) {
      setState(() {
        _emailFocused = ef;
        _passwordFocused = pf;
      });
    }
  }

  void _onTextPresenceChanged() {
    if (!mounted) return;
    final bool eh = _emailController.text.isNotEmpty;
    final bool ph = _passwordController.text.isNotEmpty;
    if (eh != _emailHasText || ph != _passwordHasText) {
      setState(() {
        _emailHasText = eh;
        _passwordHasText = ph;
      });
    }
  }

  @override
  void dispose() {
    _emailFocusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _passwordFocusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _emailController
      ..removeListener(_onTextPresenceChanged)
      ..dispose();
    _passwordController
      ..removeListener(_onTextPresenceChanged)
      ..dispose();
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
      final String academicStatus =
          (rawData['status_akademik'] ?? '').toString().toLowerCase().trim();
      if (accountStatus == 'nonaktif' ||
          accountStatus == 'lulus' ||
          academicStatus == 'lulus') {
        return const _LoginAccessResult.block(
          title: 'Akses Akun Ditolak',
          message:
              'Akun ini berstatus Nonaktif atau Lulus dan tidak dapat mengakses aplikasi. Hubungi Administrator sekolah jika diperlukan.',
          blockedIcon: Icons.block_rounded,
        );
      }

      // Role Admin, Guru & Operator: lewati sepenuhnya DeviceBindingService (bebas multi-perangkat Mobile & Web).
      // Role Siswa tetap melewati validasi maksimal 2 perangkat di Android APK maupun Chrome Web.
      if (!DeviceBindingService.shouldEnforceForRole(role)) {
        return const _LoginAccessResult.allow();
      }

      // Role Siswa: Diizinkan via Web (setelah peringatan Android sebelumnya).
      // Untuk platform yang tidak mendukung plugin device (Windows/Mac non-web), biarkan akses.
      if (!DeviceBindingService.isMobilePlatform && !kIsWeb) {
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
          deviceId: 'VELORA-FALLBACK-${DateTime.now().millisecondsSinceEpoch}',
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
        final bool shouldUpgradeName = matched.deviceName == 'Ponsel Android' ||
            matched.deviceName == 'Perangkat iOS Siswa' ||
            matched.deviceName == 'Perangkat Terdaftar';
        existingDevices[existingIndex] = matched.copyWith(
          deviceName:
              shouldUpgradeName ? currentDevice.deviceName : matched.deviceName,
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

      // Kuota perangkat sudah >= maxAllowedDevices: catat ke audit_trail secara non-blocking lalu WAJIB blokir akses
      try {
        await FirebaseFirestore.instance.collection('audit_trail').add({
          'uid': user.uid,
          'identifier': identifier,
          'jenis_pelanggaran':
              'Percobaan Masuk Melebihi Batas $maxAllowedDevices Perangkat (Titip Presensi)',
          'uuid_terdaftar': existingDevices.map((d) => d.deviceId).join(', '),
          'perangkat_terdaftar':
              existingDevices.map((d) => d.deviceId).toList(),
          'uuid_percobaan': currentDevice.deviceId,
          'nama_perangkat_percobaan': currentDevice.deviceName,
          'waktu': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 3));
      } catch (logErr) {
        debugPrint('AUDIT TRAIL LOG WARNING: $logErr');
      }
      return _LoginAccessResult.block(
        title: 'Akses Perangkat Ditolak',
        message:
            'Batas maksimal $maxAllowedDevices perangkat untuk akun ini telah tercapai. Hubungi Admin untuk melepas salah satu perangkat.',
        blockedIcon: Icons.phonelink_lock,
      );
    } catch (e, st) {
      debugPrint('LOGIN VERIFY ERROR: $e\n$st');
      // if (kIsWeb && _detectFallbackRole(identifier) == 'siswa') {
      //   return const _LoginAccessResult.block(
      //     title: 'Akses Browser Ditolak',
      //     message: _studentWebBlockedMessage,
      //     blockedIcon: Icons.smartphone_rounded,
      //     showAsSnackBar: true,
      //   );
      // }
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
        errorMessage = 'Akun ini sedang dinonaktifkan. Hubungi Admin sekolah.';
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

  Widget _buildInputPrefix(IconData icon, {bool focused = false}) {
    return Padding(
      padding: const EdgeInsets.only(left: 14, right: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: focused ? brightBlue : const Color(0xFF0B1F4B),
            size: 20,
          ),
          const SizedBox(width: 10),
          Container(
            width: 1,
            height: 20,
            color: focused
                ? brightBlue.withValues(alpha: 0.35)
                : const Color(0xFFDCE4F0),
          ),
        ],
      ),
    );
  }

  Widget _buildTactileInputShell({
    required bool focused,
    required Widget child,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: focused ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        boxShadow: focused
            ? <BoxShadow>[
                BoxShadow(
                  color: brightBlue.withValues(alpha: 0.14),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: child,
    );
  }

  InputDecoration _buildTactileInputDecoration({
    required String labelText,
    required IconData prefixIcon,
    required bool focused,
    required bool hasText,
    Widget? suffixIcon,
  }) {
    const BorderRadius borderRadius = BorderRadius.all(Radius.circular(14));
    const OutlineInputBorder enabledOutline = OutlineInputBorder(
      borderRadius: borderRadius,
      gapPadding: 6,
      borderSide: BorderSide(
        color: Color(0xFFDCE4F0),
        width: 1.15,
      ),
    );
    const OutlineInputBorder focusedOutline = OutlineInputBorder(
      borderRadius: borderRadius,
      gapPadding: 6,
      borderSide: BorderSide(
        color: brightBlue,
        width: 1.6,
      ),
    );
    const OutlineInputBorder errorOutline = OutlineInputBorder(
      borderRadius: borderRadius,
      gapPadding: 6,
      borderSide: BorderSide(
        color: dangerRed,
        width: 1.4,
      ),
    );

    return InputDecoration(
      labelText: labelText,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      labelStyle: AppTypography.supporting(
        color: AppTypography.inkMuted,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      floatingLabelStyle: AppTypography.subtitle(
        color: focused ? brightBlue : AppTypography.inkSecondary,
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
      ),
      prefixIcon: _buildInputPrefix(prefixIcon, focused: focused),
      prefixIconConstraints: const BoxConstraints(
        minWidth: 54,
        minHeight: 48,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: (focused || hasText) ? Colors.white : const Color(0xFFF4F7FB),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 16,
      ),
      border: enabledOutline,
      enabledBorder: enabledOutline,
      focusedBorder: focusedOutline,
      disabledBorder: enabledOutline,
      errorBorder: errorOutline,
      focusedErrorBorder: errorOutline,
    );
  }

  Widget _buildLoginFormFields({bool isDesktop = false}) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. KOLOM EMAIL (Outline Floating Label + 3D Tactile Focus Glow)
          _buildTactileInputShell(
            focused: _emailFocused,
            child: TextFormField(
              controller: _emailController,
              focusNode: _emailFocusNode,
              enabled: !_isLoading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const <String>[AutofillHints.email],
              onFieldSubmitted: (_) => _passwordFocusNode.requestFocus(),
              style: AppTypography.dataValue(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppTypography.inkHeading,
              ),
              decoration: _buildTactileInputDecoration(
                labelText: 'Email',
                prefixIcon: Icons.mail_outline_rounded,
                focused: _emailFocused,
                hasText: _emailHasText,
              ),
            ),
          ),
          const SizedBox(height: 18),

          // 2. KOLOM KATA SANDI (Outline Floating Label + 3D Tactile Focus Glow)
          _buildTactileInputShell(
            focused: _passwordFocused,
            child: TextFormField(
              controller: _passwordController,
              focusNode: _passwordFocusNode,
              enabled: !_isLoading,
              obscureText: _obscurePassword,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              autofillHints: const <String>[AutofillHints.password],
              onFieldSubmitted: (_) {
                if (!_isLoading) _handleLogin();
              },
              style: AppTypography.dataValue(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppTypography.inkHeading,
              ),
              decoration: _buildTactileInputDecoration(
                labelText: 'Kata Sandi',
                prefixIcon: Icons.lock_outline_rounded,
                focused: _passwordFocused,
                hasText: _passwordHasText,
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'Tampilkan kata sandi'
                      : 'Sembunyikan kata sandi',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppTypography.inkMuted,
                    size: 20,
                  ),
                  onPressed: _isLoading
                      ? null
                      : () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 3. BARIS OPSI: INGAT SAYA & LUPA KATA SANDI?
          Row(
            children: [
              Expanded(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _isLoading
                        ? null
                        : () {
                            setState(() {
                              _rememberMe = !_rememberMe;
                            });
                          },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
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
                                color: Color(0xFF94A3B8),
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(5),
                              ),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              onChanged: _isLoading
                                  ? null
                                  : (val) {
                                      setState(() {
                                        _rememberMe = val ?? false;
                                      });
                                    },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Ingat Saya',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.subtitle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                          ),
                        ],
                      ),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _isLoading ? null : _openForgotPasswordDialog,
                    child: Text(
                      'Lupa Kata Sandi?',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.subtitle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: brightBlue,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // 4. TOMBOL UTAMA MASUK 3D TAKTIL (TANPA PANAH)
          _TactileLoginButton(
            isLoading: _isLoading,
            onPressed: _handleLogin,
          ),
        ],
      ),
    );
  }

  Widget _buildElevatedTactileCard({
    required EdgeInsetsGeometry padding,
    required double borderRadius,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0xFFFFFFFF),
            Color(0xFFFCFDFE),
          ],
        ),
        border: Border.all(
          color: const Color(0xFFDCE4F0),
          width: 1,
        ),
        boxShadow: <BoxShadow>[
          // Layer 1: bayangan kontak rapat
          BoxShadow(
            color: const Color(0xFF0B1F4B).withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
          // Layer 2: bayangan elevasi 3D realistis
          BoxShadow(
            color: const Color(0xFF0B1F4B).withValues(alpha: 0.09),
            blurRadius: 32,
            offset: const Offset(0, 20),
          ),
          // Layer 3: pantulan tepi atas putih halus
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.90),
            blurRadius: 1,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 1),
        child: Stack(
          children: <Widget>[
            // Specular top-edge highlight putih halus
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 2,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[
                        Colors.white.withValues(alpha: 0.4),
                        Colors.white,
                        Colors.white.withValues(alpha: 0.4),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: padding,
              child: child,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopSplitLayout() {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFEEF3F9),
        body: Row(
          children: [
            // PANEL KIRI (52%): Editorial Foto Sekolah Full-Bleed + Gradasi Navy Terarah
            Expanded(
              flex: 52,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Foto Sekolah Asli Proyek (tajam, tanpa blur berlebihan)
                  Image.asset(
                    'assets/login_bg_school.png',
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    errorBuilder: (context, error, stackTrace) {
                      return const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: <Color>[
                              Color(0xFF061329),
                              Color(0xFF0B1F4B),
                              Color(0xFF050E1F),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  // 2. Gradasi Navy Terarah (atas terbaca, tengah lega, bawah kontras tinggi)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const <double>[0.0, 0.42, 0.78, 1.0],
                          colors: <Color>[
                            const Color(0xFF0B1F4B).withValues(alpha: 0.45),
                            const Color(0xFF0B1F4B).withValues(alpha: 0.18),
                            const Color(0xFF0B1F4B).withValues(alpha: 0.82),
                            const Color(0xFF0B1F4B).withValues(alpha: 0.94),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 3. Bayangan pemisah vertikal halus di tepi kanan panel foto
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    width: 24,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: <Color>[
                              Colors.transparent,
                              const Color(0xFF050E1F).withValues(alpha: 0.28),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 4. Konten Editorial Minimalis (Kiri Atas + Kiri Bawah anti-terpotong 1366x768)
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(36, 28, 36, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Pojok Kiri Atas: Logo VELORA + Wordmark bersih tanpa kotak
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset(
                                'assets/app_logo.png',
                                width: 34,
                                height: 34,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Text(
                                  'V',
                                  style: AppTypography.pageTitle(
                                    fontSize: 24,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'VELORA',
                                style: AppTypography.pageTitle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: 0.4,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),

                          // Pojok Kiri Bawah: Identitas Sekolah & Footer Utuh
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'TAHUN AJARAN 2026/2027',
                                  style: AppTypography.groupLabel(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.80),
                                    letterSpacing: 0.7,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'SMA Negeri 2 Tondano',
                                  style: AppTypography.pageTitle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    letterSpacing: -0.3,
                                    height: 1.18,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  'Sistem Monitoring Kehadiran Siswa',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.body(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                    color: Colors.white.withValues(alpha: 0.86),
                                    height: 1.38,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  width: 40,
                                  height: 2,
                                  color: Colors.white.withValues(alpha: 0.42),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '© 2026 VELORA',
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.68),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // PANEL KANAN (48%): Ruang Berdimensi + Dot Grid + Kartu Login 3D Melayang
            Expanded(
              flex: 48,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  // Lapisan 1: Gradasi ruang lembut
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        stops: <double>[0.0, 0.52, 1.0],
                        colors: <Color>[
                          Color(0xFFEEF3F9),
                          Color(0xFFF8FAFD),
                          Color(0xFFE9EFF7),
                        ],
                      ),
                    ),
                  ),

                  // Lapisan 2: Pendar ambient kanan atas (biru langit lembut)
                  Positioned(
                    top: -90,
                    right: -80,
                    width: 360,
                    height: 360,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: <Color>[
                              const Color(0xFF38BDF8).withValues(alpha: 0.08),
                              const Color(0xFF38BDF8).withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Lapisan 3: Pendar ambient kiri bawah (navy lembut)
                  Positioned(
                    bottom: -100,
                    left: -80,
                    width: 340,
                    height: 340,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: <Color>[
                              const Color(0xFF0B1F4B).withValues(alpha: 0.06),
                              const Color(0xFF0B1F4B).withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Lapisan 4: Pola titik mikro (subtle dot grid 24 px)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _LoginSubtleDotGridPainter(),
                      ),
                    ),
                  ),

                  // Lapisan 5: Kartu Login 3D Melayang Terpusat
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 28,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: VeloraFadeSlideIn(
                          offsetY: 12,
                          duration: const Duration(milliseconds: 280),
                          child: _buildElevatedTactileCard(
                            padding: const EdgeInsets.all(36),
                            borderRadius: 24,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  'PORTAL AKUN VELORA',
                                  style: AppTypography.groupLabel(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: brightBlue,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Masuk ke Akun',
                                  style: AppTypography.pageTitle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                    color: AppTypography.inkHeading,
                                    letterSpacing: -0.25,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Masuk menggunakan akun email yang terdaftar.',
                                  style: AppTypography.supporting(
                                    fontSize: 13.5,
                                    color: AppTypography.inkMuted,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 26),
                                _buildLoginFormFields(isDesktop: true),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (ResponsiveLayout.isDesktop(context)) {
      return _buildDesktopSplitLayout();
    }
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
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: 0.5,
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

                        // KARTU FORM LOGIN 3D TAKTIL (MOBILE / TABLET)
                        VeloraFadeSlideIn(
                          offsetY: 12,
                          duration: const Duration(milliseconds: 280),
                          child: _buildElevatedTactileCard(
                            padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
                            borderRadius: 22,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  'PORTAL AKUN VELORA',
                                  style: AppTypography.groupLabel(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: brightBlue,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Masuk ke Akun',
                                  style: AppTypography.pageTitle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: AppTypography.inkHeading,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Masuk menggunakan akun email yang terdaftar.',
                                  style: AppTypography.supporting(
                                    fontSize: 13,
                                    color: AppTypography.inkMuted,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                _buildLoginFormFields(),
                              ],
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

class _LoginSubtleDotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = const Color(0xFF0B1F4B).withValues(alpha: 0.055)
      ..style = PaintingStyle.fill;
    const double spacing = 24.0;
    const double radius = 1.0;

    for (double y = spacing / 2; y < size.height; y += spacing) {
      for (double x = spacing / 2; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TactileLoginButton extends StatefulWidget {
  final bool isLoading;
  final VoidCallback onPressed;

  const _TactileLoginButton({
    required this.isLoading,
    required this.onPressed,
  });

  @override
  State<_TactileLoginButton> createState() => _TactileLoginButtonState();
}

class _TactileLoginButtonState extends State<_TactileLoginButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = !widget.isLoading;
    final double translateY = !enabled
        ? 0.0
        : (_pressed ? 1.5 : (_hovered ? -1.5 : 0.0));

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        if (enabled && !_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered || _pressed) {
          setState(() {
            _hovered = false;
            _pressed = false;
          });
        }
      },
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          height: 50,
          transform: Matrix4.translationValues(0, translateY, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: enabled
                  ? (_hovered
                      ? const <Color>[Color(0xFF1D4390), Color(0xFF0E275E)]
                      : const <Color>[Color(0xFF17377A), Color(0xFF0B1F4B)])
                  : <Color>[
                      const Color(0xFF17377A).withValues(alpha: 0.72),
                      const Color(0xFF0B1F4B).withValues(alpha: 0.72),
                    ],
            ),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: 0.22),
                width: 1,
              ),
            ),
            boxShadow: enabled
                ? <BoxShadow>[
                    BoxShadow(
                      color: const Color(0xFF0B1F4B).withValues(
                        alpha: _pressed ? 0.22 : (_hovered ? 0.36 : 0.32),
                      ),
                      blurRadius: _pressed ? 10 : (_hovered ? 22 : 18),
                      offset: Offset(0, _pressed ? 5 : (_hovered ? 12 : 10)),
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? widget.onPressed : null,
              hoverColor: Colors.transparent,
              splashColor: Colors.white.withValues(alpha: 0.14),
              highlightColor: Colors.white.withValues(alpha: 0.06),
              child: Center(
                child: widget.isLoading
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.2,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Memverifikasi...',
                            style: AppTypography.button(
                              fontSize: 14.5,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        'Masuk',
                        style: AppTypography.button(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ),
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
