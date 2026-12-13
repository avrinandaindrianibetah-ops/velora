import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../master/master_subjects.dart';
import '../models/subject_item.dart';

export '../models/subject_item.dart';

class SubjectService {
  static CollectionReference get _collection =>
      FirebaseFirestore.instance.collection('subjects');

  /// Daftar 20 mata pelajaran standar SMA (9 Wajib + 11 Pilihan)
  /// untuk pengisian awal otomatis di koleksi `subjects`.
  static const List<SubjectItem> defaultSubjects =
      MasterSubjects.defaultSubjects;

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

    final QuerySnapshot existing = await _collection
        .where('nama_lower', isEqualTo: normalized)
        .limit(1)
        .get();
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

  /// Perbarui data mata pelajaran sekaligus menyinkronkan jadwal terkait jika nama berubah.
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

    final DocumentSnapshot oldSnap = await _collection.doc(docId).get();
    final Map<String, dynamic> oldData =
        oldSnap.data() as Map<String, dynamic>? ?? <String, dynamic>{};
    final String oldName =
        (oldData['nama'] ?? oldData['nama_mapel'] ?? '').toString().trim();

    await _collection.doc(docId).update({
      'nama': cleanName,
      'nama_lower': normalized,
      'kode': kode.trim().toUpperCase(),
      'kategori': kategori.trim().isEmpty ? 'Wajib' : kategori.trim(),
      'is_active': isActive,
      'updated_at': FieldValue.serverTimestamp(),
    });

    if (oldName.isNotEmpty && oldName != cleanName) {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final QuerySnapshot<Map<String, dynamic>> mapelSnap = await db
          .collection('schedules')
          .where('mapel', isEqualTo: oldName)
          .get();
      final QuerySnapshot<Map<String, dynamic>> subjectSnap = await db
          .collection('schedules')
          .where('subject', isEqualTo: oldName)
          .get();
      final Map<String, DocumentReference<Map<String, dynamic>>> toUpdate =
          <String, DocumentReference<Map<String, dynamic>>>{};
      for (final d in mapelSnap.docs) {
        toUpdate[d.id] = d.reference;
      }
      for (final d in subjectSnap.docs) {
        toUpdate[d.id] = d.reference;
      }
      if (toUpdate.isNotEmpty) {
        WriteBatch batch = db.batch();
        int ops = 0;
        for (final ref in toUpdate.values) {
          batch.update(ref, <String, dynamic>{
            'mapel': cleanName,
            'subject': cleanName,
            'updated_at': FieldValue.serverTimestamp(),
          });
          ops++;
          if (ops >= 400) {
            await batch.commit();
            batch = db.batch();
            ops = 0;
          }
        }
        if (ops > 0) await batch.commit();
      }
    }

    await _writeAuditLog(
      action: 'Memperbarui mata pelajaran $cleanName',
      badge: 'Ubah',
    );
  }

  /// Hapus mata pelajaran dari koleksi Firestore secara aman (dicegah jika masih dipakai jadwal).
  static Future<void> deleteSubject(String docId, {String nama = ''}) async {
    String targetName = nama.trim();
    if (targetName.isEmpty) {
      final DocumentSnapshot snap = await _collection.doc(docId).get();
      final Map<String, dynamic> data =
          snap.data() as Map<String, dynamic>? ?? <String, dynamic>{};
      targetName =
          (data['nama'] ?? data['nama_mapel'] ?? '').toString().trim();
    }

    if (targetName.isNotEmpty) {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final QuerySnapshot<Map<String, dynamic>> usedByMapel = await db
          .collection('schedules')
          .where('mapel', isEqualTo: targetName)
          .limit(1)
          .get();
      final QuerySnapshot<Map<String, dynamic>> usedBySubject =
          usedByMapel.docs.isEmpty
              ? await db
                  .collection('schedules')
                  .where('subject', isEqualTo: targetName)
                  .limit(1)
                  .get()
              : usedByMapel;
      if (usedBySubject.docs.isNotEmpty) {
        throw Exception(
          'Mata pelajaran "$targetName" masih digunakan di Jadwal Pelajaran. '
          'Ubah atau hapus jadwal terkait terlebih dahulu.',
        );
      }
    }

    await _collection.doc(docId).delete();

    await _writeAuditLog(
      action: targetName.isNotEmpty
          ? 'Menghapus mata pelajaran $targetName'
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
