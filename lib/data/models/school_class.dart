import 'package:cloud_firestore/cloud_firestore.dart';

/// Model data dokumen pada koleksi Firestore `classes`.
class SchoolClass {
  final String id;
  final String nama;
  final String tingkat;
  final String waliKelasId;
  final String waliKelasNama;
  final Timestamp? createdAt;

  const SchoolClass({
    required this.id,
    required this.nama,
    required this.tingkat,
    this.waliKelasId = '',
    this.waliKelasNama = '',
    this.createdAt,
  });

  static String _extractTingkatFromName(String rawNama) {
    final String clean = rawNama
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toUpperCase();
    if (clean.startsWith('XII')) return 'XII';
    if (clean.startsWith('XI')) return 'XI';
    if (clean.startsWith('X')) return 'X';
    return 'X';
  }

  factory SchoolClass.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data() ?? const <String, dynamic>{};
    final String rawNama = (data['nama'] ?? '').toString().trim();
    final String rawTingkat = (data['tingkat'] ?? '').toString().trim();
    final String resolvedTingkat = rawTingkat.isNotEmpty
        ? rawTingkat.toUpperCase()
        : _extractTingkatFromName(rawNama);
    return SchoolClass(
      id: doc.id,
      nama: rawNama,
      tingkat: resolvedTingkat,
      waliKelasId: (data['waliKelasId'] ?? '').toString().trim(),
      waliKelasNama: (data['waliKelasNama'] ?? '').toString().trim(),
      createdAt: data['createdAt'] as Timestamp?,
    );
  }
}

/// Hasil sinkronisasi referential integrity saat nama kelas diubah.
class ClassCascadeUpdateResult {
  final bool nameChanged;
  final int updatedSchedules;
  final int updatedStudents;
  final int updatedTeachers;

  const ClassCascadeUpdateResult({
    required this.nameChanged,
    required this.updatedSchedules,
    required this.updatedStudents,
    required this.updatedTeachers,
  });
}

/// Hasil guard penghapusan kelas yang aman dari orphan data.
class ClassSafeDeleteResult {
  final bool deleted;
  final int studentCount;
  final int scheduleCount;

  const ClassSafeDeleteResult({
    required this.deleted,
    required this.studentCount,
    required this.scheduleCount,
  });
}
