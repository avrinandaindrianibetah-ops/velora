import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, defaultTargetPlatform, kIsWeb;
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../core/utils/platform_io_helper.dart';
import 'notification_service.dart';

class OfflineSyncResult {
  final int syncedSelfie;
  final int syncedQr;
  final int remaining;
  final bool hadInternet;

  const OfflineSyncResult({
    required this.syncedSelfie,
    required this.syncedQr,
    required this.remaining,
    required this.hadInternet,
  });

  int get totalSynced => syncedSelfie + syncedQr;
}

class LocalQueueService {
  static Database? _database;
  static bool _isSyncingAll = false;

  static const String _webSelfieQueueKey = 'velora_web_selfie_queue_v1';
  static const String _webQrQueueKey = 'velora_web_qr_queue_v1';

  /// Notifier reaktif untuk jumlah total catatan presensi offline yang menunggu sinkronisasi.
  static final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);

  static bool get isSqliteSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Mendukung penyimpanan antrean lokal baik di Android/iOS (SQLite) maupun Chrome Web (SharedPreferences JSON).
  static bool get isSupportedPlatform => kIsWeb || isSqliteSupportedPlatform;

  static Future<Database?> get database async {
    if (!isSqliteSupportedPlatform) return null;
    if (_database != null) return _database!;
    try {
      _database = await _initDB('velora_offline.db');
      return _database;
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> _readWebQueue(String key) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(key);
      if (raw == null || raw.trim().isEmpty) return <Map<String, dynamic>>[];
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return decoded
          .whereType<Map>()
          .map((Map item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> _writeWebQueue(
    String key,
    List<Map<String, dynamic>> rows,
  ) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(rows));
    } catch (_) {
      // Abaikan kegagalan storage kuota browser agar UI tidak pernah crash
    }
  }

  static Future<void> _createQrQueueTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS qr_attendance_queue (
        doc_id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        student_uid TEXT NOT NULL,
        student_name TEXT NOT NULL,
        student_nisn TEXT NOT NULL,
        kelas TEXT NOT NULL,
        mata_pelajaran TEXT NOT NULL,
        guru_uid TEXT NOT NULL,
        guru_nama TEXT NOT NULL,
        tanggal_key TEXT NOT NULL,
        qr_slot INTEGER NOT NULL,
        qr_signature TEXT NOT NULL,
        recorded_at TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _upgradeAttendanceTableV3(Database db) async {
    const List<String> alterStatements = <String>[
      'ALTER TABLE attendance ADD COLUMN student_uid TEXT',
      'ALTER TABLE attendance ADD COLUMN student_name TEXT',
      'ALTER TABLE attendance ADD COLUMN student_nisn TEXT',
      'ALTER TABLE attendance ADD COLUMN kelas TEXT',
      'ALTER TABLE attendance ADD COLUMN mata_pelajaran TEXT',
      'ALTER TABLE attendance ADD COLUMN schedule_id TEXT',
      'ALTER TABLE attendance ADD COLUMN pertemuan_ke INTEGER',
      'ALTER TABLE attendance ADD COLUMN jarak_meter TEXT',
      'ALTER TABLE attendance ADD COLUMN akurasi_gps TEXT',
      'ALTER TABLE attendance ADD COLUMN is_late INTEGER',
      'ALTER TABLE attendance ADD COLUMN late_minutes INTEGER',
      'ALTER TABLE attendance ADD COLUMN face_verified INTEGER',
      'ALTER TABLE attendance ADD COLUMN liveness_verified INTEGER',
    ];
    for (final String sql in alterStatements) {
      try {
        await db.execute(sql);
      } catch (_) {
        // Kolom sudah tersedia
      }
    }
  }

  static Future<Database> _initDB(String filePath) async {
    final String dbPath = await getDatabasesPath();
    final String path = join(dbPath, filePath);

    return openDatabase(
      path,
      version: 3,
      onCreate: (Database db, int version) async {
        await db.execute('''
          CREATE TABLE attendance (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            session_id TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            timestamp TEXT NOT NULL,
            image_path TEXT NOT NULL,
            student_uid TEXT,
            student_name TEXT,
            student_nisn TEXT,
            kelas TEXT,
            mata_pelajaran TEXT,
            schedule_id TEXT,
            pertemuan_ke INTEGER,
            jarak_meter TEXT,
            akurasi_gps TEXT,
            is_late INTEGER,
            late_minutes INTEGER,
            face_verified INTEGER,
            liveness_verified INTEGER
          )
        ''');
        await _createQrQueueTable(db);
      },
      onUpgrade: (Database db, int oldVersion, int newVersion) async {
        if (oldVersion < 2) {
          await _createQrQueueTable(db);
        }
        if (oldVersion < 3) {
          await _upgradeAttendanceTableV3(db);
        }
      },
    );
  }

  static Future<int> refreshPendingCount() async {
    if (kIsWeb) {
      final List<Map<String, dynamic>> selfieRows =
          await _readWebQueue(_webSelfieQueueKey);
      final List<Map<String, dynamic>> qrRows =
          await _readWebQueue(_webQrQueueKey);
      final int total = selfieRows.length + qrRows.length;
      pendingCountNotifier.value = total;
      return total;
    }
    final Database? db = await database;
    if (db == null) {
      pendingCountNotifier.value = 0;
      return 0;
    }
    try {
      final List<Map<String, dynamic>> selfieRows =
          await db.query('attendance', columns: <String>['id']);
      final List<Map<String, dynamic>> qrRows =
          await db.query('qr_attendance_queue', columns: <String>['doc_id']);
      final int total = selfieRows.length + qrRows.length;
      pendingCountNotifier.value = total;
      return total;
    } catch (_) {
      return pendingCountNotifier.value;
    }
  }

  static Future<void> saveOfflineAttendance(Map<String, dynamic> data) async {
    if (kIsWeb) {
      final List<Map<String, dynamic>> rows =
          await _readWebQueue(_webSelfieQueueKey);
      final Map<String, dynamic> entry = Map<String, dynamic>.from(data);
      entry['id'] = entry['id'] ?? DateTime.now().millisecondsSinceEpoch;
      rows.insert(0, entry);
      await _writeWebQueue(_webSelfieQueueKey, rows);
      await refreshPendingCount();
      return;
    }
    final Database? db = await database;
    if (db == null) return;
    await db.insert(
      'attendance',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await refreshPendingCount();
  }

  static Future<List<Map<String, dynamic>>> getPendingData() async {
    if (kIsWeb) {
      final List<Map<String, dynamic>> rows =
          await _readWebQueue(_webSelfieQueueKey);
      rows.sort(
        (Map<String, dynamic> a, Map<String, dynamic> b) =>
            (b['timestamp'] ?? '').toString().compareTo(
                  (a['timestamp'] ?? '').toString(),
                ),
      );
      return rows;
    }
    final Database? db = await database;
    if (db == null) return const <Map<String, dynamic>>[];
    return db.query('attendance', orderBy: 'timestamp DESC');
  }

  static Future<void> deleteOfflineSelfieById(int id) async {
    if (kIsWeb) {
      final List<Map<String, dynamic>> rows =
          await _readWebQueue(_webSelfieQueueKey);
      rows.removeWhere((Map<String, dynamic> r) => r['id'] == id);
      await _writeWebQueue(_webSelfieQueueKey, rows);
      await refreshPendingCount();
      return;
    }
    final Database? db = await database;
    if (db == null) return;
    await db.delete('attendance', where: 'id = ?', whereArgs: <Object>[id]);
    await refreshPendingCount();
  }

  static Future<bool> hasOfflineQrAttendance(String docId) async {
    final String cleanId = docId.trim();
    if (cleanId.isEmpty) return false;
    if (kIsWeb) {
      final List<Map<String, dynamic>> rows =
          await _readWebQueue(_webQrQueueKey);
      return rows.any((Map<String, dynamic> r) => r['doc_id'] == cleanId);
    }
    final Database? db = await database;
    if (db == null) return false;
    final List<Map<String, dynamic>> rows = await db.query(
      'qr_attendance_queue',
      columns: <String>['doc_id'],
      where: 'doc_id = ?',
      whereArgs: <Object>[cleanId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  static Future<void> saveOfflineQrAttendance(
    Map<String, dynamic> data,
  ) async {
    if (kIsWeb) {
      final List<Map<String, dynamic>> rows =
          await _readWebQueue(_webQrQueueKey);
      final String docId = (data['doc_id'] ?? '').toString().trim();
      rows.removeWhere((Map<String, dynamic> r) => r['doc_id'] == docId);
      rows.insert(0, Map<String, dynamic>.from(data));
      await _writeWebQueue(_webQrQueueKey, rows);
      await refreshPendingCount();
      return;
    }
    final Database? db = await database;
    if (db == null) return;
    await db.insert(
      'qr_attendance_queue',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await refreshPendingCount();
  }

  static Future<List<Map<String, dynamic>>> getPendingQrAttendances() async {
    if (kIsWeb) {
      final List<Map<String, dynamic>> rows =
          await _readWebQueue(_webQrQueueKey);
      rows.sort(
        (Map<String, dynamic> a, Map<String, dynamic> b) =>
            (b['recorded_at'] ?? '').toString().compareTo(
                  (a['recorded_at'] ?? '').toString(),
                ),
      );
      return rows;
    }
    final Database? db = await database;
    if (db == null) return const <Map<String, dynamic>>[];
    return db.query(
      'qr_attendance_queue',
      orderBy: 'recorded_at DESC',
    );
  }

  static Future<void> deleteOfflineQrAttendance(String docId) async {
    final String cleanId = docId.trim();
    if (cleanId.isEmpty) return;
    if (kIsWeb) {
      final List<Map<String, dynamic>> rows =
          await _readWebQueue(_webQrQueueKey);
      rows.removeWhere((Map<String, dynamic> r) => r['doc_id'] == cleanId);
      await _writeWebQueue(_webQrQueueKey, rows);
      await refreshPendingCount();
      return;
    }
    final Database? db = await database;
    if (db == null) return;
    await db.delete(
      'qr_attendance_queue',
      where: 'doc_id = ?',
      whereArgs: <Object>[cleanId],
    );
    await refreshPendingCount();
  }

  static String _formatWitaDateKey(DateTime dt) {
    final DateTime wita = dt.toUtc().add(const Duration(hours: 8));
    return '${wita.year.toString().padLeft(4, '0')}-'
        '${wita.month.toString().padLeft(2, '0')}-'
        '${wita.day.toString().padLeft(2, '0')}';
  }

  static String _formatWitaClock(DateTime dt) {
    final DateTime wita = dt.toUtc().add(const Duration(hours: 8));
    return '${wita.hour.toString().padLeft(2, '0')}:'
        '${wita.minute.toString().padLeft(2, '0')} WITA';
  }

  /// Menyinkronkan seluruh antrean presensi offline (Selfie GPS + QR Darurat)
  /// secara atomik dan terdeduplikasi ke Firestore.
  static Future<OfflineSyncResult> syncAllPending() async {
    if (!isSupportedPlatform) {
      return const OfflineSyncResult(
        syncedSelfie: 0,
        syncedQr: 0,
        remaining: 0,
        hadInternet: true,
      );
    }
    if (_isSyncingAll) {
      final int rem = await refreshPendingCount();
      return OfflineSyncResult(
        syncedSelfie: 0,
        syncedQr: 0,
        remaining: rem,
        hadInternet: true,
      );
    }

    _isSyncingAll = true;
    int syncedSelfie = 0;
    int syncedQr = 0;
    bool hadInternet = false;

    try {
      final List<Map<String, dynamic>> pendingSelfie = await getPendingData();
      final List<Map<String, dynamic>> pendingQr =
          await getPendingQrAttendances();

      if (pendingSelfie.isEmpty && pendingQr.isEmpty) {
        pendingCountNotifier.value = 0;
        return const OfflineSyncResult(
          syncedSelfie: 0,
          syncedQr: 0,
          remaining: 0,
          hadInternet: true,
        );
      }

      hadInternet = await checkInternetReachable();
      if (!hadInternet) {
        final int rem = pendingSelfie.length + pendingQr.length;
        pendingCountNotifier.value = rem;
        return OfflineSyncResult(
          syncedSelfie: 0,
          syncedQr: 0,
          remaining: rem,
          hadInternet: false,
        );
      }

      final FirebaseFirestore firestore = FirebaseFirestore.instance;
      final User? authUser = FirebaseAuth.instance.currentUser;

      // 1. Sinkronkan antrean Presensi Selfie GPS Offline
      for (final Map<String, dynamic> row in pendingSelfie) {
        final int? rowId =
            row['id'] is num ? (row['id'] as num).toInt() : null;
        final String sessionId = (row['session_id'] ?? '').toString().trim();
        final String studentUid = ((row['student_uid'] ?? '').toString().trim())
                .isNotEmpty
            ? (row['student_uid'] ?? '').toString().trim()
            : (authUser?.uid ?? '').trim();

        if (rowId == null || sessionId.isEmpty || studentUid.isEmpty) {
          continue;
        }

        final String tsRaw = (row['timestamp'] ?? '').toString().trim();
        final DateTime recordedDt = DateTime.tryParse(tsRaw) ?? DateTime.now();
        final String tanggalKey = _formatWitaDateKey(recordedDt);
        final String studentName =
            ((row['student_name'] ?? '').toString().trim()).isNotEmpty
                ? (row['student_name'] ?? '').toString().trim()
                : (authUser?.displayName ?? 'Siswa');
        final String studentNisn =
            (row['student_nisn'] ?? '').toString().trim();
        final String kelas = (row['kelas'] ?? '').toString().trim();
        final String mapel = (row['mata_pelajaran'] ?? '').toString().trim();
        final String scheduleId = (row['schedule_id'] ?? '').toString().trim();
        final int? pertemuanKe = row['pertemuan_ke'] is num
            ? (row['pertemuan_ke'] as num).toInt()
            : int.tryParse((row['pertemuan_ke'] ?? '').toString());
        final bool isLate =
            row['is_late'] == 1 || row['is_late'] == true;
        final int lateMinutes = row['late_minutes'] is num
            ? (row['late_minutes'] as num).toInt()
            : int.tryParse((row['late_minutes'] ?? '0').toString()) ?? 0;
        final bool faceVerified =
            row['face_verified'] == 1 || row['face_verified'] == true;
        final bool livenessVerified =
            row['liveness_verified'] == 1 || row['liveness_verified'] == true;

        final String docId = 'hadir_${sessionId}_$studentUid';
        final Map<String, dynamic> payload = <String, dynamic>{
          'sessionId': sessionId,
          'session_id': sessionId,
          if (scheduleId.isNotEmpty) ...{
            'scheduleId': scheduleId,
            'schedule_id': scheduleId,
          },
          'userId': studentUid,
          'uid': studentUid,
          'siswa_id': studentUid,
          'userName': studentName,
          'nama_lengkap': studentName,
          'nama': studentName,
          if (studentNisn.isNotEmpty) ...{
            'nisn': studentNisn,
            'nis_nip': studentNisn,
            'nisn_nip': studentNisn,
          },
          if (kelas.isNotEmpty) 'kelas': kelas,
          'tanggalKey': tanggalKey,
          if (pertemuanKe != null) ...{
            'pertemuanKe': pertemuanKe,
            'pertemuan_ke': pertemuanKe,
          },
          if (mapel.isNotEmpty) ...{
            'mataPelajaran': mapel,
            'mapel': mapel,
            'mata_pelajaran': mapel,
          },
          'status': 'Hadir',
          'is_late': isLate,
          'terlambat': isLate,
          'terlambat_menit': lateMinutes,
          'keterangan_waktu':
              isLate ? 'Terlambat $lateMinutes menit' : 'Tepat Waktu',
          'waktuPresensi': Timestamp.fromDate(recordedDt),
          'waktu_absen': Timestamp.fromDate(recordedDt),
          'waktu_sinkronisasi': FieldValue.serverTimestamp(),
          'jarak_meter': (row['jarak_meter'] ?? '-').toString(),
          'akurasi_gps': (row['akurasi_gps'] ?? '-').toString(),
          'face_verified': faceVerified,
          'liveness_verified': livenessVerified,
          'metode_presensi': 'selfie_offline_sync',
          'synced_from_offline': true,
          'status_sinkronisasi': true,
          'uuid_valid': true,
          'persentase': 100,
        };

        try {
          await firestore
              .collection('attendance_records')
              .doc(docId)
              .set(payload, SetOptions(merge: true))
              .timeout(const Duration(seconds: 8));

          // Hanya lewati subkoleksi sesi untuk ID sintetis `offline_qr_` yang tidak
          // memiliki dokumen `sessions/{id}`; sesi reguler (`sesi_...`) wajib ditulis.
          if (sessionId.isNotEmpty && !sessionId.startsWith('offline_qr_')) {
            await firestore
                .collection('sessions')
                .doc(sessionId)
                .collection('presensi')
                .doc(studentUid)
                .set(payload, SetOptions(merge: true))
                .timeout(const Duration(seconds: 8));
          }

          await deleteOfflineSelfieById(rowId);
          syncedSelfie++;

          NotificationService.sendParentAttendanceNotification(
            studentUid: studentUid,
            studentName: studentName,
            kelas: kelas,
            mataPelajaran: mapel.isNotEmpty ? mapel : 'Sesi Pembelajaran',
            status: 'Hadir',
            metode: 'Selfie GPS (Sync Offline)',
            waktuLabel: _formatWitaClock(recordedDt),
          );
        } catch (_) {
          // Pertahankan di SQLite agar dicoba ulang saat jaringan stabil
        }
      }

      // 2. Sinkronkan antrean QR Darurat Offline
      for (final Map<String, dynamic> row in pendingQr) {
        final String docId = (row['doc_id'] ?? '').toString().trim();
        final String sessionId = (row['session_id'] ?? '').toString().trim();
        final String studentUid = (row['student_uid'] ?? '').toString().trim();
        if (docId.isEmpty || sessionId.isEmpty || studentUid.isEmpty) {
          continue;
        }

        final String studentName =
            (row['student_name'] ?? 'Siswa').toString().trim();
        final String studentNisn =
            (row['student_nisn'] ?? '').toString().trim();
        final String kelas = (row['kelas'] ?? '').toString().trim();
        final String mapel = (row['mata_pelajaran'] ?? '').toString().trim();
        final String guruUid = (row['guru_uid'] ?? '').toString().trim();
        final String guruNama = (row['guru_nama'] ?? '').toString().trim();
        final String tanggalKey = (row['tanggal_key'] ?? '').toString().trim();
        final int qrSlot = (row['qr_slot'] is num)
            ? (row['qr_slot'] as num).toInt()
            : int.tryParse((row['qr_slot'] ?? '0').toString()) ?? 0;
        final String recordedAtIso =
            (row['recorded_at'] ?? '').toString().trim();
        final DateTime recordedDt =
            DateTime.tryParse(recordedAtIso) ?? DateTime.now();

        final Map<String, dynamic> payload = <String, dynamic>{
          'sessionId': sessionId,
          'session_id': sessionId,
          'userId': studentUid,
          'uid': studentUid,
          'siswa_id': studentUid,
          'userName': studentName,
          'nama_lengkap': studentName,
          'nama': studentName,
          'nisn': studentNisn,
          'nis_nip': studentNisn,
          'nisn_nip': studentNisn,
          'kelas': kelas,
          'tanggalKey': tanggalKey,
          if (mapel.isNotEmpty) ...{
            'mataPelajaran': mapel,
            'mapel': mapel,
            'mata_pelajaran': mapel,
          },
          if (guruUid.isNotEmpty) 'guru_uid': guruUid,
          if (guruNama.isNotEmpty) 'guru_nama': guruNama,
          'status': 'Hadir',
          'is_late': false,
          'terlambat': false,
          'terlambat_menit': 0,
          'waktuPresensi': Timestamp.fromDate(recordedDt),
          'waktu_absen': Timestamp.fromDate(recordedDt),
          'waktu_sinkronisasi': FieldValue.serverTimestamp(),
          'metode_presensi': 'qr_darurat_offline',
          'qr_verified': true,
          'qr_slot': qrSlot,
          'synced_from_offline_qr': true,
          'status_sinkronisasi': true,
          'uuid_valid': true,
          'persentase': 100,
        };

        try {
          await firestore
              .collection('attendance_records')
              .doc(docId)
              .set(payload, SetOptions(merge: true))
              .timeout(const Duration(seconds: 8));

          if (!sessionId.startsWith('offline_qr_')) {
            await firestore
                .collection('sessions')
                .doc(sessionId)
                .collection('presensi')
                .doc(studentUid)
                .set(payload, SetOptions(merge: true))
                .timeout(const Duration(seconds: 8));
          }

          await deleteOfflineQrAttendance(docId);
          syncedQr++;

          NotificationService.sendParentAttendanceNotification(
            studentUid: studentUid,
            studentName: studentName,
            kelas: kelas,
            mataPelajaran: mapel,
            status: 'Hadir',
            metode: 'QR Darurat (Sync Offline)',
            waktuLabel: _formatWitaClock(recordedDt),
          );
        } catch (_) {}
      }
    } catch (_) {
      // Abaikan kegagalan tak terduga agar tidak memblokir UI
    } finally {
      _isSyncingAll = false;
    }

    final int remaining = await refreshPendingCount();
    return OfflineSyncResult(
      syncedSelfie: syncedSelfie,
      syncedQr: syncedQr,
      remaining: remaining,
      hadInternet: hadInternet,
    );
  }

  /// Kompatibilitas mundur bagi pemanggil yang memicu sinkronisasi QR.
  static Future<int> syncPendingQrAttendances() async {
    final OfflineSyncResult res = await syncAllPending();
    return res.syncedQr;
  }
}
