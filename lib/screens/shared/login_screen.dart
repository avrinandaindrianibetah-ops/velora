import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/email_validation_helper.dart';
import '../../core/utils/responsive_layout.dart';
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
  String? _rememberedEmail;
  String? _emailErrorText;
  String? _passwordErrorText;
  String? _loginAlertTitle;
  String? _loginAlertMessage;
  EmailTypoSuggestion? _emailTypoSuggestion;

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
    final EmailTypoSuggestion? nextTypo =
        EmailValidationHelper.detectDomainTypo(_emailController.text);
    final bool typoChanged =
        nextTypo?.suggestedEmail != _emailTypoSuggestion?.suggestedEmail;
    if (eh != _emailHasText || ph != _passwordHasText || typoChanged) {
      setState(() {
        _emailHasText = eh;
        _passwordHasText = ph;
        _emailTypoSuggestion = nextTypo;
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
          _rememberedEmail = savedEmail;
          _emailController.text = savedEmail;
          _emailTypoSuggestion =
              EmailValidationHelper.detectDomainTypo(savedEmail);
        });
      } else if (savedEmail.isNotEmpty) {
        _rememberedEmail = savedEmail;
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

    setState(() {
      _emailErrorText = null;
      _passwordErrorText = null;
      _loginAlertTitle = null;
      _loginAlertMessage = null;
    });

    // 1. Validasi kolom kosong secara spesifik
    if (inputUser.isEmpty || password.isEmpty) {
      HapticFeedback.vibrate();
      setState(() {
        if (inputUser.isEmpty) {
          _emailErrorText = 'Alamat email belum diisi.';
        }
        if (password.isEmpty) {
          _passwordErrorText = 'Kata sandi belum diisi.';
        }
        _loginAlertTitle = 'Data Masuk Belum Lengkap';
        _loginAlertMessage = inputUser.isEmpty && password.isEmpty
            ? 'Masukkan alamat email terdaftar dan kata sandi Anda terlebih dahulu.'
            : (inputUser.isEmpty
                ? 'Masukkan alamat email akun Anda sebelum melanjutkan.'
                : 'Masukkan kata sandi akun Anda sebelum melanjutkan.');
      });
      if (inputUser.isEmpty) {
        _emailFocusNode.requestFocus();
      } else {
        _passwordFocusNode.requestFocus();
      }
      return;
    }

    // 2. Validasi format penulisan email (spasi, koma, atau domain tidak lengkap)
    if (inputUser.contains('@') ||
        inputUser.contains(',') ||
        RegExp(r'\s').hasMatch(inputUser)) {
      final String? formatErr = EmailValidationHelper.validateFormat(inputUser);
      if (formatErr != null) {
        HapticFeedback.vibrate();
        setState(() {
          _emailErrorText = formatErr;
          _emailTypoSuggestion =
              EmailValidationHelper.detectDomainTypo(inputUser);
          _loginAlertTitle = 'Format Penulisan Email Salah';
          _loginAlertMessage = formatErr;
        });
        _emailFocusNode.requestFocus();
        return;
      }
    }

    // 3. Validasi panjang minimal kata sandi
    if (password.length < 6) {
      HapticFeedback.vibrate();
      setState(() {
        _passwordErrorText = 'Kata sandi minimal 6 karakter.';
        _loginAlertTitle = 'Kata Sandi Terlalu Pendek';
        _loginAlertMessage =
            'Kata sandi akun VELORA minimal terdiri dari 6 karakter. Periksa kembali ketikan Anda.';
      });
      _passwordFocusNode.requestFocus();
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final String emailToAuth = inputUser.contains('@')
        ? inputUser.toLowerCase()
        : '${inputUser.toLowerCase()}@velora.sman2tondano.sch.id';

    try {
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
        _rememberedEmail = inputUser;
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

      final EmailTypoSuggestion? typo =
          EmailValidationHelper.detectDomainTypo(emailToAuth);
      final bool isKnownDeviceEmail = _rememberedEmail != null &&
          _rememberedEmail!.trim().toLowerCase() == inputUser.toLowerCase();

      String alertTitle = 'Gagal Masuk ke Akun';
      String alertMsg = 'Silakan periksa kembali data masuk Anda dan coba lagi.';
      String? nextEmailErr;
      String? nextPassErr;

      if (e.code == 'invalid-email') {
        alertTitle = 'Format Email Tidak Valid';
        alertMsg =
            'Penulisan alamat email tidak sesuai format standar (contoh: nama@gmail.com).';
        nextEmailErr = 'Format alamat email tidak valid.';
      } else if (e.code == 'user-not-found') {
        alertTitle = typo != null
            ? 'Email Kemungkinan Salah Ketik'
            : 'Email Tidak Terdaftar';
        alertMsg = typo != null
            ? 'Akun "$emailToAuth" tidak ditemukan. Maksud Anda "${typo.suggestedEmail}"?'
            : 'Alamat email "$emailToAuth" belum terdaftar di sistem VELORA. Periksa ejaan email atau hubungi Administrator.';
        nextEmailErr = typo != null
            ? 'Domain "@${typo.typoDomain}" kemungkinan salah ketik.'
            : 'Email tidak terdaftar di sistem.';
      } else if (e.code == 'wrong-password') {
        alertTitle = 'Kata Sandi Salah';
        alertMsg =
            'Email ditemukan, tetapi kata sandi tidak sesuai. Periksa huruf besar/kecil (Caps Lock) atau klik "Lupa Kata Sandi?".';
        nextPassErr = 'Kata sandi yang dimasukkan salah.';
      } else if (e.code == 'invalid-credential') {
        if (typo != null) {
          alertTitle = 'Email Kemungkinan Salah Ketik';
          alertMsg =
              'Domain "@${typo.typoDomain}" terdeteksi kemungkinan salah tulis. Klik tombol perbaiki ke "${typo.suggestedEmail}" lalu coba masuk lagi.';
          nextEmailErr =
              'Kemungkinan salah ketik domain (@${typo.typoDomain} → @${typo.suggestedDomain}).';
        } else if (isKnownDeviceEmail) {
          alertTitle = 'Kata Sandi Salah';
          alertMsg =
              'Kata sandi tidak cocok untuk akun "$inputUser". Periksa huruf besar/kecil (Caps Lock) atau gunakan "Lupa Kata Sandi?".';
          nextPassErr = 'Kata sandi salah untuk akun ini.';
        } else {
          alertTitle = 'Email Tidak Terdaftar atau Kata Sandi Salah';
          alertMsg =
              'Pastikan ejaan alamat email terdaftar sudah benar dan kata sandi sesuai (peka huruf besar/kecil).';
          nextEmailErr = 'Periksa kembali ejaan email terdaftar';
          nextPassErr = 'Periksa kembali kata sandi Anda';
        }
      } else if (e.code == 'user-disabled') {
        alertTitle = 'Akun Dinonaktifkan';
        alertMsg =
            'Akun ini sedang dinonaktifkan. Hubungi Administrator SMA Negeri 2 Tondano.';
        nextEmailErr = 'Akun dinonaktifkan.';
      } else if (e.code == 'too-many-requests') {
        alertTitle = 'Terlalu Banyak Percobaan';
        alertMsg =
            'Akses masuk ditahan sementara demi keamanan. Tunggu beberapa menit lalu coba lagi.';
      } else if (e.code == 'network-request-failed') {
        alertTitle = 'Koneksi Internet Terputus';
        alertMsg =
            'Tidak dapat terhubung ke server VELORA. Periksa koneksi internet Anda lalu coba lagi.';
      }

      setState(() {
        _loginAlertTitle = alertTitle;
        _loginAlertMessage = alertMsg;
        _emailErrorText = nextEmailErr;
        _passwordErrorText = nextPassErr;
        if (typo != null) _emailTypoSuggestion = typo;
      });
    } catch (e, st) {
      debugPrint('LOGIN ERROR: $e\n$st');
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _loginAlertTitle = 'Kendala Saat Masuk';
        _loginAlertMessage =
            'Terjadi kendala tak terduga saat memverifikasi akun. Periksa koneksi internet lalu coba lagi.';
      });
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
    String? errorText,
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
      errorText: errorText,
      errorMaxLines: 2,
      errorStyle: AppTypography.caption(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: dangerRed,
        height: 1.35,
      ),
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      labelStyle: AppTypography.supporting(
        color: AppTypography.inkMuted,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      floatingLabelStyle: AppTypography.subtitle(
        color: errorText != null
            ? dangerRed
            : (focused ? brightBlue : AppTypography.inkSecondary),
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
    final EmailTypoSuggestion? typo = _emailTypoSuggestion;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // BANNER DIAGNOSIS KESALAHAN LOGIN (Email Salah / Kata Sandi Salah / Format Salah)
          if (_loginAlertTitle != null && _loginAlertMessage != null) ...[
            Container(
              key: const ValueKey<String>('login_error_banner'),
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: 19,
                      color: dangerRed,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _loginAlertTitle!,
                          style: AppTypography.subtitle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF991B1B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _loginAlertMessage!,
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: const Color(0xFFB91C1C),
                            height: 1.38,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // 1. KOLOM EMAIL (Outline Floating Label + Deteksi Typo Domain)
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
              onChanged: (_) {
                if (_emailErrorText != null || _loginAlertTitle != null) {
                  setState(() {
                    _emailErrorText = null;
                    _loginAlertTitle = null;
                    _loginAlertMessage = null;
                  });
                }
              },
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
                errorText: _emailErrorText,
              ),
            ),
          ),

          // SARAN PERBAIKAN TYPO DOMAIN EMAIL REAL-TIME (mis. hmail.com -> gmail.com)
          if (typo != null) ...[
            const SizedBox(height: 8),
            Container(
              key: const ValueKey<String>('login_email_typo_banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.spellcheck_rounded,
                      size: 17,
                      color: Color(0xFFB45309),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          typo.message,
                          style: AppTypography.supporting(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF92400E),
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0xFFFEF3C7),
                            foregroundColor: const Color(0xFF92400E),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                          onPressed: _isLoading
                              ? null
                              : () {
                                  setState(() {
                                    _emailController.text = typo.suggestedEmail;
                                    _emailController.selection =
                                        TextSelection.collapsed(
                                      offset: _emailController.text.length,
                                    );
                                    _emailTypoSuggestion = null;
                                    _emailErrorText = null;
                                    _loginAlertTitle = null;
                                    _loginAlertMessage = null;
                                  });
                                },
                          icon: const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 14,
                          ),
                          label: Text(
                            'Perbaiki ke ${typo.suggestedEmail}',
                            style: AppTypography.subtitle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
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
              onChanged: (_) {
                if (_passwordErrorText != null || _loginAlertTitle != null) {
                  setState(() {
                    _passwordErrorText = null;
                    _loginAlertTitle = null;
                    _loginAlertMessage = null;
                  });
                }
              },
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
                errorText: _passwordErrorText,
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

  Widget _buildCleanMobileLoginCard({
    required EdgeInsetsGeometry padding,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Colors.white, Color(0xFFF6FAFF)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD5E4F7)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF061329).withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 4.5,
            decoration: const BoxDecoration(
              gradient: AppColors.brandAccentGradient,
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }

  Widget _buildDesktopSplitLayout() {
    final String academicYear = AcademicYearHelper.getCurrentAcademicYear();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = constraints.maxWidth;
            final double photoWidth = (width * 0.64).clamp(520.0, width);
            final double formLeftInset = width * 0.545;

            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // 1. FOTO SEKOLAH ASLI FULL-BLEED DI SISI KIRI (tetap memakai aset asli)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: photoWidth,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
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

                      // Scrim terarah ringan di puncak & pekat di dasar agar foto gerbang tetap cerah
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const <double>[0.0, 0.25, 0.56, 0.82, 1.0],
                              colors: <Color>[
                                const Color(0xFF0B1F4B).withValues(alpha: 0.42),
                                const Color(0xFF0B1F4B).withValues(alpha: 0.06),
                                const Color(0xFF0B1F4B).withValues(alpha: 0.14),
                                const Color(0xFF081B45).withValues(alpha: 0.78),
                                const Color(0xFF061538).withValues(alpha: 0.94),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. PANEL KANAN BERGELOMBANG LENGKUNG + PITA BIRU VELORA + WATERMARK V HALUS
                const Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _VeloraLoginCurvedWavePainter(),
                    ),
                  ),
                ),

                // 3. IDENTITAS INSTITUSI DI SISI KIRI (Logo Asli + Nama Sekolah + Hak Cipta)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: width * 0.52,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(42, 30, 32, 30),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          // Pojok Kiri Atas: Logo VELORA Asli + Wordmark
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Image.asset(
                                'assets/app_logo.png',
                                width: 38,
                                height: 38,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Text(
                                  'V',
                                  style: AppTypography.pageTitle(
                                    fontSize: 24,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 11),
                              Text(
                                'VELORA',
                                style: AppTypography.pageTitle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.6,
                                  height: 1.1,
                                ).copyWith(
                                  shadows: const <Shadow>[
                                    Shadow(
                                      color: Color(0x52061329),
                                      blurRadius: 10,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          // Pojok Kiri Bawah: Tahun Ajaran, Nama Sekolah & Hak Cipta
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  'TAHUN AJARAN $academicYear',
                                  style: AppTypography.groupLabel(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFFD6EAFF),
                                    letterSpacing: 0.9,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'SMA Negeri 2 Tondano',
                                  style: AppTypography.pageTitle(
                                    fontSize: 29,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -0.35,
                                    height: 1.16,
                                  ).copyWith(
                                    shadows: const <Shadow>[
                                      Shadow(
                                        color: Color(0x52061329),
                                        blurRadius: 12,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Sistem Monitoring Kehadiran Siswa',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.body(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w400,
                                    color: Colors.white.withValues(alpha: 0.90),
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                // Garis Aksen Dwivarna VELORA (Sky Cyan + Cobalt)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Container(
                                      width: 22,
                                      height: 3,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF38BDF8),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      width: 14,
                                      height: 3,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1D63D8),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 11),
                                Text(
                                  '© ${DateTime.now().year} VELORA • SMA Negeri 2 Tondano',
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 4. FORM MASUK DI PANEL LENGKUNG KANAN (Email, Sandi & lainnya tetap sama)
                Positioned(
                  left: formLeftInset,
                  right: 0,
                  top: 0,
                  bottom: 0,
                  child: SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 36,
                          vertical: 32,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 392),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                'PORTAL AKUN VELORA',
                                style: AppTypography.groupLabel(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.cobalt,
                                  letterSpacing: 0.9,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'SELAMAT DATANG',
                                style: AppTypography.pageTitle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                  letterSpacing: 0.45,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Masuk menggunakan akun email sekolah yang terdaftar.',
                                style: AppTypography.supporting(
                                  fontSize: 13.5,
                                  color: AppTypography.inkMuted,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 28),
                              _buildLoginFormFields(isDesktop: true),
                              const SizedBox(height: 24),
                              const Divider(
                                height: 1,
                                color: Color(0xFFD5E3F5),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Kendala akses atau pendaftaran akun baru dapat menghubungi Tata Usaha / Administrator SMA Negeri 2 Tondano.',
                                style: AppTypography.bodyStyle(
                                  fontSize: 12,
                                  color: AppTypography.inkMuted,
                                  height: 1.48,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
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

                        // KARTU FORM LOGIN BERSIH (MOBILE / TABLET)
                        _buildCleanMobileLoginCard(
                          padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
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
                                'SELAMAT DATANG',
                                style: AppTypography.pageTitle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                  letterSpacing: 0.35,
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
                        const SizedBox(height: 20),

                        // FOOTER HAK CIPTA HALUS DI ATAS GRADIEN GELAP
                        Text(
                          '© ${DateTime.now().year} VELORA • SMA Negeri 2 Tondano',
                          textAlign: TextAlign.center,
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.80),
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

  @override
  Widget build(BuildContext context) {
    final bool enabled = !widget.isLoading;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        if (enabled && !_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: double.infinity,
        height: 50,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: enabled
              ? LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: _hovered
                      ? const <Color>[Color(0xFF103276), Color(0xFF1B57C4)]
                      : const <Color>[Color(0xFF0B1F4B), Color(0xFF10347A)],
                )
              : null,
          color: enabled
              ? null
              : const Color(0xFF0B1F4B).withValues(alpha: 0.65),
          boxShadow: enabled
              ? <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFF0B1F4B)
                        .withValues(alpha: _hovered ? 0.30 : 0.20),
                    blurRadius: _hovered ? 14 : 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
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
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pelukis kurva gelombang lengkung berlapis khas VELORA pada halaman Login Desktop:
/// menggabungkan foto asli gerbang sekolah di sisi kiri dengan panel masuk putih-biru
/// yang mengalir halus, pita biru Cobalt/Sky di puncak & dasar, serta watermark huruf V tipis.
class _VeloraLoginCurvedWavePainter extends CustomPainter {
  const _VeloraLoginCurvedWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // 1. Pita Gelombang Biru Transisi di Bagian Bawah-Tengah (menjembatani foto ke panel kanan)
    final Path bottomBridgeOuter = Path()
      ..moveTo(w * 0.27, h)
      ..cubicTo(
        w * 0.38,
        h * 0.94,
        w * 0.48,
        h * 0.87,
        w * 0.59,
        h * 0.77,
      )
      ..lineTo(w * 0.62, h)
      ..close();
    canvas.drawPath(
      bottomBridgeOuter,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: <Color>[Color(0xCC0D3C91), Color(0xD91D63D8)],
        ).createShader(Rect.fromLTWH(w * 0.27, h * 0.76, w * 0.36, h * 0.24)),
    );

    final Path bottomBridgeInner = Path()
      ..moveTo(w * 0.35, h)
      ..cubicTo(
        w * 0.45,
        h * 0.96,
        w * 0.52,
        h * 0.90,
        w * 0.60,
        h * 0.82,
      )
      ..lineTo(w * 0.62, h)
      ..close();
    canvas.drawPath(
      bottomBridgeInner,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: <Color>[Color(0xE60B2A6B), Color(0xE61554B5)],
        ).createShader(Rect.fromLTWH(w * 0.35, h * 0.82, w * 0.28, h * 0.18)),
    );

    // 2. Halo Lengkung Kaca Es Translucent di Tepi Kiri Panel Utama
    final Path haloCurve = Path()
      ..moveTo(w * 0.575, 0)
      ..cubicTo(
        w * 0.505,
        h * 0.17,
        w * 0.500,
        h * 0.42,
        w * 0.520,
        h * 0.62,
      )
      ..cubicTo(
        w * 0.533,
        h * 0.77,
        w * 0.528,
        h * 0.90,
        w * 0.520,
        h,
      )
      ..lineTo(w, h)
      ..lineTo(w, 0)
      ..close();
    canvas.drawPath(
      haloCurve,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomLeft,
          colors: <Color>[
            const Color(0xFFDBEAFE).withValues(alpha: 0.76),
            Colors.white.withValues(alpha: 0.62),
            const Color(0xFFBFDBFE).withValues(alpha: 0.58),
          ],
        ).createShader(Rect.fromLTWH(w * 0.50, 0, w * 0.50, h)),
    );

    // 3. Kurva Panel Kanan Utama (Putih Bersih -> Sapuan Biru Es Lembut)
    final Path mainPanel = Path()
      ..moveTo(w * 0.605, 0)
      ..cubicTo(
        w * 0.532,
        h * 0.18,
        w * 0.526,
        h * 0.42,
        w * 0.542,
        h * 0.64,
      )
      ..cubicTo(
        w * 0.553,
        h * 0.79,
        w * 0.548,
        h * 0.91,
        w * 0.542,
        h,
      )
      ..lineTo(w, h)
      ..lineTo(w, 0)
      ..close();

    canvas.save();
    canvas.clipPath(mainPanel);

    // Latar gradien putih-ke-biru-es yang terang & lega
    canvas.drawRect(
      Rect.fromLTWH(w * 0.50, 0, w * 0.50, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: <double>[0.0, 0.52, 1.0],
          colors: <Color>[
            Color(0xFFFFFFFF),
            Color(0xFFF5FAFF),
            Color(0xFFDCEBFF),
          ],
        ).createShader(Rect.fromLTWH(w * 0.52, 0, w * 0.48, h)),
    );

    // 4. Watermark Geometris Huruf 'V' Halus di Kanan Atas (vektor bersih, sangat redup)
    final double vx = w * 0.895;
    final double vy = h * 0.19;
    final double vs = (w * 0.13).clamp(110.0, 195.0);
    final Paint watermarkPaint = Paint()
      ..color = const Color(0xFF1554B5).withValues(alpha: 0.055)
      ..style = PaintingStyle.fill;
    final Path leftWing = Path()
      ..moveTo(vx - vs * 0.58, vy)
      ..lineTo(vx - vs * 0.25, vy)
      ..lineTo(vx + vs * 0.02, vy + vs * 0.72)
      ..lineTo(vx - vs * 0.18, vy + vs * 0.92)
      ..close();
    final Path rightWing = Path()
      ..moveTo(vx + vs * 0.20, vy)
      ..lineTo(vx + vs * 0.56, vy)
      ..lineTo(vx + vs * 0.04, vy + vs * 0.96)
      ..lineTo(vx - vs * 0.12, vy + vs * 0.70)
      ..close();
    canvas.drawPath(leftWing, watermarkPaint);
    canvas.drawPath(rightWing, watermarkPaint);

    // 5. Pita Gelombang Lengkung Biru VELORA di Bagian Atas Panel Kanan (lengkungan kubah halus)
    final Path topSoftArc = Path()
      ..moveTo(w * 0.54, h * 0.24)
      ..cubicTo(
        w * 0.65,
        h * 0.07,
        w * 0.82,
        h * 0.03,
        w,
        h * 0.115,
      )
      ..lineTo(w, 0)
      ..lineTo(w * 0.54, 0)
      ..close();
    canvas.drawPath(
      topSoftArc,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            const Color(0xFF93C5FD).withValues(alpha: 0.48),
            const Color(0xFF38BDF8).withValues(alpha: 0.34),
          ],
        ).createShader(Rect.fromLTWH(w * 0.54, 0, w * 0.46, h * 0.25)),
    );

    final Path topVibrantRibbon = Path()
      ..moveTo(w * 0.60, h * 0.145)
      ..cubicTo(
        w * 0.72,
        h * 0.035,
        w * 0.86,
        h * 0.025,
        w,
        h * 0.095,
      )
      ..lineTo(w, 0)
      ..lineTo(w * 0.60, 0)
      ..close();
    canvas.drawPath(
      topVibrantRibbon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[
            Color(0xFF38BDF8),
            Color(0xFF1D63D8),
            Color(0xFF0E3E94),
          ],
        ).createShader(Rect.fromLTWH(w * 0.60, 0, w * 0.40, h * 0.16)),
    );

    final Path topNavyCrown = Path()
      ..moveTo(w * 0.72, 0)
      ..cubicTo(
        w * 0.82,
        h * 0.02,
        w * 0.92,
        h * 0.035,
        w,
        h * 0.068,
      )
      ..lineTo(w, 0)
      ..close();
    canvas.drawPath(
      topNavyCrown,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[Color(0xFF0B1F4B), Color(0xFF1554B5)],
        ).createShader(Rect.fromLTWH(w * 0.72, 0, w * 0.28, h * 0.08)),
    );

    // 6. Pita Gelombang Biru VELORA di Pojok Kanan Bawah
    final Path bottomMistArc = Path()
      ..moveTo(w * 0.55, h)
      ..cubicTo(
        w * 0.68,
        h * 0.90,
        w * 0.84,
        h * 0.84,
        w,
        h * 0.76,
      )
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      bottomMistArc,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: <Color>[
            const Color(0xFFDBEAFE).withValues(alpha: 0.42),
            const Color(0xFF93C5FD).withValues(alpha: 0.35),
          ],
        ).createShader(Rect.fromLTWH(w * 0.55, h * 0.75, w * 0.45, h * 0.25)),
    );

    final Path bottomCobaltWave = Path()
      ..moveTo(w * 0.71, h)
      ..cubicTo(
        w * 0.82,
        h * 0.94,
        w * 0.92,
        h * 0.88,
        w,
        h * 0.82,
      )
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      bottomCobaltWave,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: <Color>[
            Color(0xFF38BDF8),
            Color(0xFF1D63D8),
            Color(0xFF0E45A5),
          ],
        ).createShader(Rect.fromLTWH(w * 0.71, h * 0.82, w * 0.29, h * 0.18)),
    );

    final Path bottomNavyWave = Path()
      ..moveTo(w * 0.81, h)
      ..cubicTo(
        w * 0.89,
        h * 0.96,
        w * 0.95,
        h * 0.92,
        w,
        h * 0.885,
      )
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      bottomNavyWave,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: <Color>[Color(0xFF0B1F4B), Color(0xFF1549A8)],
        ).createShader(Rect.fromLTWH(w * 0.81, h * 0.88, w * 0.19, h * 0.12)),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
  static const Color _bgSoft = Color(0xFFF8FAFC);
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

  Future<void> _sendResetLink() async {
    FocusScope.of(context).unfocus();
    final String email = _emailCtrl.text.trim();

    final String? validationError = EmailValidationHelper.validateFormat(
      email,
      rejectDomainTypo: true,
    );
    if (validationError != null) {
      setState(() => _errorText = validationError);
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
        borderRadius: BorderRadius.circular(14),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.lock_reset_rounded,
              color: _brightBlue,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Lupa Kata Sandi?',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.sectionTitle(
                fontSize: 16.5,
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
            Text(
              'Masukkan alamat email akun yang terdaftar untuk menerima tautan pengaturan ulang kata sandi.',
              style: AppTypography.supporting(
                fontSize: 13,
                color: AppTypography.inkMuted,
                height: 1.48,
              ),
            ),
            const SizedBox(height: 16),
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
                setState(() {
                  if (_errorText != null) _errorText = null;
                });
              },
              style: AppTypography.body(
                fontSize: 14,
                color: AppTypography.inkHeading,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                labelText: 'Email Terdaftar',
                hintText: 'Masukkan alamat email',
                errorText: _errorText,
                errorMaxLines: 3,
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
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _brightBlue, width: 1.6),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _dangerRed, width: 1.4),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _dangerRed, width: 1.6),
                ),
              ),
            ),
            Builder(
              builder: (_) {
                final EmailTypoSuggestion? resetTypo =
                    EmailValidationHelper.detectDomainTypo(_emailCtrl.text);
                if (resetTypo == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: const Color(0xFFFCD34D)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          resetTypo.message,
                          style: AppTypography.supporting(
                            fontSize: 11.5,
                            color: const Color(0xFF92400E),
                          ),
                        ),
                        const SizedBox(height: 5),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0xFFFEF3C7),
                            foregroundColor: const Color(0xFF92400E),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: _isSending
                              ? null
                              : () {
                                  setState(() {
                                    _emailCtrl.text = resetTypo.suggestedEmail;
                                    _emailCtrl.selection =
                                        TextSelection.collapsed(
                                      offset: _emailCtrl.text.length,
                                    );
                                    _errorText = null;
                                  });
                                },
                          icon: const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 13,
                          ),
                          label: Text(
                            'Perbaiki ke ${resetTypo.suggestedEmail}',
                            style: AppTypography.subtitle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSending ? null : () => Navigator.of(context).pop(false),
          child: Text(
            'Batal',
            style: AppTypography.subtitle(
              color: AppTypography.inkMuted,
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
            style: AppTypography.button(fontSize: 13.5, color: Colors.white),
          ),
        ),
      ],
    );
  }
}
