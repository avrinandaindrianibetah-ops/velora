import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Helper terpusat untuk membaca field identitas pengguna dari koleksi Firestore `users`
/// secara kompatibel lintas semua variasi nama field VELORA (`nama_lengkap`, `nama`,
/// `nisn_nip`, `nis_nip`, `nisn`, `nip`, dst.).
class UserFieldHelper {
  UserFieldHelper._();

  static String _firstNonEmpty(List<dynamic> candidates) {
    for (final dynamic raw in candidates) {
      final String val = (raw ?? '').toString().trim();
      if (val.isNotEmpty && val != '-' && val.toLowerCase() != 'null') {
        return val;
      }
    }
    return '';
  }

  /// Mengekstrak nama lengkap asli pengguna dari dokumen `users` Firestore.
  static String extractDisplayName(
    Map<String, dynamic> data, {
    String fallback = 'Pengguna',
  }) {
    final String direct = _firstNonEmpty(<dynamic>[
      data['nama_lengkap'],
      data['namaLengkap'],
      data['nama'],
      data['full_name'],
      data['fullName'],
      data['displayName'],
      data['display_name'],
      data['userName'],
      data['name'],
    ]);
    if (direct.isNotEmpty) return direct;

    final String email = (data['email'] ?? '').toString().trim();
    if (email.contains('@')) {
      final String prefix = email.split('@').first.trim();
      if (prefix.isNotEmpty) return prefix;
    }
    return fallback;
  }

  /// Mengekstrak NISN / NIP / ID pengguna dari dokumen `users` Firestore.
  static String extractIdentifier(
    Map<String, dynamic> data, {
    String fallback = '-',
  }) {
    final String id = _firstNonEmpty(<dynamic>[
      data['nisn_nip'],
      data['nis_nip'],
      data['nisn'],
      data['nip'],
      data['nis'],
      data['nim'],
    ]);
    return id.isNotEmpty ? id : fallback;
  }

  /// Mengekstrak status aktif akun pengguna (`true` bila status akun maupun status akademik bukan Nonaktif/Lulus).
  static bool isActiveAccount(Map<String, dynamic> data) {
    bool isInactive(dynamic raw) {
      final String s = (raw ?? '').toString().trim().toLowerCase();
      return s == 'nonaktif' || s == 'lulus';
    }

    if (isInactive(data['status_akun'])) return false;
    if (isInactive(data['status_akademik'])) return false;
    if (isInactive(data['status'])) return false;
    return true;
  }

  /// Mengambil nama lengkap pengguna yang sedang login dari `users/{uid}` (fallback ke displayName / email).
  static Future<String> fetchCurrentActorName({
    String fallback = 'Administrator',
  }) async {
    User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {
      return fallback;
    }
    if (user == null) return fallback;
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await FirebaseFirestore
          .instance
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 4));
      if (doc.exists && doc.data() != null) {
        final String resolved = extractDisplayName(doc.data()!, fallback: '');
        if (resolved.isNotEmpty) return resolved;
      }
    } catch (_) {}
    final String authName = (user.displayName ?? '').trim();
    if (authName.isNotEmpty) return authName;
    final String email = (user.email ?? '').trim();
    if (email.contains('@')) return email.split('@').first;
    return fallback;
  }
}
