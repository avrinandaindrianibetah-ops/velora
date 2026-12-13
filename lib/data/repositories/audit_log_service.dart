import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/audit_log_models.dart';

export '../models/audit_log_models.dart';

/// Layanan pengelolaan & pembersihan retensi koleksi Firestore `audit_logs`.
///
/// Mendukung:
/// - Pratinjau jumlah catatan > 30 hari & total catatan ([getAuditLogRetentionSummary]).
/// - Penghapusan catatan lebih lama dari 30 hari ([pruneAuditLogsOlderThan30Days]).
/// - Reset seluruh catatan audit ([clearAllAuditLogs]).
///
/// Seluruh penghapusan menggunakan `WriteBatch` maksimal 400 operasi per batch
/// dan selalu mencatat 1 entri meta-audit baru demi akuntabilitas.
/// Tidak menyediakan penghapusan per baris satuan.
class AuditLogService {
  AuditLogService._();

  static const String _collectionName = 'audit_logs';
  static const String _trailCollectionName = 'audit_trail';
  static const int _maxBatchOps = 400;
  static const Duration _retentionWindow = Duration(days: 30);

  static DateTime? _extractRecordTime(Map<String, dynamic> data) {
    final dynamic rawTs = data['timestamp'] ?? data['waktu'] ?? data['createdAt'];
    if (rawTs is Timestamp) return rawTs.toDate();
    if (rawTs is DateTime) return rawTs;
    return null;
  }

  static String _mapErrorMessage(Object error) {
    if (error is AuditLogServiceException) return error.message;
    if (error is TimeoutException) {
      return 'Koneksi ke server melampaui batas waktu. Periksa jaringan lalu coba lagi.';
    }
    if (error is FirebaseException) {
      switch (error.code) {
        case 'permission-denied':
          return 'Anda tidak memiliki izin untuk mengelola riwayat catatan audit.';
        case 'unavailable':
        case 'network-request-failed':
          return 'Koneksi internet terganggu. Periksa jaringan lalu coba lagi.';
        case 'deadline-exceeded':
          return 'Permintaan ke server memakan waktu terlalu lama. Coba lagi.';
      }
    }
    return 'Gagal memproses riwayat catatan audit. Silakan coba lagi.';
  }

