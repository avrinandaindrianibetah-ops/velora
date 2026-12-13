import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'academic_calendar_service.dart';

/// Hasil pembuatan paket cadangan (snapshot) data master SMA Negeri 2 Tondano.
class SchoolBackupSnapshotResult {
  final Uint8List jsonBytes;
  final String fileName;
  final String sha256Checksum;
  final Map<String, int> collectionCounts;
  final String generatedAtWita;

  const SchoolBackupSnapshotResult({
    required this.jsonBytes,
    required this.fileName,
    required this.sha256Checksum,
    required this.collectionCounts,
    required this.generatedAtWita,
  });

  int get totalDocuments =>
      collectionCounts.values.fold<int>(0, (int a, int b) => a + b);
}

/// Layanan Pencadangan & Snapshot Data Master Sekolah (JSON terstruktur + SHA-256 checksum).
class SchoolBackupService {
  SchoolBackupService._();

  static const List<String> masterCollections = <String>[
    'users',
    'classes',
    'subjects',
    'schedules',
    'academic_calendar',
    'settings',
    'schedule_substitutions',
  ];

  /// Mengubah nilai Firestore (seperti `Timestamp`) menjadi tipe JSON standar secara rekursif.
  static dynamic sanitizeForJson(dynamic value) {
    if (value == null || value is num || value is bool || value is String) {
      return value;
    }
    if (value is Timestamp) {
      return value.toDate().toUtc().toIso8601String();
    }
    if (value is DateTime) {
      return value.toUtc().toIso8601String();
    }
    if (value is Map) {
      return value.map(
        (dynamic k, dynamic v) => MapEntry<String, dynamic>(
          k.toString(),
          sanitizeForJson(v),
        ),
      );
    }
    if (value is Iterable) {
      return value.map(sanitizeForJson).toList();
    }
    return value.toString();
  }

  /// Menyusun paket JSON cadangan dari map koleksi & menghitung SHA-256 checksum (pure & testable).
  static SchoolBackupSnapshotResult buildSnapshotFromMaps({
    required Map<String, List<Map<String, dynamic>>> collectionsData,
    required String exportedBy,
    DateTime? generatedAt,
  }) {
    final DateTime wita = generatedAt ?? AcademicCalendarService.nowWita();
    final String dateKey =
        AcademicCalendarService.formatWitaDateKey(wita, alreadyWita: true);
    final Map<String, int> counts = <String, int>{
      for (final entry in collectionsData.entries) entry.key: entry.value.length,
    };

    final Map<String, dynamic> body = <String, dynamic>{
      'school': 'SMA Negeri 2 Tondano',
      'application': 'VELORA',
      'schema_version': '3.0',
      'exported_by': exportedBy.trim(),
      'exported_at_wita': '$dateKey ${wita.hour.toString().padLeft(2, '0')}:${wita.minute.toString().padLeft(2, '0')} WITA',
      'counts': counts,
      'collections': sanitizeForJson(collectionsData),
    };

    final String prettyJson = const JsonEncoder.withIndent('  ').convert(body);
    final Uint8List bytes = Uint8List.fromList(utf8.encode(prettyJson));
    final String checksum = sha256.convert(bytes).toString().toUpperCase();

    return SchoolBackupSnapshotResult(
      jsonBytes: bytes,
      fileName: 'VELORA_Backup_Master_SMAN2_Tondano_$dateKey.json',
      sha256Checksum: checksum,
      collectionCounts: counts,
      generatedAtWita: body['exported_at_wita'].toString(),
    );
  }

  /// Membaca seluruh koleksi master dari Firestore dan menghasilkan paket snapshot JSON + log audit.
  static Future<SchoolBackupSnapshotResult> exportMasterSnapshot({
    required String actorName,
  }) async {
    final FirebaseFirestore db = FirebaseFirestore.instance;
    final Map<String, List<Map<String, dynamic>>> data =
        <String, List<Map<String, dynamic>>>{};

    for (final String col in masterCollections) {
      final QuerySnapshot<Map<String, dynamic>> snap =
          await db.collection(col).get();
      data[col] = snap.docs
          .map((d) => <String, dynamic>{'_id': d.id, ...d.data()})
          .toList();
    }

    final SchoolBackupSnapshotResult result = buildSnapshotFromMaps(
      collectionsData: data,
      exportedBy: actorName,
    );

    try {
      await db.collection('audit_logs').add(<String, dynamic>{
        'action':
            'Mengunduh Cadangan Data Master (${result.totalDocuments} dokumen)',
        'actor_name': actorName.trim(),
        'category': 'Sistem',
        'badge': 'Backup',
        'checksum_sha256': result.sha256Checksum.substring(0, 16),
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}

    return result;
  }
}
