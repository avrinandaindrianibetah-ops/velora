import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'academic_calendar_service.dart';

/// Metadata dokumen PDF resmi SMA Negeri 2 Tondano yang dapat diverifikasi via QR / Kode.
class IssuedDocumentStamp {
  final String docCode; // Contoh: VLRDOC-20260818-A1B2C3
  final String documentType;
  final String title;
  final String issuedBy;
  final String issuedDateKey;
  final String signature; // HMAC-SHA256 12 char
  final String qrPayload; // VLRDOC1|<docCode>|<type>|<dateKey>|<hmac12>

  const IssuedDocumentStamp({
    required this.docCode,
    required this.documentType,
    required this.title,
    required this.issuedBy,
    required this.issuedDateKey,
    required this.signature,
    required this.qrPayload,
  });

  factory IssuedDocumentStamp.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    return IssuedDocumentStamp(
      docCode: (d['doc_code'] ?? doc.id).toString().trim(),
      documentType: (d['document_type'] ?? 'Laporan Resmi').toString().trim(),
      title: (d['title'] ?? '-').toString().trim(),
      issuedBy: (d['issued_by'] ?? 'VELORA').toString().trim(),
      issuedDateKey: (d['issued_date_key'] ?? '').toString().trim(),
      signature: (d['signature'] ?? '').toString().trim(),
      qrPayload: (d['qr_payload'] ?? '').toString().trim(),
    );
  }
}

class DocumentVerificationResult {
  final bool isValid;
  final String message;
  final IssuedDocumentStamp? document;

  const DocumentVerificationResult({
    required this.isValid,
    required this.message,
    this.document,
  });
}

/// Layanan Stempel & Verifikasi Keaslian Dokumen PDF Resmi VELORA (HMAC-SHA256 + Firestore).
class DocumentAuthenticityService {
  DocumentAuthenticityService._();

  static const String collectionName = 'issued_documents';
  static const String _prefix = 'VLRDOC1';
  static const String _secret = 'VELORA_SMAN2_TONDANO_DOC_VERIFY_V1_2026';

  static String _hmac12(String core) {
    final Hmac hmac = Hmac(sha256, utf8.encode(_secret));
    return hmac.convert(utf8.encode(core)).toString().substring(0, 12).toUpperCase();
  }

  /// Membuat stempel dokumen unik bertanda tangan kriptografi (pure & deterministik per input).
  static IssuedDocumentStamp createStamp({
    required String documentType,
    required String title,
    required String issuedBy,
    DateTime? issuedAt,
  }) {
    final DateTime dt = issuedAt ?? AcademicCalendarService.nowWita();
    final String dateKey =
        AcademicCalendarService.formatWitaDateKey(dt, alreadyWita: true);
    final String compactDate = dateKey.replaceAll('-', '');
    final String entropy =
        '$documentType|$title|$issuedBy|${dt.millisecondsSinceEpoch}';
    final String shortHash = sha256
        .convert(utf8.encode(entropy))
        .toString()
        .substring(0, 6)
        .toUpperCase();
    final String docCode = 'VLRDOC-$compactDate-$shortHash';
    final String cleanType = documentType.trim().replaceAll('|', ' ');
    final String core = '$_prefix|$docCode|$cleanType|$dateKey';
    final String sig = _hmac12(core);
    final String qrPayload = '$core|$sig';

    return IssuedDocumentStamp(
      docCode: docCode,
      documentType: cleanType,
      title: title.trim(),
      issuedBy: issuedBy.trim(),
      issuedDateKey: dateKey,
      signature: sig,
      qrPayload: qrPayload,
    );
  }

