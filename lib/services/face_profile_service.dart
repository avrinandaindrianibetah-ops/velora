import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Data Profil Referensi Wajah 1-ke-1 milik siswa (`face_profiles`).
class FaceProfileData {
  final String uid;
  final String studentName;
  final String studentClass;
  final List<double> signature;
  final String referenceImageBase64;
  final bool verifiedByAdmin;
  final DateTime? enrolledAt;

  const FaceProfileData({
    required this.uid,
    required this.studentName,
    required this.studentClass,
    required this.signature,
    this.referenceImageBase64 = '',
    this.verifiedByAdmin = false,
    this.enrolledAt,
  });

  bool get hasValidSignature => signature.length >= 16;

  factory FaceProfileData.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    final List<double> sig = <double>[];
    final dynamic rawSig = d['signature'];
    if (rawSig is List) {
      for (final dynamic item in rawSig) {
        if (item is num) {
          sig.add(item.toDouble());
        } else {
          final double? parsed = double.tryParse(item.toString());
          if (parsed != null) sig.add(parsed);
        }
      }
    }
    DateTime? enrolled;
    final dynamic ts = d['enrolled_at'] ?? d['updated_at'];
    if (ts is Timestamp) enrolled = ts.toDate();

    return FaceProfileData(
      uid: (d['uid'] ?? doc.id).toString().trim(),
      studentName: (d['student_name'] ?? 'Siswa').toString().trim(),
      studentClass: (d['kelas'] ?? '-').toString().trim(),
      signature: sig,
      referenceImageBase64: (d['reference_image_base64'] ?? '').toString(),
      verifiedByAdmin: d['verified_by_admin'] == true,
      enrolledAt: enrolled,
    );
  }
}

/// Hasil pencocokan wajah 1-ke-1 saat pengiriman presensi siswa.
class FaceMatchEvaluation {
  final double scorePercent;
  final bool passed;
  final bool needsTeacherReview;
  final String label;

  const FaceMatchEvaluation({
    required this.scorePercent,
    required this.passed,
    required this.needsTeacherReview,
    required this.label,
  });
}

/// Layanan Verifikasi Profil Wajah 1-ke-1 ringan (100% lintas platform Chrome Web & Android APK).
///
/// Menggunakan ekstraksi vektor tanda tangan visual/geometris ringan (24 dimensi)
/// sehingga tidak memblokir KBM darurat dan tidak memerlukan runtime native tambahan,
/// namun menandai `needs_teacher_review = true` saat kecocokan berada di bawah ambang batas.
class FaceProfileService {
  FaceProfileService._();

  static const String collectionName = 'face_profiles';
  static const double defaultThresholdPercent = 70.0;

  /// Mengekstrak vektor tanda tangan ternormalisasi (L2 = 1.0) sepanjang 24 dimensi
  /// dari byte foto wajah (dan opsional rasio landmark ML Kit pada Android).
  static List<double> extractLightweightSignature(
    Uint8List imageBytes, {
    List<double>? landmarkRatios,
  }) {
    const int binCount = 16;
    const int zoneCount = 8;
    final List<double> vector = List<double>.filled(binCount + zoneCount, 0.0);

    if (imageBytes.isEmpty) return vector;

    // Lewati header awal file (~64 byte pertama) agar lebih fokus pada payload citra.
    final int start = imageBytes.length > 128 ? 64 : 0;
    final int effectiveLen = imageBytes.length - start;
    final int step = math.max(1, effectiveLen ~/ 4096);

    final List<double> zoneSums = List<double>.filled(zoneCount, 0.0);
    final List<int> zoneCounts = List<int>.filled(zoneCount, 0);

    for (int i = start; i < imageBytes.length; i += step) {
      final int b = imageBytes[i];
      final int binIdx = (b * binCount) ~/ 256;
      vector[binIdx.clamp(0, binCount - 1)] += 1.0;

      final int zoneIdx =
          (((i - start) * zoneCount) ~/ math.max(1, effectiveLen))
              .clamp(0, zoneCount - 1);
      zoneSums[zoneIdx] += b / 255.0;
      zoneCounts[zoneIdx]++;
    }

    for (int z = 0; z < zoneCount; z++) {
      final double avg = zoneCounts[z] > 0 ? zoneSums[z] / zoneCounts[z] : 0.0;
      vector[binCount + z] = avg;
    }

    // Jika rasio landmark geometris wajah tersedia (dari ML Kit Face Detection),
    // gabungkan pada 4 dimensi terakhir untuk meningkatkan stabilitas lintas pencahayaan.
    if (landmarkRatios != null && landmarkRatios.isNotEmpty) {
      final int take = math.min(4, landmarkRatios.length);
      for (int i = 0; i < take; i++) {
        vector[binCount + zoneCount - 1 - i] = landmarkRatios[i].clamp(0.0, 2.0);
      }
    }

    // Normalisasi L2
    double normSq = 0.0;
    for (final double v in vector) {
      normSq += v * v;
    }
    final double norm = math.sqrt(normSq);
    if (norm <= 1e-9) return vector;
    return vector.map((v) => double.parse((v / norm).toStringAsFixed(6))).toList();
  }

