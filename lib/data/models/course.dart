import 'package:cloud_firestore/cloud_firestore.dart';

class Course {
  final String sessionId;
  final String namaMataKuliah;
  final String ruangan;
  final DateTime waktuMulai;
  final DateTime waktuTutup;
  final GeoPoint lokasiPusat;
  final double radiusMeter; // Default: 150m

  Course({
    required this.sessionId,
    required this.namaMataKuliah,
    required this.ruangan,
    required this.waktuMulai,
    required this.waktuTutup,
    required this.lokasiPusat,
    required this.radiusMeter,
  });

  factory Course.fromFirestore(DocumentSnapshot doc) {
    final dynamic raw = doc.data();
    final Map<String, dynamic> data =
        raw is Map<String, dynamic> ? raw : <String, dynamic>{};

    DateTime parseDateTime(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is DateTime) return val;
      return DateTime.now();
    }

    GeoPoint parseGeoPoint(dynamic val) {
      if (val is GeoPoint) return val;
      if (val is String && val.contains(',')) {
        final parts = val.split(',');
        final double lat = double.tryParse(parts[0].trim()) ?? 1.3094;
        final double lng = parts.length > 1
            ? (double.tryParse(parts[1].trim()) ?? 124.9069)
            : 124.9069;
        return GeoPoint(lat, lng);
      }
      return const GeoPoint(1.3094, 124.9069);
    }

    double parseRadius(dynamic val) {
      if (val is num) return val.toDouble();
      if (val != null) return double.tryParse(val.toString()) ?? 150.0;
      return 150.0;
    }

    return Course(
      sessionId: doc.id,
      namaMataKuliah:
          (data['mapel'] ?? data['mata_pelajaran'] ?? data['mata_kuliah'] ?? '')
              .toString(),
      ruangan:
          (data['kelas'] ?? data['ruangan'] ?? 'Belum Ditentukan').toString(),
      waktuMulai: parseDateTime(data['waktu_mulai'] ?? data['waktu_buka']),
      waktuTutup: parseDateTime(data['waktu_tutup']),
      lokasiPusat: parseGeoPoint(data['lokasi_pusat']),
      radiusMeter: parseRadius(data['radius_meter']),
    );
  }
}
