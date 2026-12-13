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

  static const String channelId = 'velora_attendance_channel';
  static const String _channelName = 'Notifikasi Presensi VELORA';
  static const String _channelDesc =
      'Notifikasi sesi presensi, kehadiran anak, pengumuman, dan laporan kendala SMA Negeri 2 Tondano';

  static const String topicAll = 'velora_all';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;

  // Listener khusus siswa
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _studentSub;
  static String? _listeningUid;
  static String? _listeningClassNorm;
  static bool _isInitialSnapshot = true;
  static DateTime _listenStartedAt = DateTime.now();
  static final Set<String> _seenDocIds = <String>{};

  // Listener khusus orang tua / wali
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _parentSub;
  static String? _listeningParentUid;
  static String? _listeningChildUid;
  static bool _isInitialParentSnapshot = true;
  static DateTime _parentListenStartedAt = DateTime.now();
  static final Set<String> _seenParentDocIds = <String>{};

  static String normalizeClassName(String raw) {
    return raw
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  /// Mensterilkan segmen nama topik FCM agar selalu valid (`[a-zA-Z0-9-_.~%]+`).
  static String sanitizeTopicSegment(String raw) {
    final String cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'umum' : cleaned;
  }

  static String roleTopic(String role) =>
      'velora_role_${sanitizeTopicSegment(role)}';

  static String classTopic(String kelas) =>
      'velora_class_${sanitizeTopicSegment(normalizeClassName(kelas))}';

  static String studentTopic(String studentUid) =>
      'velora_student_${sanitizeTopicSegment(studentUid)}';

  static bool matchesStudent({
    required Map<String, dynamic> data,
    required String uid,
    required String studentKelas,
  }) {
    final String targetUserId = (data['targetUserId'] ??
            data['targetUid'] ??
            data['target_uid'] ??
            '')
        .toString()
        .trim();
    final String targetRole =
        (data['targetRole'] ?? data['target_role'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
    if (targetUserId.isNotEmpty) {
      if (targetRole.isNotEmpty && targetRole != 'siswa') return false;
      return targetUserId == uid;
    }

    final String type = (data['type'] ?? '').toString().trim().toLowerCase();

    if (type == 'pengumuman' &&
        (targetRole == 'semua' || targetRole == 'siswa' || targetRole.isEmpty)) {
      return true;
    }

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

  static bool matchesParent({
    required Map<String, dynamic> data,
    required String parentUid,
    required String childUid,
  }) {
    final String targetUserId = (data['targetUserId'] ??
            data['targetUid'] ??
            data['target_uid'] ??
            '')
        .toString()
        .trim();
    final String targetRole =
        (data['targetRole'] ?? data['target_role'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
    if (targetUserId.isNotEmpty) {
      if (targetRole.isNotEmpty && targetRole != 'ortu') return false;
      return targetUserId == parentUid ||
          (childUid.trim().isNotEmpty && targetUserId == childUid.trim());
    }

    final String type = (data['type'] ?? '').toString().trim().toLowerCase();

    if (type == 'pengumuman' &&
        (targetRole == 'semua' || targetRole == 'ortu' || targetRole.isEmpty)) {
      return true;
    }

    if (targetRole != 'ortu') return false;

    final String targetStudentId =
        (data['targetStudentId'] ?? data['student_uid'] ?? '').toString().trim();
    return childUid.trim().isNotEmpty && targetStudentId == childUid.trim();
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
          channelId,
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
        channelId,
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

  /// Mengantrekan payload notifikasi push ke koleksi `fcm_queue` agar worker
  /// Cloud Functions / FCM Admin SDK dapat mengirim push saat aplikasi ditutup.
  static Future<void> _enqueueFcmDispatch({
    String? topic,
    String? targetUserId,
    required String title,
    required String body,
    required String type,
    Map<String, String> extraData = const <String, String>{},
  }) async {
    try {
      await FirebaseFirestore.instance.collection('fcm_queue').add({
        if (topic != null && topic.trim().isNotEmpty) 'topic': topic.trim(),
        if (targetUserId != null && targetUserId.trim().isNotEmpty)
          'targetUserId': targetUserId.trim(),
        'title': title,
        'body': body,
        'type': type,
        'channelId': channelId,
        'data': <String, String>{
          'type': type,
          'title': title,
          'body': body,
          ...extraData,
        },
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Jangan menggagalkan aksi utama jika antrean FCM tidak dapat ditulis
    }
  }

  static Future<void> sendSessionOpenedNotification({
    required String kelas,
    required String mataPelajaran,
    required String guruName,
    required String sessionId,
    int? pertemuanKe,
  }) async {
    final String topic = classTopic(kelas);
    const String title = 'Sesi Presensi Dibuka';
    final String body =
        'Mata pelajaran $mataPelajaran ($kelas) oleh $guruName telah dibuka. Segera lakukan presensi.';
    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'type': 'sesi_dibuka',
        'title': title,
        'body': body,
        'targetRole': 'siswa',
        'targetKelas': kelas,
        'targetKelasNormalized': normalizeClassName(kelas),
        'fcmTopic': topic,
        'sessionId': sessionId,
        'mataPelajaran': mataPelajaran,
        'guruName': guruName,
        if (pertemuanKe != null) 'pertemuanKe': pertemuanKe,
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _enqueueFcmDispatch(
        topic: topic,
        title: title,
        body: body,
        type: 'sesi_dibuka',
        extraData: <String, String>{
          'sessionId': sessionId,
          'kelas': kelas,
          'mataPelajaran': mataPelajaran,
        },
      );
    } catch (_) {
      // Tidak menghalangi proses pembukaan sesi jika notifikasi gagal ditulis
    }
  }

  /// Mengirim notifikasi personal standar (skema kanonik `targetUserId`, `targetRole`,
  /// `readBy`) sekaligus menjadwalkan push notification ke `fcm_queue`.
  static Future<void> sendDirectUserNotification({
    required String targetUserId,
    required String targetRole,
    required String type,
    required String title,
    required String body,
    String? targetStudentId,
    Map<String, String> extraData = const <String, String>{},
  }) async {
    final String cleanUid = targetUserId.trim();
    final String cleanStudentId = (targetStudentId ?? '').trim();
    final String cleanRole = targetRole.trim().toLowerCase();
    if (cleanUid.isEmpty && cleanStudentId.isEmpty) return;
    if (body.trim().isEmpty) return;

    final String? topic = (cleanRole == 'ortu' && cleanStudentId.isNotEmpty)
        ? studentTopic(cleanStudentId)
        : (cleanUid.isEmpty && cleanRole.isNotEmpty ? roleTopic(cleanRole) : null);

    try {
      await FirebaseFirestore.instance.collection('notifications').add(<String, dynamic>{
        'type': type.trim(),
        'title': title.trim(),
        'body': body.trim(),
        if (cleanUid.isNotEmpty) 'targetUserId': cleanUid,
        'targetRole': cleanRole.isEmpty ? 'siswa' : cleanRole,
        if (cleanStudentId.isNotEmpty) 'targetStudentId': cleanStudentId,
        if (topic != null) 'fcmTopic': topic,
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
        ...extraData,
      });
      await _enqueueFcmDispatch(
        targetUserId: cleanUid.isNotEmpty ? cleanUid : null,
        topic: cleanUid.isEmpty ? topic : null,
        title: title.trim(),
        body: body.trim(),
        type: type.trim(),
        extraData: extraData,
      );
    } catch (_) {}
  }

  static Future<void> sendIssueResolvedNotification({
    required String targetUserId,
    required String category,
    String adminNote = '',
    String? targetRole,
  }) async {
    if (targetUserId.trim().isEmpty) return;
    final String cleanNote = adminNote.trim();
    const String title = 'Laporan Kendala Selesai';
    final String bodyText = cleanNote.isNotEmpty
        ? 'Laporan kendala Anda ($category) telah ditandai Selesai. Catatan Admin: "$cleanNote"'
        : 'Laporan kendala Anda ($category) telah ditinjau dan ditandai Selesai oleh Administrator.';

    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'type': 'kendala_selesai',
        'title': title,
        'body': bodyText,
        'targetUserId': targetUserId.trim(),
        'targetRole': (targetRole ?? 'siswa').trim().toLowerCase(),
        'category': category,
        'adminNote': cleanNote,
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _enqueueFcmDispatch(
        targetUserId: targetUserId.trim(),
        title: title,
        body: bodyText,
        type: 'kendala_selesai',
        extraData: <String, String>{
          'category': category,
        },
      );
    } catch (_) {}
  }

  /// Mengirim notifikasi kehadiran siswa secara real-time kepada akun Orang Tua / Wali.
  static Future<void> sendParentAttendanceNotification({
    required String studentUid,
    required String studentName,
    required String kelas,
    required String mataPelajaran,
    required String status,
    String? metode,
    String? waktuLabel,
  }) async {
    final String cleanUid = studentUid.trim();
    if (cleanUid.isEmpty) return;

    final String topic = studentTopic(cleanUid);
    final String cleanMapel = mataPelajaran.trim().isNotEmpty
        ? mataPelajaran.trim()
        : 'Sesi Pembelajaran';
    final String methodSuffix =
        (metode != null && metode.trim().isNotEmpty) ? ' via ${metode.trim()}' : '';
    final String timeSuffix =
        (waktuLabel != null && waktuLabel.trim().isNotEmpty)
            ? ' pukul ${waktuLabel.trim()}'
            : '';

    final String title = 'Update Kehadiran $studentName';
    final String body =
        '$studentName ($kelas) tercatat $status pada $cleanMapel$methodSuffix$timeSuffix.';

    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'type': 'kehadiran_anak',
        'title': title,
        'body': body,
        'targetRole': 'ortu',
        'targetStudentId': cleanUid,
        'fcmTopic': topic,
        'kelas': kelas,
        'mataPelajaran': cleanMapel,
        'status': status,
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _enqueueFcmDispatch(
        topic: topic,
        title: title,
        body: body,
        type: 'kehadiran_anak',
        extraData: <String, String>{
          'studentUid': cleanUid,
          'kelas': kelas,
          'mataPelajaran': cleanMapel,
          'status': status,
        },
      );
    } catch (_) {}
  }

  /// Mengirim notifikasi push saat Administrator menyiarkan pengumuman baru.
  static Future<void> sendAnnouncementNotification({
    required String title,
    required String message,
    required String targetRole,
  }) async {
    final String normTarget = targetRole.trim().toLowerCase();
    final String topic =
        (normTarget.isEmpty || normTarget == 'semua') ? topicAll : roleTopic(normTarget);
    final String cleanTitle =
        title.trim().isNotEmpty ? title.trim() : 'Pengumuman Sekolah';
    final String cleanBody = message.trim();
    if (cleanBody.isEmpty) return;

    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'type': 'pengumuman',
        'title': cleanTitle,
        'body': cleanBody,
        'targetRole': normTarget.isEmpty ? 'semua' : normTarget,
        'fcmTopic': topic,
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _enqueueFcmDispatch(
        topic: topic,
        title: cleanTitle,
        body: cleanBody,
        type: 'pengumuman',
        extraData: <String, String>{
          'targetRole': normTarget.isEmpty ? 'semua' : normTarget,
        },
      );
    } catch (_) {}
  }

  static void showForegroundBanner({
    required String title,
    required String body,
  }) {
    _showForegroundSnackBar(title: title, body: body);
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
                fontWeight: FontWeight.w700,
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

  static void startListeningForParent({
    required String parentUid,
    required String childUid,
  }) {
    if (kIsWeb || parentUid.trim().isEmpty || childUid.trim().isEmpty) return;

    if (_parentSub != null &&
        _listeningParentUid == parentUid.trim() &&
        _listeningChildUid == childUid.trim()) {
      return;
    }

    stopListening();
    _listeningParentUid = parentUid.trim();
    _listeningChildUid = childUid.trim();
    _isInitialParentSnapshot = true;
    _parentListenStartedAt = DateTime.now();
    _seenParentDocIds.clear();

    _parentSub = FirebaseFirestore.instance
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(25)
        .snapshots()
        .listen(
      (snapshot) {
        if (_isInitialParentSnapshot) {
          for (final doc in snapshot.docs) {
            _seenParentDocIds.add(doc.id);
          }
          _isInitialParentSnapshot = false;
          return;
        }

        for (final change in snapshot.docChanges) {
          if (change.type != DocumentChangeType.added) continue;
          final DocumentSnapshot<Map<String, dynamic>> doc = change.doc;
          if (_seenParentDocIds.contains(doc.id)) continue;
          _seenParentDocIds.add(doc.id);

          final Map<String, dynamic>? data = doc.data();
          if (data == null) continue;
          if (!matchesParent(
            data: data,
            parentUid: parentUid.trim(),
            childUid: childUid.trim(),
          )) {
            continue;
          }
          if (!isUnreadBy(data, parentUid.trim())) continue;

          final dynamic createdRaw = data['createdAt'];
          if (createdRaw is Timestamp) {
            final DateTime createdDt = createdRaw.toDate();
            if (createdDt.isBefore(
              _parentListenStartedAt.subtract(const Duration(minutes: 2)),
            )) {
              continue;
            }
          }

          final String title =
              (data['title'] ?? 'Update Kehadiran Anak').toString().trim();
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

    try {
      _parentSub?.cancel();
    } catch (_) {}
    _parentSub = null;
    _listeningParentUid = null;
    _listeningChildUid = null;
    _isInitialParentSnapshot = true;
    _seenParentDocIds.clear();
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
