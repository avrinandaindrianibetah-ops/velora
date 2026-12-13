import 'dart:math';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/models/registered_device.dart';

export '../data/models/registered_device.dart';

class DeviceBindingService {
  static const int maxStudentDevices = 2;
  static const String _installIdPrefKey = 'velora_local_install_id_v1';
  static const String _cachedDeviceIdPrefKey = 'velora_cached_device_id_v1';
  static const String _cachedDeviceNamePrefKey = 'velora_cached_device_name_v1';

  static String? _memoryInstallId;

  /// True hanya pada aplikasi seluler asli (Android atau iPhone/iOS).
  static bool get isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Penguncian perangkat hanya berlaku ketat untuk role `siswa`.
  /// Role `admin`, `guru`, dan `operator` dibebaskan multi-perangkat (Mobile & Web).
  static bool shouldEnforceForRole(String role) {
    final String normalized = role.trim().toLowerCase();
    return normalized == 'siswa';
  }

  /// Membersihkan nilai metadata perangkat yang kosong atau bernilai placeholder ('unknown', 'null', dll.).
  static String _sanitizeToken(String? raw) {
    final String trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return '';
    final String lower = trimmed.toLowerCase();
    if (lower == 'unknown' ||
        lower == 'null' ||
        lower == 'none' ||
        lower == 'n/a' ||
        lower == 'generic' ||
        lower == 'unspecified' ||
        lower == '-') {
      return '';
    }
    return trimmed;
  }

  /// Menghasilkan ID acak instalasi lokal yang unik per pemasangan aplikasi.
  static String _generateRandomInstallId() {
    Random rng;
    try {
      rng = Random.secure();
    } catch (_) {
      rng = Random(DateTime.now().microsecondsSinceEpoch);
    }
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < 16; i++) {
      buffer.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString().toUpperCase();
  }

  /// Hash deterministik (dual 32-bit FNV-1a) yang konsisten di arsitektur 32-bit,
  /// 64-bit, Android, iOS, Desktop, maupun Web (tidak bergantung pada Dart String.hashCode).
  static String _stableHashHex(String input) {
    int h1 = 0x811C9DC5;
    int h2 = 0x9E3779B9;
    final List<int> units = input.codeUnits;
    for (int i = 0; i < units.length; i++) {
      final int c = units[i];
      h1 ^= c;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 ^= (c + i + 1);
      h2 = (h2 * 0x01000193) & 0xFFFFFFFF;
    }
    final String part1 = h1.toRadixString(16).padLeft(8, '0');
    final String part2 = h2.toRadixString(16).padLeft(8, '0');
    return '$part1$part2'.toUpperCase();
  }

