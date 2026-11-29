import 'package:cloud_firestore/cloud_firestore.dart';

class SubjectItem {
  final String id;
  final String nama;
  final String kode;
  final String kategori;
  final bool isActive;
  final Timestamp? createdAt;
  final Timestamp? updatedAt;

  const SubjectItem({
    required this.id,
    required this.nama,
    this.kode = '',
    this.kategori = 'Wajib',
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory SubjectItem.fromDoc(DocumentSnapshot doc) {
    final raw = doc.data();
    final Map<String, dynamic> data =
        raw is Map<String, dynamic> ? raw : <String, dynamic>{};

    return SubjectItem(
      id: doc.id,
      nama: (data['nama'] ?? data['nama_mapel'] ?? '').toString().trim(),
      kode: (data['kode'] ?? '').toString().trim(),
      kategori: (data['kategori'] ?? 'Wajib').toString().trim(),
      isActive: data['is_active'] != false,
      createdAt: data['created_at'] as Timestamp?,
      updatedAt: data['updated_at'] as Timestamp?,
    );
  }
}
