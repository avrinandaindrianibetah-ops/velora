import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Data hasil verifikasi QR Kartu Pelajar Digital SMA Negeri 2 Tondano.
class StudentIdCardPayload {
  final String uid;
  final String nisn;
  final String kelas;
  final String nama;
  final String signature;

  const StudentIdCardPayload({
    required this.uid,
    required this.nisn,
    required this.kelas,
    required this.nama,
    required this.signature,
  });
}

class StudentIdQrVerificationResult {
  final bool isValid;
  final String? errorMessage;
  final StudentIdCardPayload? data;

  const StudentIdQrVerificationResult._({
    required this.isValid,
    this.errorMessage,
    this.data,
  });

  factory StudentIdQrVerificationResult.valid(StudentIdCardPayload data) =>
      StudentIdQrVerificationResult._(isValid: true, data: data);

  factory StudentIdQrVerificationResult.invalid(String message) =>
      StudentIdQrVerificationResult._(isValid: false, errorMessage: message);
}

/// Layanan pembuat dan pemverifikasi token QR Kartu Pelajar Digital (`VLRID1|...`)
/// menggunakan HMAC-SHA256 agar tidak dapat dipalsukan saat pemindaian gerbang piket.
class StudentIdCardService {
  StudentIdCardService._();

  static const String _prefix = 'VLRID1';
  static const String _hmacSecret = 'VELORA_SMAN2_TONDANO_STUDENT_ID_V1_2026';

  static String _sanitizeSegment(String raw) {
    return raw.trim().replaceAll('|', ' ').replaceAll('\n', ' ');
  }

  static String _computeSignature(String core) {
    final Hmac hmac = Hmac(sha256, utf8.encode(_hmacSecret));
    final Digest digest = hmac.convert(utf8.encode(core));
    return digest.toString().substring(0, 12).toUpperCase();
  }

  /// Menghasilkan payload QR bertanda tangan kriptografi:
  /// `VLRID1|<uid>|<nisn>|<kelas>|<nama>|<hmac12>`
  static String generateIdQrPayload({
    required String uid,
    required String nisn,
    required String kelas,
    required String nama,
  }) {
    final String cleanUid = _sanitizeSegment(uid);
    final String cleanNisn = _sanitizeSegment(nisn.isEmpty ? '-' : nisn);
    final String cleanKelas = _sanitizeSegment(kelas.isEmpty ? '-' : kelas);
    final String cleanNama = _sanitizeSegment(nama.isEmpty ? 'Siswa' : nama);
    final String core =
        '$_prefix|$cleanUid|$cleanNisn|$cleanKelas|$cleanNama';
    final String sig = _computeSignature(core);
    return '$core|$sig';
  }

  /// Memverifikasi keaslian QR Kartu Pelajar Digital saat dipindai oleh Guru Piket / Admin.
  static StudentIdQrVerificationResult verifyIdQrPayload(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return StudentIdQrVerificationResult.invalid(
        'Kode QR Kartu Pelajar kosong.',
      );
    }
    final List<String> parts = trimmed.split('|');
    if (parts.length != 6 || parts[0] != _prefix) {
      return StudentIdQrVerificationResult.invalid(
        'Format QR bukan Kartu Pelajar Digital VELORA yang sah.',
      );
    }

    final String uid = parts[1].trim();
    final String nisn = parts[2].trim();
    final String kelas = parts[3].trim();
    final String nama = parts[4].trim();
    final String providedSig = parts[5].trim().toUpperCase();

    if (uid.isEmpty || nama.isEmpty) {
      return StudentIdQrVerificationResult.invalid(
        'Data identitas siswa pada QR tidak lengkap.',
      );
    }

    final String core = '$_prefix|$uid|$nisn|$kelas|$nama';
    final String expectedSig = _computeSignature(core);
    if (providedSig != expectedSig) {
      return StudentIdQrVerificationResult.invalid(
        'Tanda tangan keamanan Kartu Pelajar tidak valid atau telah diubah.',
      );
    }

    return StudentIdQrVerificationResult.valid(
      StudentIdCardPayload(
        uid: uid,
        nisn: nisn,
        kelas: kelas,
        nama: nama,
        signature: providedSig,
      ),
    );
  }
}
