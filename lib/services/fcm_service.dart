import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import '../firebase_options.dart';
import 'notification_service.dart';

/// Handler top-level wajib beranotasi `@pragma('vm:entry-point')` untuk
/// memproses pesan Firebase Cloud Messaging (FCM) saat aplikasi berada di
/// latar belakang atau dalam kondisi tertutup (terminated).
@pragma('vm:entry-point')
Future<void> veloraFcmBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await Firebase.initializeApp();
      } else {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    }
  } catch (_) {}

  // Tampilkan notifikasi lokal apabila payload bersifat data-only (tanpa blok
  // notification native) sehingga perangkat tetap memunculkan heads-up alert.
  if (message.notification == null && message.data.isNotEmpty) {
    final String title =
        (message.data['title'] ?? 'Notifikasi VELORA').toString().trim();
    final String body = (message.data['body'] ?? '').toString().trim();
    if (body.isNotEmpty) {
      await NotificationService.initialize();
      await NotificationService.showLocalNotification(
        title: title,
        body: body,
        notificationId:
            (message.messageId ?? DateTime.now().toIso8601String()).hashCode &
                0x7fffffff,
      );
    }
  }
}

/// Layanan pusat integrasi Firebase Cloud Messaging (FCM) untuk VELORA:
/// - Permintaan izin notifikasi push Android 13+ & iOS
/// - Registrasi perangkat melalui API modern FCM v17 (`register`/`onRegistered`)
///   beserta sinkronisasi ID registrasi ke `users/{uid}`
/// - Berlangganan topik peran, kelas, dan siswa (`velora_all`, `velora_role_*`,
///   `velora_class_*`, `velora_student_*`)
/// - Penanganan pesan foreground, background tap, dan terminated initial message
class FcmService {
  FcmService._();

  static const String _prefsTopicsKey = 'velora_fcm_subscribed_topics';
  static const String _prefsRegIdKey = 'velora_fcm_registration_id';

  static bool _initialized = false;
  static String? _currentUid;
  static String? _lastSyncedSignature;
  static String? _latestRegistrationId;
  static StreamSubscription<RemoteMessage>? _onMessageSub;
  static StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  static StreamSubscription<String>? _onRegisteredSub;
  static StreamSubscription<String>? _onUnregisteredSub;

  static bool get isSupportedPlatform =>
      !kIsWeb && NotificationService.isMobilePlatform;