  /// Mengambil atau membuat ID instalasi lokal yang tersimpan persisten di SharedPreferences.
  static Future<String> _getOrCreateLocalInstallId() async {
    if (_memoryInstallId != null && _memoryInstallId!.isNotEmpty) {
      return _memoryInstallId!;
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 3));
      final String existing =
          _sanitizeToken(prefs.getString(_installIdPrefKey));
      if (existing.isNotEmpty) {
        _memoryInstallId = existing;
        return existing;
      }
      final String generated = _generateRandomInstallId();
      _memoryInstallId = generated;
      try {
        await prefs
            .setString(_installIdPrefKey, generated)
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        // Tetap gunakan ID di memori apabila penyimpanan lokal gagal sesaat
      }
      return generated;
    } catch (_) {
      final String generated = _generateRandomInstallId();
      _memoryInstallId = generated;
      return generated;
    }
  }

  /// Menyimpan cache deviceId & deviceName di SharedPreferences agar stabil antar-login
  /// dan tidak berubah saat perangkat mendapat pembaruan patch keamanan OS.
  static Future<CurrentDeviceInfo?> _readCachedDeviceInfo() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      final String cachedId =
          _sanitizeToken(prefs.getString(_cachedDeviceIdPrefKey));
      final String cachedName =
          _sanitizeToken(prefs.getString(_cachedDeviceNamePrefKey));
      if (cachedId.isNotEmpty) {
        return CurrentDeviceInfo(
          deviceId: cachedId,
          deviceName: cachedName.isNotEmpty
              ? cachedName
              : inferDeviceName(cachedId),
        );
      }
    } catch (_) {
      // Abaikan kegagalan baca cache; lanjutkan deteksi perangkat
    }
    return null;
  }

  static Future<void> _saveCachedDeviceInfo(CurrentDeviceInfo info) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      await prefs.setString(_cachedDeviceIdPrefKey, info.deviceId);
      await prefs.setString(_cachedDeviceNamePrefKey, info.deviceName);
    } catch (_) {
      // Jangan blokir proses login jika penulisan cache gagal
    }
  }

  static String _formatAndroidDisplayName({
    required String brand,
    required String manufacturer,
    required String model,
    required String device,
  }) {
    final String cleanBrand = brand.isNotEmpty ? brand : manufacturer;
    final String cleanModel = model.isNotEmpty ? model : device;
    if (cleanBrand.isNotEmpty && cleanModel.isNotEmpty) {
      if (cleanModel.toLowerCase().startsWith(cleanBrand.toLowerCase())) {
        return cleanModel;
      }
      final String capBrand =
          cleanBrand[0].toUpperCase() + cleanBrand.substring(1);
      return '$capBrand $cleanModel';
    }
    if (cleanModel.isNotEmpty) return cleanModel;
    if (cleanBrand.isNotEmpty) {
      return '${cleanBrand[0].toUpperCase()}${cleanBrand.substring(1)} Android';
    }
    return 'Ponsel Android';
  }

  static Future<CurrentDeviceInfo> extractCurrentDeviceInfo() async {
    final String installId = await _getOrCreateLocalInstallId();

    try {
      final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();

      if (kIsWeb) {
        String browserLabel = 'Peramban Web';
        try {
          final WebBrowserInfo webInfo = await deviceInfo.webBrowserInfo
              .timeout(const Duration(seconds: 3));
          switch (webInfo.browserName) {
            case BrowserName.chrome:
              browserLabel = 'Chrome Web';
              break;
            case BrowserName.edge:
              browserLabel = 'Edge Web';
              break;
            case BrowserName.firefox:
              browserLabel = 'Firefox Web';
              break;
            case BrowserName.safari:
              browserLabel = 'Safari Web';
              break;
            case BrowserName.samsungInternet:
              browserLabel = 'Samsung Internet';
              break;
            default:
              browserLabel = 'Peramban Web';
          }
        } catch (_) {
          browserLabel = 'Peramban Web';
        }

        // Gunakan kembali ID Web yang sudah tersimpan persisten di localStorage/SharedPreferences
        // agar pembaruan versi browser tidak mengonsumsi slot perangkat kedua siswa.
        final CurrentDeviceInfo? cached = await _readCachedDeviceInfo();
        if (cached != null && cached.deviceId.startsWith('VELORA-WEB-')) {
          final String finalName =
              (cached.deviceName == 'Peramban Web' &&
                      browserLabel != 'Peramban Web')
                  ? browserLabel
                  : cached.deviceName;
          final CurrentDeviceInfo resolved = CurrentDeviceInfo(
            deviceId: cached.deviceId,
            deviceName: finalName,
          );
          if (finalName != cached.deviceName) {
            await _saveCachedDeviceInfo(resolved);
          }
          return resolved;
        }

        final String seed = 'WEB|$installId';
        final CurrentDeviceInfo info = CurrentDeviceInfo(
          deviceId: 'VELORA-WEB-${_stableHashHex(seed)}',
          deviceName: browserLabel,
        );
        await _saveCachedDeviceInfo(info);
        return info;
      }

      if (defaultTargetPlatform == TargetPlatform.android) {
        String brand = '';
        String manufacturer = '';
        String model = '';
        String device = '';
        String buildId = '';
        String hardware = '';

        try {
          final AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo
              .timeout(const Duration(seconds: 3));
          brand = _sanitizeToken(androidInfo.brand);
          manufacturer = _sanitizeToken(androidInfo.manufacturer);
          model = _sanitizeToken(androidInfo.model);
          device = _sanitizeToken(androidInfo.device);
          buildId = _sanitizeToken(androidInfo.id);
          hardware = _sanitizeToken(androidInfo.hardware);
        } catch (_) {
          // ROM khusus / HP spek rendah gagal mengembalikan AndroidDeviceInfo:
          // tetap lanjutkan menggunakan cache atau ID instalasi lokal aman.
        }

        final String readableName = _formatAndroidDisplayName(
          brand: brand,
          manufacturer: manufacturer,
          model: model,
          device: device,
        );

        // Jika sudah pernah menyimpan ID stabil di perangkat ini, gunakan ulang
        // sambil memperbarui nama tampilan jika sebelumnya masih generik.
        final CurrentDeviceInfo? cached = await _readCachedDeviceInfo();
        if (cached != null && cached.deviceId.startsWith('VELORA-ANDROID-')) {
          final String finalName =
              (cached.deviceName == 'Ponsel Android' &&
                      readableName != 'Ponsel Android')
                  ? readableName
                  : cached.deviceName;
          final CurrentDeviceInfo resolved = CurrentDeviceInfo(
            deviceId: cached.deviceId,
            deviceName: finalName,
          );
          if (finalName != cached.deviceName) {
            await _saveCachedDeviceInfo(resolved);
          }
          return resolved;
        }

        // Gabungkan brand, model, id perangkat, dan ID instalasi lokal SharedPreferences
        // sehingga dua HP identik atau ROM yang mengembalikan 'unknown' tidak saling menimpa.
        final String compositeSeed = [
          'ANDROID',
          brand.isNotEmpty ? brand : (manufacturer.isNotEmpty ? manufacturer : 'GEN'),
          model.isNotEmpty ? model : (device.isNotEmpty ? device : 'DEV'),
          buildId.isNotEmpty ? buildId : (hardware.isNotEmpty ? hardware : 'NOID'),
          installId,
        ].join('|');

        final CurrentDeviceInfo info = CurrentDeviceInfo(
          deviceId: 'VELORA-ANDROID-${_stableHashHex(compositeSeed)}',
          deviceName: readableName,
        );
        await _saveCachedDeviceInfo(info);
        return info;
      }

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final CurrentDeviceInfo? cached = await _readCachedDeviceInfo();
        if (cached != null && cached.deviceId.startsWith('VELORA-IOS-')) {
          return cached;
        }
        String vendorId = '';
        String modelName = 'Perangkat iOS';
        try {
          final IosDeviceInfo iosInfo = await deviceInfo.iosInfo
              .timeout(const Duration(seconds: 3));
          vendorId = _sanitizeToken(iosInfo.identifierForVendor);
          final String cleanName = _sanitizeToken(iosInfo.name);
          final String cleanModel = _sanitizeToken(iosInfo.model);
          if (cleanName.isNotEmpty) {
            modelName = cleanName;
          } else if (cleanModel.isNotEmpty) {
            modelName = cleanModel;
          }
        } catch (_) {
          // Gunakan fallback aman berbasis installId
        }
        // Tidak menyertakan systemVersion agar pembaruan minor iOS tidak mengubah ID perangkat.
        final String seed = 'IOS|$vendorId|$modelName|$installId';
        final CurrentDeviceInfo info = CurrentDeviceInfo(
          deviceId: 'VELORA-IOS-${_stableHashHex(seed)}',
          deviceName: modelName,
        );
        await _saveCachedDeviceInfo(info);
        return info;
      }

      if (defaultTargetPlatform == TargetPlatform.windows) {
        String rawSeed = 'WIN|$installId';
        String name = 'PC Windows';
        try {
          final WindowsDeviceInfo winInfo = await deviceInfo.windowsInfo
              .timeout(const Duration(seconds: 3));
          final String comp = _sanitizeToken(winInfo.computerName);
          final String devId = _sanitizeToken(winInfo.deviceId);
          final String prod = _sanitizeToken(winInfo.productName);
          rawSeed = 'WIN|$comp|$devId|$prod|$installId';
          if (comp.isNotEmpty) {
            name = 'Windows ($comp)';
          }
        } catch (_) {}
        return CurrentDeviceInfo(
          deviceId: 'VELORA-WIN-${_stableHashHex(rawSeed)}',
          deviceName: name,
        );
      }

      if (defaultTargetPlatform == TargetPlatform.macOS) {
        String rawSeed = 'MAC|$installId';
        String name = 'MacBook / macOS';
        try {
          final MacOsDeviceInfo macInfo = await deviceInfo.macOsInfo
              .timeout(const Duration(seconds: 3));
          final String comp = _sanitizeToken(macInfo.computerName);
          final String guid = _sanitizeToken(macInfo.systemGUID);
          final String model = _sanitizeToken(macInfo.model);
          rawSeed = 'MAC|$comp|$guid|$model|$installId';
          if (comp.isNotEmpty) {
            name = 'Mac ($comp)';
          }
        } catch (_) {}
        return CurrentDeviceInfo(
          deviceId: 'VELORA-MAC-${_stableHashHex(rawSeed)}',
          deviceName: name,
        );
      }

      if (defaultTargetPlatform == TargetPlatform.linux) {
        String rawSeed = 'LINUX|$installId';
        String name = 'Perangkat Linux';
        try {
          final LinuxDeviceInfo linuxInfo = await deviceInfo.linuxInfo
              .timeout(const Duration(seconds: 3));
          final String mid = _sanitizeToken(linuxInfo.machineId);
          final String pretty = _sanitizeToken(linuxInfo.prettyName);
          rawSeed = 'LINUX|$mid|$pretty|$installId';
          if (pretty.isNotEmpty) {
            name = pretty;
          }
        } catch (_) {}
        return CurrentDeviceInfo(
          deviceId: 'VELORA-LINUX-${_stableHashHex(rawSeed)}',
          deviceName: name,
        );
      }

      return CurrentDeviceInfo(
        deviceId: 'VELORA-DESKTOP-${_stableHashHex('DESKTOP|$installId')}',
        deviceName: 'Perangkat Desktop',
      );
    } catch (_) {
      final CurrentDeviceInfo? cached = await _readCachedDeviceInfo();
      if (cached != null) return cached;
      final String prefix = kIsWeb
          ? 'VELORA-WEB'
          : (defaultTargetPlatform == TargetPlatform.android
              ? 'VELORA-ANDROID'
              : (defaultTargetPlatform == TargetPlatform.iOS
                  ? 'VELORA-IOS'
                  : 'VELORA-DEVICE'));
      final CurrentDeviceInfo fallback = CurrentDeviceInfo(
        deviceId: '$prefix-${_stableHashHex('FALLBACK|$installId')}',
        deviceName: kIsWeb
            ? 'Peramban Web'
            : (defaultTargetPlatform == TargetPlatform.android
                ? 'Ponsel Android'
                : 'Perangkat Terdaftar'),
      );
      await _saveCachedDeviceInfo(fallback);
      return fallback;
    }
  }

  static String inferDeviceName(String deviceId, [Map<String, dynamic>? data]) {
    if (data != null) {
      final String rawName = (data['device_name'] ?? data['device_model'] ?? '')
          .toString()
          .trim();
      if (rawName.isNotEmpty && rawName != 'null') {
        return rawName;
      }
    }
    if (deviceId.startsWith('VELORA-IOS')) return 'Perangkat iOS Siswa';
    if (deviceId.startsWith('VELORA-ANDROID')) return 'Ponsel Android';
    if (deviceId.startsWith('VELORA-WEB')) return 'Peramban Web';
    return 'Perangkat Terdaftar';
  }

  static Timestamp? parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw;
    if (raw is DateTime) return Timestamp.fromDate(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      final DateTime? parsed = DateTime.tryParse(raw.trim());
      if (parsed != null) return Timestamp.fromDate(parsed);
    }
    return null;
  }

  /// Membaca seluruh perangkat tertaut dari dokumen user Firestore,
  /// termasuk kompatibilitas mundur terhadap field lama (saved_uuid/device_uuid/device_id/deviceId).
  static List<RegisteredDevice> parseStudentDevices(
    Map<String, dynamic> data,
  ) {
    final Map<String, RegisteredDevice> byId = {};
    final Timestamp? fallbackTs =
        parseTimestamp(data['last_login'] ?? data['updated_at']);

    // 1. Baca array baru `registeredDevices`
    final dynamic rawRegistered = data['registeredDevices'];
    if (rawRegistered is Iterable) {
      for (final dynamic entry in rawRegistered) {
        if (entry is Map) {
          final String id = (entry['deviceId'] ??
                  entry['device_id'] ??
                  entry['uuid'] ??
                  '')
              .toString()
              .trim();
          if (id.isEmpty || id == 'null') continue;
          final String rawName =
              (entry['deviceName'] ?? entry['device_name'] ?? '')
                  .toString()
                  .trim();
          final String name = (rawName.isNotEmpty && rawName != 'null')
              ? rawName
              : inferDeviceName(id, data);
          final Timestamp? ts =
              parseTimestamp(entry['lastActive'] ?? entry['last_active']) ??
                  fallbackTs;
          byId[id] = RegisteredDevice(
            deviceId: id,
            deviceName: name,
            lastActive: ts,
          );
        } else if (entry is String) {
          final String id = entry.trim();
          if (id.isEmpty || id == 'null') continue;
          byId.putIfAbsent(
            id,
            () => RegisteredDevice(
              deviceId: id,
              deviceName: inferDeviceName(id, data),
              lastActive: fallbackTs,
            ),
          );
        }
      }
    }

    // 2. Baca array `deviceIds` jika ada ID yang belum masuk
    final dynamic rawIds = data['deviceIds'];
    if (rawIds is Iterable) {
      for (final dynamic rawId in rawIds) {
        final String id = (rawId ?? '').toString().trim();
        if (id.isEmpty || id == 'null') continue;
        byId.putIfAbsent(
          id,
          () => RegisteredDevice(
            deviceId: id,
            deviceName: inferDeviceName(id, data),
            lastActive: fallbackTs,
          ),
        );
      }
    }

    // 3. Kompatibilitas mundur terhadap field tunggal lama
    final List<dynamic> legacyCandidates = [
      data['saved_uuid'],
      data['device_uuid'],
      data['device_id'],
      data['deviceId'],
    ];
    for (final dynamic rawLegacy in legacyCandidates) {
      final String id = (rawLegacy ?? '').toString().trim();
      if (id.isEmpty || id == 'null') continue;
      byId.putIfAbsent(
        id,
        () => RegisteredDevice(
          deviceId: id,
          deviceName: inferDeviceName(id, data),
          lastActive: fallbackTs,
        ),
      );
    }

    return byId.values.toList();
  }

  /// Menyusun payload Firestore untuk menyimpan daftar perangkat siswa
  /// beserta sinkronisasi field lama agar kompatibel di seluruh bagian aplikasi.
  static Map<String, dynamic> buildFirestorePayload(
    List<RegisteredDevice> devices, {
    bool updateLastLogin = false,
  }) {
    final List<Map<String, dynamic>> serialized =
        devices.map((d) => d.toMap()).toList();
    final List<String> ids = devices.map((d) => d.deviceId).toList();

    if (devices.isEmpty) {
      return {
        'registeredDevices': <Map<String, dynamic>>[],
        'deviceIds': <String>[],
        'saved_uuid': FieldValue.delete(),
        'device_uuid': FieldValue.delete(),
        'device_id': FieldValue.delete(),
        'deviceId': FieldValue.delete(),
        'device_name': FieldValue.delete(),
        'updated_at': FieldValue.serverTimestamp(),
      };
    }

    return {
      'registeredDevices': serialized,
      'deviceIds': ids,
      'saved_uuid': devices.first.deviceId,
      'device_uuid': devices.first.deviceId,
      'device_name': devices.first.deviceName,
      'device_id': FieldValue.delete(),
      'deviceId': FieldValue.delete(),
      if (updateLastLogin) 'last_login': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    };
  }

  static String formatLastActive(Timestamp? ts, {String fallback = 'Tersinkron'}) {
    if (ts == null) return fallback;
    final DateTime dt = ts.toDate();
    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final String d = dt.day.toString().padLeft(2, '0');
    final String m = months[dt.month - 1];
    final String h = dt.hour.toString().padLeft(2, '0');
    final String min = dt.minute.toString().padLeft(2, '0');
    return '$d $m ${dt.year} • $h:$min';
  }

  static String formatShortLastActive(
    Timestamp? ts, {
    String fallback = 'Tersinkron',
  }) {
    if (ts == null) return fallback;
    final DateTime dt = ts.toDate();
    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final String d = dt.day.toString().padLeft(2, '0');
    final String m = months[dt.month - 1];
    final String h = dt.hour.toString().padLeft(2, '0');
    final String min = dt.minute.toString().padLeft(2, '0');
    return '$d $m $h:$min';
  }
}