  /// Memverifikasi keaslian token QR (`VLRDOC1|...`) secara offline (kriptografi HMAC).
  static DocumentVerificationResult verifyQrPayloadOffline(String raw) {
    final List<String> parts = raw.trim().split('|');
    if (parts.length != 5 || parts[0] != _prefix) {
      return const DocumentVerificationResult(
        isValid: false,
        message: 'Format QR bukan stempel verifikasi dokumen resmi VELORA.',
      );
    }
    final String docCode = parts[1].trim();
    final String docType = parts[2].trim();
    final String dateKey = parts[3].trim();
    final String providedSig = parts[4].trim().toUpperCase();
    final String expectedSig = _hmac12('$_prefix|$docCode|$docType|$dateKey');
    if (providedSig != expectedSig) {
      return const DocumentVerificationResult(
        isValid: false,
        message: 'Tanda tangan kriptografi dokumen tidak cocok (kemungkinan dipalsukan).',
      );
    }

    return DocumentVerificationResult(
      isValid: true,
      message: 'Tanda tangan digital dokumen sah dan diterbitkan oleh sistem VELORA.',
      document: IssuedDocumentStamp(
        docCode: docCode,
        documentType: docType,
        title: docType,
        issuedBy: 'SMA Negeri 2 Tondano',
        issuedDateKey: dateKey,
        signature: providedSig,
        qrPayload: raw.trim(),
      ),
    );
  }

  /// Mendaftarkan stempel dokumen ke koleksi Firestore `issued_documents` (non-blocking safe).
  static Future<void> registerStampInFirestore(
    IssuedDocumentStamp stamp,
  ) async {
    try {
      await FirebaseFirestore.instance
          .collection(collectionName)
          .doc(stamp.docCode)
          .set(<String, dynamic>{
        'doc_code': stamp.docCode,
        'document_type': stamp.documentType,
        'title': stamp.title,
        'issued_by': stamp.issuedBy,
        'issued_date_key': stamp.issuedDateKey,
        'signature': stamp.signature,
        'qr_payload': stamp.qrPayload,
        'created_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Memverifikasi dokumen baik dari QR payload lengkap (`VLRDOC1|...`) maupun
  /// kode dokumen manual (`VLRDOC-YYYYMMDD-XXXXXX`) melalui registri Firestore.
  static Future<DocumentVerificationResult> verifyCodeOrQr(String input) async {
    final String clean = input.trim();
    if (clean.isEmpty) {
      return const DocumentVerificationResult(
        isValid: false,
        message: 'Masukkan kode dokumen atau pindai QR verifikasi.',
      );
    }

    if (clean.startsWith('$_prefix|')) {
      final DocumentVerificationResult offline = verifyQrPayloadOffline(clean);
      if (!offline.isValid || offline.document == null) return offline;
      try {
        final DocumentSnapshot<Map<String, dynamic>> doc =
            await FirebaseFirestore.instance
                .collection(collectionName)
                .doc(offline.document!.docCode)
                .get()
                .timeout(const Duration(seconds: 4));
        if (doc.exists) {
          return DocumentVerificationResult(
            isValid: true,
            message:
                'Dokumen TERVERIFIKASI ASLI di registri server SMA Negeri 2 Tondano.',
            document: IssuedDocumentStamp.fromDoc(doc),
          );
        }
        return DocumentVerificationResult(
          isValid: false,
          message:
              'Format QR valid, namun kode dokumen "${offline.document!.docCode}" tidak terdaftar atau telah dicabut dari registri server.',
          document: offline.document,
        );
      } catch (_) {}
      return DocumentVerificationResult(
        isValid: true,
        message:
            'Tanda tangan kriptografi QR sah (verifikasi offline — server registri tidak terjangkau).',
        document: offline.document,
      );
    }

    // Pencarian kode dokumen manual di Firestore
    final String upperCode = clean.toUpperCase();
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await FirebaseFirestore
          .instance
          .collection(collectionName)
          .doc(upperCode)
          .get()
          .timeout(const Duration(seconds: 5));
      if (!doc.exists) {
        return DocumentVerificationResult(
          isValid: false,
          message:
              'Kode dokumen "$upperCode" tidak ditemukan pada registri resmi SMA Negeri 2 Tondano.',
        );
      }
      return DocumentVerificationResult(
        isValid: true,
        message:
            'Dokumen TERVERIFIKASI ASLI pada registri resmi SMA Negeri 2 Tondano.',
        document: IssuedDocumentStamp.fromDoc(doc),
      );
    } catch (e) {
      return DocumentVerificationResult(
        isValid: false,
        message: 'Gagal menghubungi registri verifikasi: $e',
      );
    }
  }
}