  static Future<({String uid, String name})> _resolveCurrentAdminActor() async {
    final User? user = FirebaseAuth.instance.currentUser;
    final String uid = user?.uid ?? '';
    final String emailPrefix = (user?.email ?? '').split('@').first.trim();
    String fallbackName = emailPrefix.isNotEmpty
        ? emailPrefix[0].toUpperCase() + emailPrefix.substring(1)
        : 'Admin';

    if (uid.isEmpty) {
      return (uid: '', name: fallbackName);
    }

    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await FirebaseFirestore
          .instance
          .collection('users')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 4));
      final String fullName =
          (doc.data()?['nama_lengkap'] ?? doc.data()?['nama'] ?? '')
              .toString()
              .trim();
      if (fullName.isNotEmpty && !fullName.contains('@')) {
        fallbackName = fullName;
      }
    } catch (_) {
      // Gunakan fallback email/Admin jika profil tidak terbaca cepat
    }

    return (uid: uid, name: fallbackName);
  }

  static Future<void> _deleteDocsInBatches(
    FirebaseFirestore db,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) async {
    if (docs.isEmpty) return;

    WriteBatch batch = db.batch();
    int ops = 0;

    Future<void> flush() async {
      if (ops == 0) return;
      await batch.commit().timeout(const Duration(seconds: 15));
      batch = db.batch();
      ops = 0;
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in docs) {
      batch.delete(doc.reference);
      ops++;
      if (ops >= _maxBatchOps) {
        await flush();
      }
    }
    await flush();
  }

  /// Menghitung jumlah catatan yang lebih lama dari 30 hari (`timestamp/waktu < now - 30 hari`)
  /// dan jumlah seluruh catatan pada koleksi `audit_logs` + `audit_trail`.
  static Future<AuditLogRetentionSummary> getAuditLogRetentionSummary() async {
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final DateTime cutoff = DateTime.now().subtract(_retentionWindow);

      final List<QuerySnapshot<Map<String, dynamic>>> snaps =
          await Future.wait<QuerySnapshot<Map<String, dynamic>>>([
        db
            .collection(_collectionName)
            .get()
            .timeout(const Duration(seconds: 10)),
        db
            .collection(_trailCollectionName)
            .get()
            .timeout(const Duration(seconds: 10)),
      ]);

      final List<QueryDocumentSnapshot<Map<String, dynamic>>> allDocs = [
        ...snaps[0].docs,
        ...snaps[1].docs,
      ];

      int olderCount = 0;
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in allDocs) {
        final DateTime? dt = _extractRecordTime(doc.data());
        if (dt != null && dt.isBefore(cutoff)) {
          olderCount++;
        }
      }

      return AuditLogRetentionSummary(
        olderThan30DaysCount: olderCount,
        totalCount: allDocs.length,
      );
    } catch (e) {
      throw AuditLogServiceException(_mapErrorMessage(e));
    }
  }

  /// Menghapus seluruh dokumen `audit_logs` dan `audit_trail` lebih lama dari 30 hari
  /// menggunakan `WriteBatch` (maks 400 operasi/batch) dan menulis 1 entri meta-audit baru.
  static Future<AuditLogCleanupResult> pruneAuditLogsOlderThan30Days() async {
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final DateTime cutoff = DateTime.now().subtract(_retentionWindow);
      final Timestamp cutoffTs = Timestamp.fromDate(cutoff);

      final List<QuerySnapshot<Map<String, dynamic>>> snaps =
          await Future.wait<QuerySnapshot<Map<String, dynamic>>>([
        db
            .collection(_collectionName)
            .where('timestamp', isLessThan: cutoffTs)
            .get()
            .timeout(const Duration(seconds: 12)),
        db
            .collection(_trailCollectionName)
            .where('waktu', isLessThan: cutoffTs)
            .get()
            .timeout(const Duration(seconds: 12)),
      ]);

      final List<QueryDocumentSnapshot<Map<String, dynamic>>> staleDocs = [
        ...snaps[0].docs,
        ...snaps[1].docs,
      ];

      final int deletedCount = staleDocs.length;
      if (deletedCount == 0) {
        return const AuditLogCleanupResult(
          deletedCount: 0,
          message: 'Tidak ada catatan lebih lama dari 30 hari.',
        );
      }

      await _deleteDocsInBatches(db, staleDocs);

      final ({String uid, String name}) actor =
          await _resolveCurrentAdminActor();

      await db.collection(_collectionName).add(<String, dynamic>{
        'action':
            'Membersihkan $deletedCount catatan audit lebih lama dari 30 hari',
        'category': 'Kelola Data',
        'badge': 'Kelola Data',
        'actor_name': actor.name,
        if (actor.uid.isNotEmpty) 'actor_uid': actor.uid,
        'actor_role': 'Administrator',
        'timestamp': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 8));

      return AuditLogCleanupResult(
        deletedCount: deletedCount,
        message:
            '$deletedCount catatan audit lebih lama dari 30 hari berhasil dibersihkan.',
      );
    } catch (e) {
      throw AuditLogServiceException(_mapErrorMessage(e));
    }
  }

  /// Menghapus seluruh dokumen pada koleksi `audit_logs` dan `audit_trail` menggunakan `WriteBatch`
  /// (maks 400 operasi/batch) lalu menulis 1 entri meta-audit awal demi akuntabilitas.
  static Future<AuditLogCleanupResult> clearAllAuditLogs() async {
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;

      final List<QuerySnapshot<Map<String, dynamic>>> snaps =
          await Future.wait<QuerySnapshot<Map<String, dynamic>>>([
        db
            .collection(_collectionName)
            .get()
            .timeout(const Duration(seconds: 12)),
        db
            .collection(_trailCollectionName)
            .get()
            .timeout(const Duration(seconds: 12)),
      ]);

      final List<QueryDocumentSnapshot<Map<String, dynamic>>> allDocs = [
        ...snaps[0].docs,
        ...snaps[1].docs,
      ];

      final int deletedCount = allDocs.length;
      if (deletedCount == 0) {
        return const AuditLogCleanupResult(
          deletedCount: 0,
          message: 'Riwayat catatan audit sudah kosong.',
        );
      }

      await _deleteDocsInBatches(db, allDocs);

      final ({String uid, String name}) actor =
          await _resolveCurrentAdminActor();

      await db.collection(_collectionName).add(<String, dynamic>{
        'action':
            'Riwayat catatan audit direset oleh ${actor.name} ($deletedCount catatan dibersihkan)',
        'category': 'Kelola Data',
        'badge': 'Kelola Data',
        'actor_name': actor.name,
        if (actor.uid.isNotEmpty) 'actor_uid': actor.uid,
        'actor_role': 'Administrator',
        'timestamp': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 8));

      return AuditLogCleanupResult(
        deletedCount: deletedCount,
        message: '$deletedCount catatan audit berhasil dibersihkan.',
      );
    } catch (e) {
      throw AuditLogServiceException(_mapErrorMessage(e));
    }
  }
}
