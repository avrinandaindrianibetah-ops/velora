import 'dart:async';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();

  static bool get isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// GlobalKey tunggal di level MaterialApp agar SnackBar notifikasi dan logout
  /// tidak pernah menyimpan atau mengakses BuildContext milik halaman/dialog.
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static const String _channelId = 'velora_attendance_channel';
  static const String _channelName = 'Notifikasi Presensi VELORA';
  static const String _channelDesc =
      'Notifikasi sesi presensi dibuka dan pembaruan laporan kendala SMA Negeri 2 Tondano';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _studentSub;
  static String? _listeningUid;
  static String? _listeningClassNorm;
  static bool _isInitialSnapshot = true;
  static DateTime _listenStartedAt = DateTime.now();
  static final Set<String> _seenDocIds = <String>{};

  static String normalizeClassName(String raw) {
    return raw
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  static bool matchesStudent({
    required Map<String, dynamic> data,
    required String uid,
    required String studentKelas,
  }) {
    final String targetUserId = (data['targetUserId'] ?? '').toString().trim();
    if (targetUserId.isNotEmpty) {
      return targetUserId == uid;
    }

    final String targetRole =
        (data['targetRole'] ?? '').toString().trim().toLowerCase();
    if (targetRole.isNotEmpty && targetRole != 'siswa') {
      return false;
    }

    final String normStudent = normalizeClassName(studentKelas);
    if (normStudent.isEmpty || normStudent == '-') return false;

    final String targetKelas =
        (data['targetKelas'] ?? data['kelas'] ?? '').toString().trim();
    final String normTarget = normalizeClassName(targetKelas);
    return normTarget.isNotEmpty && normTarget == normStudent;
  }

  static bool isUnreadBy(Map<String, dynamic> data, String uid) {
    if (uid.isEmpty) return false;
    final dynamic rawReadBy = data['readBy'];
    if (rawReadBy is Iterable) {
      return !rawReadBy.map((e) => e.toString()).contains(uid);
    }
    return true;
  }

  static Future<void> initialize() async {
    if (kIsWeb || _isInitialized || !isMobilePlatform) return;
    try {
      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const DarwinInitializationSettings darwinSettings =
          DarwinInitializationSettings();
      const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _plugin.initialize(initSettings);

      if (defaultTargetPlatform == TargetPlatform.android) {
        const AndroidNotificationChannel channel = AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDesc,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        );

        final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
            _plugin.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        if (androidPlugin != null) {
          await androidPlugin.createNotificationChannel(channel);
          await androidPlugin.requestNotificationsPermission();
        }
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final IOSFlutterLocalNotificationsPlugin? iosPlugin =
            _plugin.resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      _isInitialized = true;
    } catch (_) {
      // Aman di platform desktop/web maupun bila izin notifikasi belum tersedia
    }
  }

  static Future<void> showLocalNotification({
    required String title,
    required String body,
    int? notificationId,
  }) async {
    if (kIsWeb || !isMobilePlatform) return;
    try {
      if (!_isInitialized) {
        await initialize();
      }
      if (!_isInitialized) return;
      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        ticker: 'VELORA',
        playSound: true,
        enableVibration: true,
      );
      const DarwinNotificationDetails iosDetails = DarwinNotificationDetails();
      const NotificationDetails details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      final int id = notificationId ??
          DateTime.now().millisecondsSinceEpoch.remainder(100000);
      await _plugin.show(id, title, body, details);
    } catch (_) {
      // Abaikan jika plugin tidak tersedia pada target platform saat ini
    }
  }

  static Future<void> sendSessionOpenedNotification({
    required String kelas,
    required String mataPelajaran,
    required String guruName,
    required String sessionId,
    int? pertemuanKe,
  }) async {
    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'type': 'sesi_dibuka',
        'title': 'Sesi Presensi Dibuka',
        'body':
            'Mata pelajaran $mataPelajaran ($kelas) oleh $guruName telah dibuka. Segera lakukan presensi.',
        'targetRole': 'siswa',
        'targetKelas': kelas,
        'targetKelasNormalized': normalizeClassName(kelas),
        'sessionId': sessionId,
        'mataPelajaran': mataPelajaran,
        'guruName': guruName,
        if (pertemuanKe != null) 'pertemuanKe': pertemuanKe,
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Tidak menghalangi proses pembukaan sesi jika notifikasi gagal ditulis
    }
  }

  static Future<void> sendIssueResolvedNotification({
    required String targetUserId,
    required String category,
    String adminNote = '',
    String? targetRole,
  }) async {
    if (targetUserId.trim().isEmpty) return;
    final String cleanNote = adminNote.trim();
    final String bodyText = cleanNote.isNotEmpty
        ? 'Laporan kendala Anda ($category) telah ditandai Selesai. Catatan Admin: "$cleanNote"'
        : 'Laporan kendala Anda ($category) telah ditinjau dan ditandai Selesai oleh Administrator.';

    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'type': 'kendala_selesai',
        'title': 'Laporan Kendala Selesai',
        'body': bodyText,
        'targetUserId': targetUserId.trim(),
        'targetRole': (targetRole ?? 'siswa').trim().toLowerCase(),
        'category': category,
        'adminNote': cleanNote,
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  static void _showForegroundSnackBar({
    required String title,
    required String body,
  }) {
    final ScaffoldMessengerState? messenger =
        scaffoldMessengerKey.currentState;
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF0B2454),
        duration: const Duration(seconds: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.white,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void startListeningForStudent({
    required String uid,
    required String kelas,
  }) {
    if (kIsWeb || uid.trim().isEmpty) return;
    final String normKelas = normalizeClassName(kelas);

    if (_studentSub != null &&
        _listeningUid == uid &&
        _listeningClassNorm == normKelas) {
      return;
    }

    stopListening();
    _listeningUid = uid;
    _listeningClassNorm = normKelas;
    _isInitialSnapshot = true;
    _listenStartedAt = DateTime.now();
    _seenDocIds.clear();

    _studentSub = FirebaseFirestore.instance
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots()
        .listen(
      (snapshot) {
        if (_isInitialSnapshot) {
          for (final doc in snapshot.docs) {
            _seenDocIds.add(doc.id);
          }
          _isInitialSnapshot = false;
          return;
        }

        for (final change in snapshot.docChanges) {
          if (change.type != DocumentChangeType.added) continue;
          final DocumentSnapshot<Map<String, dynamic>> doc = change.doc;
          if (_seenDocIds.contains(doc.id)) continue;
          _seenDocIds.add(doc.id);

          final Map<String, dynamic>? data = doc.data();
          if (data == null) continue;
          if (!matchesStudent(data: data, uid: uid, studentKelas: kelas)) {
            continue;
          }
          if (!isUnreadBy(data, uid)) continue;

          final dynamic createdRaw = data['createdAt'];
          if (createdRaw is Timestamp) {
            final DateTime createdDt = createdRaw.toDate();
            if (createdDt.isBefore(
              _listenStartedAt.subtract(const Duration(minutes: 2)),
            )) {
              continue;
            }
          }

          final String title =
              (data['title'] ?? 'Notifikasi VELORA').toString().trim();
          final String body = (data['body'] ?? '').toString().trim();
          if (body.isEmpty) continue;

          showLocalNotification(
            title: title,
            body: body,
            notificationId: doc.id.hashCode & 0x7fffffff,
          );
          _showForegroundSnackBar(title: title, body: body);
        }
      },
      onError: (_) {},
    );
  }

  static void stopListening() {
    try {
      _studentSub?.cancel();
    } catch (_) {}
    _studentSub = null;
    _listeningUid = null;
    _listeningClassNorm = null;
    _isInitialSnapshot = true;
    _seenDocIds.clear();
  }

  static Future<void> markAsRead(String docId, String uid) async {
    if (docId.isEmpty || uid.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('notifications')
          .doc(docId)
          .set(
        {
          'readBy': FieldValue.arrayUnion(<String>[uid]),
        },
        SetOptions(merge: true),
      );
    } catch (_) {}
  }

  static Future<void> markAllAsRead(List<String> docIds, String uid) async {
    if (docIds.isEmpty || uid.isEmpty) return;
    try {
      final WriteBatch batch = FirebaseFirestore.instance.batch();
      for (final String docId in docIds) {
        final DocumentReference<Map<String, dynamic>> ref =
            FirebaseFirestore.instance.collection('notifications').doc(docId);
        batch.set(
          ref,
          {
            'readBy': FieldValue.arrayUnion(<String>[uid]),
          },
          SetOptions(merge: true),
        );
      }
      await batch.commit();
    } catch (_) {}
  }
}