  static String get _platformLabel {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.android) return 'android';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    return defaultTargetPlatform.name;
  }

  /// Inisialisasi satu kali pada startup aplikasi (`main.dart`).
  static Future<void> initialize() async {
    if (!isSupportedPlatform || _initialized) return;
    _initialized = true;

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      _latestRegistrationId = prefs.getString(_prefsRegIdKey);

      final FirebaseMessaging messaging = FirebaseMessaging.instance;

      await messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      _onMessageSub?.cancel();
      _onMessageSub =
          FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

      _onMessageOpenedSub?.cancel();
      _onMessageOpenedSub =
          FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);

      final RemoteMessage? initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleOpenedMessage(initialMessage);
      }

      _onRegisteredSub?.cancel();
      _onRegisteredSub = messaging.onRegistered.listen((String regId) async {
        final String cleanId = regId.trim();
        if (cleanId.isEmpty) return;
        _latestRegistrationId = cleanId;
        try {
          final SharedPreferences p = await SharedPreferences.getInstance();
          await p.setString(_prefsRegIdKey, cleanId);
        } catch (_) {}
        final String? uid = _currentUid;
        if (uid != null && uid.isNotEmpty) {
          await _saveTokenToFirestore(uid: uid, token: cleanId);
        }
      });

      _onUnregisteredSub?.cancel();
      _onUnregisteredSub = messaging.onUnregistered.listen((_) async {
        _latestRegistrationId = null;
        try {
          final SharedPreferences p = await SharedPreferences.getInstance();
          await p.remove(_prefsRegIdKey);
        } catch (_) {}
      });

      await messaging.register();
    } catch (_) {
      // Tetap aman jika Google Play Services / FCM tidak tersedia pada emulator
    }
  }

  static void _handleForegroundMessage(RemoteMessage message) {
    final String title =
        (message.notification?.title ?? message.data['title'] ?? 'VELORA')
            .toString()
            .trim();
    final String body =
        (message.notification?.body ?? message.data['body'] ?? '')
            .toString()
            .trim();
    if (body.isEmpty) return;

    NotificationService.showLocalNotification(
      title: title,
      body: body,
      notificationId:
          (message.messageId ?? DateTime.now().toIso8601String()).hashCode &
              0x7fffffff,
    );
    NotificationService.showForegroundBanner(title: title, body: body);
  }

  static void _handleOpenedMessage(RemoteMessage message) {
    final String title =
        (message.notification?.title ?? message.data['title'] ?? '')
            .toString()
            .trim();
    final String body =
        (message.notification?.body ?? message.data['body'] ?? '')
            .toString()
            .trim();
    if (title.isEmpty && body.isEmpty) return;

    NotificationService.showForegroundBanner(
      title: title.isNotEmpty ? title : 'Notifikasi VELORA',
      body: body,
    );
  }

  static Future<void> _saveTokenToFirestore({
    required String uid,
    required String token,
  }) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set(
        <String, dynamic>{
          'fcm_token': token,
          'fcmToken': token,
          'fcm_tokens': FieldValue.arrayUnion(<String>[token]),
          'fcmTokens': FieldValue.arrayUnion(<String>[token]),
          'fcm_platform': _platformLabel,
          'fcm_updated_at': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (_) {}
  }

  /// Menyimpan ID registrasi FCM perangkat ke Firestore dan menyelaraskan topik
  /// sesuai peran aktif (`admin`, `operator`, `guru`, `siswa`, `ortu`).
  static Future<void> syncUserRegistration({
    required String uid,
    required String role,
    String? kelas,
    String? childUid,
  }) async {
    if (!isSupportedPlatform) return;
    final String cleanUid = uid.trim();
    if (cleanUid.isEmpty) return;

    final String cleanRole = role.trim().toLowerCase();
    final String cleanKelas = (kelas ?? '').trim();
    final String cleanChildUid = (childUid ?? '').trim();
    final String signature = '$cleanUid|$cleanRole|$cleanKelas|$cleanChildUid';

    if (_lastSyncedSignature == signature) return;
    _lastSyncedSignature = signature;
    _currentUid = cleanUid;

    try {
      final FirebaseMessaging messaging = FirebaseMessaging.instance;
      await messaging.register();

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? cachedId =
          _latestRegistrationId ?? prefs.getString(_prefsRegIdKey);
      if (cachedId != null && cachedId.trim().isNotEmpty) {
        await _saveTokenToFirestore(uid: cleanUid, token: cachedId.trim());
      }

      final Set<String> desiredTopics = <String>{
        NotificationService.topicAll,
        if (cleanRole.isNotEmpty) NotificationService.roleTopic(cleanRole),
      };

      if (cleanRole == 'siswa' &&
          cleanKelas.isNotEmpty &&
          cleanKelas != '-') {
        desiredTopics.add(NotificationService.classTopic(cleanKelas));
      }
      if (cleanRole == 'ortu' && cleanChildUid.isNotEmpty) {
        desiredTopics.add(NotificationService.studentTopic(cleanChildUid));
      }

      final Set<String> previousTopics =
          (prefs.getStringList(_prefsTopicsKey) ?? const <String>[]).toSet();

      for (final String staleTopic in previousTopics.difference(desiredTopics)) {
        try {
          await messaging.unsubscribeFromTopic(staleTopic);
        } catch (_) {}
      }
      for (final String topic in desiredTopics.difference(previousTopics)) {
        try {
          await messaging.subscribeToTopic(topic);
        } catch (_) {}
      }

      await prefs.setStringList(_prefsTopicsKey, desiredTopics.toList());
    } catch (_) {
      // Reset signature agar dapat dicoba lagi saat koneksi stabil
      _lastSyncedSignature = null;
    }
  }

  /// Melepas seluruh langganan topik FCM dan menghapus ID registrasi perangkat
  /// dari profil pengguna sebelum keluar akun.
  static Future<void> clearOnLogout({String? uid}) async {
    final String targetUid = (uid ?? _currentUid ?? '').trim();
    _lastSyncedSignature = null;
    _currentUid = null;

    if (!isSupportedPlatform) return;

    try {
      final FirebaseMessaging messaging = FirebaseMessaging.instance;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> subscribedTopics =
          prefs.getStringList(_prefsTopicsKey) ?? const <String>[];
      final String? cachedId =
          _latestRegistrationId ?? prefs.getString(_prefsRegIdKey);

      for (final String topic in subscribedTopics) {
        try {
          await messaging.unsubscribeFromTopic(topic);
        } catch (_) {}
      }
      await prefs.remove(_prefsTopicsKey);

      if (targetUid.isNotEmpty && cachedId != null && cachedId.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(targetUid)
            .set(
          <String, dynamic>{
            'fcm_tokens': FieldValue.arrayRemove(<String>[cachedId]),
            'fcmTokens': FieldValue.arrayRemove(<String>[cachedId]),
            'fcm_token': FieldValue.delete(),
            'fcmToken': FieldValue.delete(),
          },
          SetOptions(merge: true),
        );
      }

      await messaging.unregister();
      _latestRegistrationId = null;
      await prefs.remove(_prefsRegIdKey);
    } catch (_) {}
  }
}
