import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/theme/app_typography.dart';
import '../../widgets/common/responsive_container.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _oldPassCtrl = TextEditingController();
  final TextEditingController _newPassCtrl = TextEditingController();
  final TextEditingController _confirmPassCtrl = TextEditingController();

  bool _obscureOld = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;
  bool _isSendingReset = false;

  String? _oldPasswordServerError;
  String? _newPasswordServerError;
  String? _bannerError;

  @override
  void dispose() {
    _oldPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  InputDecoration _buildDecoration({
    required String label,
    required String hint,
    required bool obscure,
    required VoidCallback onToggleObscure,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: AppTypography.supporting(
        fontSize: 13.5,
        color: AppTypography.inkHint,
      ),
      labelStyle: AppTypography.supporting(
        fontSize: 13.5,
        color: AppTypography.inkMuted,
        fontWeight: FontWeight.w400,
      ),
      floatingLabelStyle: AppTypography.subtitle(
        fontSize: 13,
        color: _navyDark,
        fontWeight: FontWeight.w500,
      ),
      prefixIcon: const Icon(
        Icons.lock_outline_rounded,
        size: 19,
        color: _navyDark,
      ),
      suffixIcon: IconButton(
        tooltip: obscure ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
        icon: Icon(
          obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 19,
          color: const Color(0xFF64748B),
        ),
        onPressed: onToggleObscure,
      ),
      filled: true,
      fillColor: _bgSoft,
      isDense: true,
      errorMaxLines: 2,
      errorStyle: const TextStyle(
        color: _dangerRed,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
        borderSide: const BorderSide(color: _navyDark, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _dangerRed, width: 1.4),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _dangerRed, width: 1.8),
      ),
    );
  }

  String? _validateOldPassword(String? value) {
    if (_oldPasswordServerError != null) return _oldPasswordServerError;
    if ((value ?? '').trim().isEmpty) {
      return 'Kata sandi lama wajib diisi';
    }
    return null;
  }

  String? _validateNewPassword(String? value) {
    if (_newPasswordServerError != null) return _newPasswordServerError;
    final String val = (value ?? '').trim();
    if (val.isEmpty) {
      return 'Kata sandi baru wajib diisi';
    }
    if (val.length < 6) {
      return 'Kata sandi baru minimal 6 karakter';
    }
    if (val == _oldPassCtrl.text.trim()) {
      return 'Kata sandi baru tidak boleh sama dengan kata sandi lama';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    final String val = (value ?? '').trim();
    if (val.isEmpty) {
      return 'Konfirmasi kata sandi baru wajib diisi';
    }
    if (val != _newPassCtrl.text.trim()) {
      return 'Konfirmasi kata sandi baru tidak cocok';
    }
    return null;
  }

  Future<void> _handleChangePassword() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _oldPasswordServerError = null;
      _newPasswordServerError = null;
      _bannerError = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() {
        _bannerError = 'Periksa kembali kolom yang bertanda merah.';
      });
      return;
    }

    final User? user = FirebaseAuth.instance.currentUser;
    final String email = (user?.email ?? '').trim();
    if (user == null || email.isEmpty) {
      setState(() {
        _bannerError =
            'Sesi akun tidak ditemukan. Silakan keluar lalu masuk kembali.';
      });
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final AuthCredential credential = EmailAuthProvider.credential(
        email: email,
        password: _oldPassCtrl.text.trim(),
      );
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(_newPassCtrl.text.trim());

      if (!mounted) return;
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Kata sandi baru berhasil disimpan.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      String? oldErr;
      String? newErr;
      String banner = 'Gagal memperbarui kata sandi. Silakan coba lagi.';

      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
          oldErr = 'Kata sandi lama tidak sesuai';
          banner = 'Periksa kembali kata sandi lama yang Anda masukkan.';
          break;
        case 'weak-password':
          newErr = 'Kata sandi baru terlalu lemah. Gunakan minimal 6 karakter.';
          banner = 'Periksa kembali kata sandi baru yang Anda masukkan.';
          break;
        case 'requires-recent-login':
          banner =
              'Sesi masuk Anda sudah terlalu lama. Silakan keluar lalu masuk kembali.';
          break;
        case 'too-many-requests':
          banner =
              'Terlalu banyak percobaan. Silakan tunggu beberapa saat lalu coba lagi.';
          break;
        case 'network-request-failed':
          banner = 'Koneksi internet terputus, silakan coba lagi.';
          break;
        default:
          banner = 'Gagal memperbarui kata sandi. Silakan coba lagi.';
      }

      setState(() {
        _isSubmitting = false;
        _oldPasswordServerError = oldErr;
        _newPasswordServerError = newErr;
        _bannerError = banner;
      });
      _formKey.currentState?.validate();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _bannerError = 'Terjadi kesalahan saat menyimpan kata sandi baru.';
      });
    }
  }

  Future<void> _handleSendResetLink() async {
    final User? user = FirebaseAuth.instance.currentUser;
    final String email = (user?.email ?? '').trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Alamat Email akun tidak tersedia.',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
      return;
    }

    setState(() => _isSendingReset = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      setState(() => _isSendingReset = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Tautan pengaturan ulang kata sandi telah dikirim ke $email.',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isSendingReset = false);
      final String msg = e.code == 'network-request-failed'
          ? 'Koneksi internet terputus, silakan coba lagi.'
          : 'Gagal mengirim tautan ke Email. Silakan coba beberapa saat lagi.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(msg, style: const TextStyle(color: Colors.white)),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSendingReset = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Gagal mengirim tautan ke Email. Silakan coba lagi.',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final String accountEmail =
        FirebaseAuth.instance.currentUser?.email ?? '-';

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
        title: Text(
          'Ubah Kata Sandi',
          style: AppTypography.pageTitle(color: Colors.white),
        ),
      ),
      body: ResponsiveContainer(
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            color: _brightBlue,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Keamanan Akun',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: _navyDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                accountEmail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Masukkan kata sandi lama Anda untuk verifikasi, kemudian tentukan kata sandi baru minimal 6 karakter.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF475569),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (_bannerError != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: _dangerRed,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _bannerError!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _dangerRed,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // 1. Kata Sandi Lama
                    TextFormField(
                      controller: _oldPassCtrl,
                      enabled: !_isSubmitting,
                      obscureText: _obscureOld,
                      decoration: _buildDecoration(
                        label: 'Kata Sandi Lama',
                        hint: 'Masukkan kata sandi saat ini',
                        obscure: _obscureOld,
                        onToggleObscure: () =>
                            setState(() => _obscureOld = !_obscureOld),
                      ),
                      validator: _validateOldPassword,
                      onChanged: (_) {
                        if (_oldPasswordServerError != null ||
                            _bannerError != null) {
                          setState(() {
                            _oldPasswordServerError = null;
                            _bannerError = null;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),

                    // 2. Kata Sandi Baru
                    TextFormField(
                      controller: _newPassCtrl,
                      enabled: !_isSubmitting,
                      obscureText: _obscureNew,
                      decoration: _buildDecoration(
                        label: 'Kata Sandi Baru',
                        hint: 'Minimal 6 karakter',
                        obscure: _obscureNew,
                        onToggleObscure: () =>
                            setState(() => _obscureNew = !_obscureNew),
                      ),
                      validator: _validateNewPassword,
                      onChanged: (_) {
                        if (_newPasswordServerError != null ||
                            _bannerError != null) {
                          setState(() {
                            _newPasswordServerError = null;
                            _bannerError = null;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),

                    // 3. Konfirmasi Kata Sandi Baru
                    TextFormField(
                      controller: _confirmPassCtrl,
                      enabled: !_isSubmitting,
                      obscureText: _obscureConfirm,
                      decoration: _buildDecoration(
                        label: 'Konfirmasi Kata Sandi Baru',
                        hint: 'Ulangi kata sandi baru',
                        obscure: _obscureConfirm,
                        onToggleObscure: () => setState(
                          () => _obscureConfirm = !_obscureConfirm,
                        ),
                      ),
                      validator: _validateConfirmPassword,
                      onChanged: (_) {
                        if (_bannerError != null) {
                          setState(() => _bannerError = null);
                        }
                      },
                    ),
                    const SizedBox(height: 20),

                    // Tombol Utama: SIMPAN KATA SANDI BARU
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _navyDark,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 50),
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed:
                            _isSubmitting ? null : _handleChangePassword,
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.2,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline, size: 20),
                        label: Text(
                          _isSubmitting
                              ? 'MENYIMPAN...'
                              : 'SIMPAN KATA SANDI BARU',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Cadangan Lupa Kata Sandi Lama
            TextButton.icon(
              onPressed:
                  (_isSubmitting || _isSendingReset) ? null : _handleSendResetLink,
              style: TextButton.styleFrom(
                foregroundColor: _brightBlue,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              icon: _isSendingReset
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _brightBlue,
                      ),
                    )
                  : const Icon(Icons.mail_outline_rounded, size: 17),
              label: const Text(
                'Lupa kata sandi lama? Kirim tautan ke Email',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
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
