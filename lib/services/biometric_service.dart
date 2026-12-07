import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricService {
  static final LocalAuthentication _auth = LocalAuthentication();
  static const String _prefBiometricKey = 'velora_biometric_enabled';

  /// Check if the device has biometric hardware and is enrolled.
  static Future<bool> isBiometricAvailable() async {
    if (kIsWeb) return false;
    try {
      final bool canAuthenticateWithBiometrics = await _auth.canCheckBiometrics;
      final bool canAuthenticate =
          canAuthenticateWithBiometrics || await _auth.isDeviceSupported();
      return canAuthenticate;
    } catch (e) {
      debugPrint('Biometric check error: $e');
      return false;
    }
  }

  /// Get the user's preference for biometric login.
  static Future<bool> isBiometricEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_prefBiometricKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Set the user's preference for biometric login.
  static Future<void> setBiometricEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefBiometricKey, enabled);
    } catch (_) {}
  }

  /// Authenticate the user using biometrics.
  static Future<bool> authenticate({String reason = 'Gunakan Sidik Jari atau Face ID untuk masuk ke Velora'}) async {
    if (kIsWeb) return false;
    try {
      final bool didAuthenticate = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      return didAuthenticate;
    } catch (e) {
      debugPrint('Biometric authentication error: $e');
      return false;
    }
  }
}