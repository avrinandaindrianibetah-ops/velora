import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/device_binding_service.dart';
import '../services/notification_service.dart';
import '../services/security_settings_service.dart';
import '../widgets/responsive_container.dart';

class _LoginAccessResult {
  final bool allowed;
  final String? blockedTitle;
  final String? blockedMessage;
  final IconData blockedIcon;

  const _LoginAccessResult.allow()
      : allowed = true,
        blockedTitle = null,
        blockedMessage = null,
        blockedIcon = Icons.check_circle_outline;

  const _LoginAccessResult.block({
    required String title,
    required String message,
    this.blockedIcon = Icons.phonelink_lock,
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
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;

  static const Color navyBlue = Color(0xFF0B1F4B);
  static const Color brightBlue = Color(0xFF1E5AA8);
  static const Color tealColor = Color(0xFF1B8A9E);
  static const Color bgLight = Color(0xFFF2F5FA);
  static const Color dangerRed = Color(0xFFDC2626);

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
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

  /// Memverifikasi status akun siswa (`Aktif` vs `Lulus`/`Nonaktif`) serta penguncian perangkat.
  Future<_LoginAccessResult> _verifyRoleAndHardwareBinding(
    User user,
    CurrentDeviceInfo currentDevice,
    String identifier,
  ) async {
    try {
      final SecuritySettings securitySettings =
          await SecuritySettingsService.fetchSettings();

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

      // Role Admin, Guru & Operator: Bebas masuk dari platform apa saja tanpa batas perangkat
      if (role == 'admin' || role == 'guru' || role == 'operator') {
        return const _LoginAccessResult.allow();
      }

      // Role Siswa: Hanya diizinkan melalui perangkat seluler (Android atau iPhone/iOS)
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

      // Jika penguncian perangkat siswa dinonaktifkan oleh Admin, lewati validasi batas perangkat
      if (!securitySettings.deviceBindingEnabled) {
        await userRef.set({
          'last_login': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        return const _LoginAccessResult.allow();
      }

      // Role Siswa: Validasi batas perangkat dinamis dari settings/security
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
    } catch (_) {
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

  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus();

    final String inputUser = _emailController.text.trim();
    final String password = _passwordController.text.trim();

    if (inputUser.isEmpty || password.isEmpty) {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama pengguna dan kata sandi tidak boleh kosong.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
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
          currentDevice,
          inputUser,
        );

        if (!accessResult.allowed) {
          NotificationService.stopListening();
          await FirebaseAuth.instance.signOut();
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
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();

      String errorMessage = 'Gagal masuk ke akun. Silakan coba lagi.';
      if (e.code == 'user-not-found' ||
          e.code == 'invalid-credential' ||
          e.code == 'wrong-password') {
        errorMessage = 'Nama pengguna atau kata sandi tidak sesuai';
      } else if (e.code == 'invalid-email') {
        errorMessage = 'Format nama pengguna tidak valid';
      } else if (e.code == 'user-disabled') {
        errorMessage =
            'Akun ini sedang dinonaktifkan. Hubungi Admin sekolah.';
      } else if (e.code == 'too-many-requests') {
        errorMessage =
            'Terlalu banyak percobaan masuk. Silakan coba beberapa saat lagi.';
      } else if (e.code == 'network-request-failed') {
        errorMessage = 'Koneksi internet terputus, silakan coba lagi';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.redAccent,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Terjadi kendala saat masuk. Periksa koneksi internet lalu coba lagi.',
          ),
          backgroundColor: Colors.redAccent,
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

  // Menampilkan logo aplikasi dari assets dengan pengaman fallback otomatis
  Widget _buildAppLogo() {
    return Container(
      width: 92,
      height: 92,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: brightBlue.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Image.asset(
          'assets/app_logo.png',
          width: 92,
          height: 92,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return Image.asset(
              'assets/app_icon.png',
              width: 92,
              height: 92,
              fit: BoxFit.cover,
              errorBuilder: (context, err, stack) {
                return Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [navyBlue, brightBlue, tealColor],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: const Center(
                    child: Text(
                      'V',
                      style: TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isFormFilled = _emailController.text.trim().isNotEmpty &&
        _passwordController.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: bgLight,
      body: SafeArea(
        child: Center(
          child: ResponsiveContainer(
            maxWidth: 460,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 28.0,
                vertical: 24.0,
              ),
              child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo Baru Aplikasi VELORA
                _buildAppLogo(),
                const SizedBox(height: 16),
                const Text(
                  'VELORA',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: navyBlue,
                    letterSpacing: 2.0,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Pemantauan Kehadiran SMA Negeri 2 Tondano',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 40),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 28,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Kolom 1: Nama Pengguna
                      TextField(
                        controller: _emailController,
                        onChanged: (_) => setState(() {}),
                        keyboardType: TextInputType.emailAddress,
                        style: const TextStyle(fontSize: 15, color: navyBlue),
                        decoration: InputDecoration(
                          labelText: 'Nama Pengguna',
                          labelStyle: const TextStyle(
                            color: Color(0xFF475569),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                          floatingLabelStyle: const TextStyle(
                            color: Color(0xFF0B2454),
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                          hintText: 'Masukkan nama pengguna',
                          hintStyle: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 14,
                          ),
                          prefixIcon: const Icon(
                            Icons.person_outline,
                            color: Color(0xFF0B2454),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF3F6FC),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFF0B2454),
                              width: 1.6,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Kolom 2: Kata Sandi
                      TextField(
                        controller: _passwordController,
                        onChanged: (_) => setState(() {}),
                        obscureText: _obscurePassword,
                        style: const TextStyle(fontSize: 15, color: navyBlue),
                        decoration: InputDecoration(
                          labelText: 'Kata Sandi',
                          labelStyle: const TextStyle(
                            color: Color(0xFF475569),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                          floatingLabelStyle: const TextStyle(
                            color: Color(0xFF0B2454),
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                          hintText: 'Masukkan kata sandi',
                          hintStyle: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 14,
                          ),
                          prefixIcon: const Icon(
                            Icons.lock_outline,
                            color: Color(0xFF0B2454),
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: const Color(0xFF94A3B8),
                              size: 20,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF3F6FC),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFF0B2454),
                              width: 1.6,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 36),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isFormFilled
                                ? navyBlue
                                : const Color(0xFF94A3B8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: isFormFilled ? 2 : 0,
                          ),
                          onPressed: _isLoading ? null : _handleLogin,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Text(
                                  'MASUK',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Copyright © 2026 VELORA',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF94A3B8),
                    fontWeight: FontWeight.w500,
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