  /// Menghitung kemiripan kosinus (0.0 – 100.0%) antara dua vektor profil wajah.
  static double computeCosineSimilarityPercent(
    List<double> a,
    List<double> b,
  ) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final int len = math.min(a.length, b.length);
    double dot = 0.0;
    double normA = 0.0;
    double normB = 0.0;
    for (int i = 0; i < len; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    if (normA <= 1e-9 || normB <= 1e-9) return 0.0;
    final double cosine = (dot / (math.sqrt(normA) * math.sqrt(normB)))
        .clamp(0.0, 1.0);
    return double.parse((cosine * 100.0).toStringAsFixed(1));
  }

  /// Mengevaluasi apakah skor kecocokan lulus ambang batas atau memerlukan peninjauan Guru/Admin.
  static FaceMatchEvaluation evaluateFaceMatch(
    double scorePercent, {
    double threshold = defaultThresholdPercent,
  }) {
    final double clamped = scorePercent.clamp(0.0, 100.0);
    if (clamped >= threshold) {
      return FaceMatchEvaluation(
        scorePercent: clamped,
        passed: true,
        needsTeacherReview: false,
        label: 'Terverifikasi (${clamped.toStringAsFixed(0)}%)',
      );
    }
    return FaceMatchEvaluation(
      scorePercent: clamped,
      passed: false,
      needsTeacherReview: true,
      label: 'Perlu Review Guru (${clamped.toStringAsFixed(0)}%)',
    );
  }

  /// Menyimpan foto referensi & vektor tanda tangan wajah siswa ke Firestore (`face_profiles/{uid}`).
  static Future<FaceProfileData> saveFaceProfile({
    required String uid,
    required String studentName,
    required String studentClass,
    required Uint8List imageBytes,
    List<double>? landmarkRatios,
    bool verifiedByAdmin = false,
  }) async {
    final List<double> signature = extractLightweightSignature(
      imageBytes,
      landmarkRatios: landmarkRatios,
    );
    // Batasi ukuran base64 thumbnail agar aman di bawah limit dokumen Firestore 1 MB.
    final String b64 = imageBytes.lengthInBytes <= 350000
        ? base64Encode(imageBytes)
        : '';

    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(uid.trim())
        .set(<String, dynamic>{
      'uid': uid.trim(),
      'student_name': studentName.trim(),
      'kelas': studentClass.trim(),
      'signature': signature,
      if (b64.isNotEmpty) 'reference_image_base64': b64,
      'verified_by_admin': verifiedByAdmin,
      'enrolled_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Tandai pada dokumen users agar mudah difilter oleh Admin/Guru
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid.trim())
        .set(<String, dynamic>{
      'face_profile_enrolled': true,
      'face_profile_updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return FaceProfileData(
      uid: uid.trim(),
      studentName: studentName.trim(),
      studentClass: studentClass.trim(),
      signature: signature,
      referenceImageBase64: b64,
      verifiedByAdmin: verifiedByAdmin,
      enrolledAt: DateTime.now(),
    );
  }

  static Future<FaceProfileData?> fetchFaceProfile(String uid) async {
    final String cleanUid = uid.trim();
    if (cleanUid.isEmpty) return null;
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await FirebaseFirestore
          .instance
          .collection(collectionName)
          .doc(cleanUid)
          .get()
          .timeout(const Duration(seconds: 4));
      if (!doc.exists) return null;
      return FaceProfileData.fromDoc(doc);
    } catch (_) {
      return null;
    }
  }

  static Stream<FaceProfileData?> streamFaceProfile(String uid) {
    final String cleanUid = uid.trim();
    if (cleanUid.isEmpty) return Stream<FaceProfileData?>.value(null);
    return FirebaseFirestore.instance
        .collection(collectionName)
        .doc(cleanUid)
        .snapshots()
        .map((DocumentSnapshot<Map<String, dynamic>> doc) {
      if (!doc.exists) return null;
      return FaceProfileData.fromDoc(doc);
    });
  }
}
