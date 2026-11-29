import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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

class SubjectService {
  static CollectionReference get _collection =>
      FirebaseFirestore.instance.collection('subjects');

  /// Daftar 20 mata pelajaran standar SMA (9 Wajib + 11 Pilihan)
  /// untuk pengisian awal otomatis di koleksi `subjects`.
  static const List<SubjectItem> defaultSubjects = [
    // Wajib (9)
    SubjectItem(id: '', nama: 'Bahasa Indonesia', kode: 'BIN', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Bahasa Inggris', kode: 'BING', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Informatika', kode: 'INF', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Matematika', kode: 'MTK', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Pendidikan Agama', kode: 'PAI', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Pendidikan Pancasila', kode: 'PPKN', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'PJOK', kode: 'PJOK', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Sejarah', kode: 'SEJ', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Seni Budaya', kode: 'SBD', kategori: 'Wajib'),
    // Pilihan (11)
    SubjectItem(id: '', nama: 'Antropologi', kode: 'ANT', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Bahasa Jepang', kode: 'BJP', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Bahasa Jerman', kode: 'BJR', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Biologi', kode: 'BIO', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Ekonomi', kode: 'EKO', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Fisika', kode: 'FIS', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Geografi', kode: 'GEO', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Kimia', kode: 'KIM', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Koding', kode: 'KDG', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Prakarya', kode: 'PKW', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Sosiologi', kode: 'SOS', kategori: 'Pilihan'),
  ];

  static String _normalizeName(String input) {
    return input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Aliran real-time daftar mata pelajaran (terurut A-Z).
  static Stream<List<SubjectItem>> streamSubjects({bool onlyActive = false}) {
    return _collection.snapshots().map((snapshot) {
      final List<SubjectItem> items = snapshot.docs
          .map((doc) => SubjectItem.fromDoc(doc))
          .where((item) => item.nama.isNotEmpty)
          .where((item) => !onlyActive || item.isActive)
          .toList();

      items.sort(
        (a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()),
      );
      return items;
    });
  }

  /// Ambil daftar mata pelajaran satu kali (cocok untuk dropdown Jadwal, Izin/Sakit, dan Filter).
  static Future<List<SubjectItem>> getSubjects({bool onlyActive = true}) async {
    final QuerySnapshot snapshot = await _collection.get();
    final List<SubjectItem> items = snapshot.docs
        .map((doc) => SubjectItem.fromDoc(doc))
        .where((item) => item.nama.isNotEmpty)
        .where((item) => !onlyActive || item.isActive)
        .toList();

    items.sort(
      (a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()),
    );
    return items;
  }

  /// Tambah mata pelajaran baru sekaligus mencegah duplikasi nama.
  static Future<void> addSubject({
    required String nama,
    String kode = '',
    String kategori = 'Wajib',
  }) async {
    final String cleanName = nama.trim();
    final String normalized = _normalizeName(cleanName);

    if (cleanName.isEmpty) {
      throw Exception('Nama mata pelajaran tidak boleh kosong.');
    }

    final QuerySnapshot existing =
        await _collection.where('nama_lower', isEqualTo: normalized).limit(1).get();
    if (existing.docs.isNotEmpty) {
      throw Exception('Mata pelajaran "$cleanName" sudah terdaftar.');
    }

    await _collection.add({
      'nama': cleanName,
      'nama_lower': normalized,
      'kode': kode.trim().toUpperCase(),
      'kategori': kategori.trim().isEmpty ? 'Wajib' : kategori.trim(),
      'is_active': true,
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });

    await _writeAuditLog(
      action: 'Menambahkan mata pelajaran $cleanName',
      badge: 'Tambah',
    );
  }

  /// Perbarui data mata pelajaran.
  static Future<void> updateSubject({
    required String docId,
    required String nama,
    String kode = '',
    String kategori = 'Wajib',
    bool isActive = true,
  }) async {
    final String cleanName = nama.trim();
    final String normalized = _normalizeName(cleanName);

    if (cleanName.isEmpty) {
      throw Exception('Nama mata pelajaran tidak boleh kosong.');
    }

    final QuerySnapshot existing =
        await _collection.where('nama_lower', isEqualTo: normalized).get();
    final bool hasDuplicate = existing.docs.any((doc) => doc.id != docId);
    if (hasDuplicate) {
      throw Exception('Mata pelajaran "$cleanName" sudah terdaftar.');
    }

    await _collection.doc(docId).update({
      'nama': cleanName,
      'nama_lower': normalized,
      'kode': kode.trim().toUpperCase(),
      'kategori': kategori.trim().isEmpty ? 'Wajib' : kategori.trim(),
      'is_active': isActive,
      'updated_at': FieldValue.serverTimestamp(),
    });

    await _writeAuditLog(
      action: 'Memperbarui mata pelajaran $cleanName',
      badge: 'Ubah',
    );
  }

  /// Hapus mata pelajaran dari koleksi Firestore.
  static Future<void> deleteSubject(String docId, {String nama = ''}) async {
    await _collection.doc(docId).delete();

    await _writeAuditLog(
      action: nama.trim().isNotEmpty
          ? 'Menghapus mata pelajaran ${nama.trim()}'
          : 'Menghapus mata pelajaran',
      badge: 'Hapus',
    );
  }

  /// Memastikan seluruh 20 mata pelajaran standar tersedia di koleksi `subjects`
  /// (cek case-insensitive pada `nama_lower`) tanpa menduplikasi data yang sudah ada.
  static Future<int> ensureDefaultSubjectsExist() async {
    final QuerySnapshot snapshot = await _collection.get();
    final Set<String> existingNormalized = <String>{};

    for (final doc in snapshot.docs) {
      final raw = doc.data();
      if (raw is! Map<String, dynamic>) continue;
      final String namaLower = (raw['nama_lower'] ?? '').toString().trim();
      final String nama = (raw['nama'] ?? raw['nama_mapel'] ?? '').toString();
      if (namaLower.isNotEmpty) {
        existingNormalized.add(_normalizeName(namaLower));
      }
      if (nama.trim().isNotEmpty) {
        existingNormalized.add(_normalizeName(nama));
      }
    }

    final List<SubjectItem> missingSubjects = defaultSubjects
        .where(
          (item) => !existingNormalized.contains(_normalizeName(item.nama)),
        )
        .toList();

    if (missingSubjects.isEmpty) {
      return 0;
    }

    final WriteBatch batch = FirebaseFirestore.instance.batch();
    for (final item in missingSubjects) {
      final DocumentReference docRef = _collection.doc();
      batch.set(docRef, {
        'nama': item.nama,
        'nama_lower': _normalizeName(item.nama),
        'kode': item.kode,
        'kategori': item.kategori,
        'is_active': true,
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
    return missingSubjects.length;
  }

  /// Alias kompatibel untuk mengisi mata pelajaran standar yang belum ada.
  static Future<int> seedDefaultSubjectsIfEmpty() =>
      ensureDefaultSubjectsExist();

  static Future<void> _writeAuditLog({
    required String action,
    required String badge,
  }) async {
    final String actorName =
        FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';
    try {
      await FirebaseFirestore.instance.collection('audit_logs').add({
        'action': action,
        'actor_name': actorName,
        'category': 'Kelola Data',
        'badge': badge,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }
}