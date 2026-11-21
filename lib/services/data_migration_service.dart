import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'class_service.dart';

/// Layanan pembersihan data dummy satu kali & sinkronisasi data asli
/// (tanpa membuat jadwal atau guru simulasi baru).
class DataMigrationService {
  DataMigrationService._();

  static bool _hasRunThisSession = false;

  static const List<String> schoolDays = <String>[
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
  ];

  static bool isLegacyClassName(String raw) {
    final String lower = raw.trim().toLowerCase();
    if (lower.isEmpty || lower == '-') return true;
    if (lower.contains('ipa') || lower.contains('ips')) return true;
    if (lower == 'kelas m' || lower == 'm') return true;
    return false;
  }

  static bool isWeekendDay(String rawHari) {
    final String lower = rawHari.trim().toLowerCase();
    return lower == 'sabtu' || lower == 'minggu';
  }

  static List<String> sanitizeClassList(Iterable<dynamic> rawList) {
    final List<String> cleaned = <String>[];
    final Set<String> seen = <String>{};
    for (final dynamic item in rawList) {
      final String s = item.toString().trim();
      if (isLegacyClassName(s)) continue;
      final String formatted =
          s.toLowerCase().startsWith('kelas ') ? s : 'Kelas $s';
      final String key = formatted.toLowerCase();
      if (seen.add(key)) {
        cleaned.add(formatted);
      }
    }
    return cleaned;
  }

  static String _normalizeNameKey(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\.+$'), '');
  }

  /// Menghapus akun uji coba ("5555555555555555", nisn "kkkkkkkkkk", atau kelas "Kelas M")
  /// beserta data perangkat tertautnya secara aman.
  static Future<void> cleanupTestAccounts() async {
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final QuerySnapshot<Map<String, dynamic>> allUsersSnap = await db
          .collection('users')
          .get()
          .timeout(const Duration(seconds: 6));

      for (final doc in allUsersSnap.docs) {
        if (doc.id == currentUid) continue;
        final Map<String, dynamic> data = doc.data();
        final String role =
            (data['role'] ?? '').toString().toLowerCase().trim();
        if (role == 'admin' || role == 'operator') continue;

        final String nama =
            (data['nama_lengkap'] ?? data['nama'] ?? '').toString().trim();
        final String nisn =
            (data['nisn'] ?? data['nisn_nip'] ?? data['nis_nip'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
        final String kelas =
            (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                .toString()
                .trim()
                .toLowerCase();

        final bool isTestAccount = nama == '5555555555555555' ||
            nisn == 'kkkkkkkkkk' ||
            kelas == 'kelas m' ||
            kelas == 'm';

        if (!isTestAccount) continue;

        await _cleanupLinkedDevicesForUser(db, doc.id);
        await doc.reference.delete();

        try {
          await db.collection('audit_logs').add({
            'action':
                'Membersihkan akun uji coba (${nama.isNotEmpty ? nama : doc.id})',
            'actor_name': 'Sistem',
            'actor_role': 'Sistem',
            'category': 'Hapus',
            'badge': 'Hapus',
            'timestamp': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
      }
    } catch (_) {
      // Abaikan jika offline atau izin terbatas
    }
  }

  static Future<void> _cleanupLinkedDevicesForUser(
    FirebaseFirestore db,
    String uid,
  ) async {
    try {
      final QuerySnapshot<Map<String, dynamic>> subDevices = await db
          .collection('users')
          .doc(uid)
          .collection('registeredDevices')
          .get()
          .timeout(const Duration(seconds: 4));
      for (final d in subDevices.docs) {
        await d.reference.delete();
      }
    } catch (_) {}

    for (final String field in const <String>['userId', 'uid', 'siswa_id']) {
      try {
        final QuerySnapshot<Map<String, dynamic>> devDocs = await db
            .collection('devices')
            .where(field, isEqualTo: uid)
            .get()
            .timeout(const Duration(seconds: 4));
        for (final d in devDocs.docs) {
          await d.reference.delete();
        }
      } catch (_) {}
    }
  }

  /// Pembersihan satu kali seluruh jadwal dummy di Firestore (dilindungi flag
  /// `settings/dummy_cleanup_v1`). Menghapus jadwal yang guruId maupun guruName-nya
  /// tidak cocok dengan guru asli terdaftar di `users`, serta menautkan `guruId`
  /// akurat pada jadwal milik guru asli.
  static Future<void> cleanupDummySchedulesOnce() async {
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final DocumentSnapshot<Map<String, dynamic>> flagDoc = await db
          .collection('settings')
          .doc('dummy_cleanup_v1')
          .get()
          .timeout(const Duration(seconds: 4));
      if (flagDoc.exists) return;

      // 1. Kumpulkan seluruh guru asli terdaftar di koleksi `users`
      final QuerySnapshot<Map<String, dynamic>> teachersSnap = await db
          .collection('users')
          .where('role', isEqualTo: 'guru')
          .get()
          .timeout(const Duration(seconds: 6));

      final Map<String, Map<String, dynamic>> realTeachersByUid =
          <String, Map<String, dynamic>>{};
      final Map<String, String> realTeacherUidByNormName = <String, String>{};

      for (final doc in teachersSnap.docs) {
        final Map<String, dynamic> data = doc.data();
        String nama =
            (data['nama_lengkap'] ?? data['nama'] ?? '').toString().trim();
        final String namaLower = nama.toLowerCase();
        final String emailLower =
            (data['email'] ?? '').toString().trim().toLowerCase();

        // Bersihkan field jurusan lama & selaraskan mapel inti guru terdaftar
        final bool isChristian =
            (namaLower.contains('christian') && namaLower.contains('nawipa')) ||
                emailLower.contains('christian');
        final bool isEirene =
            (namaLower.contains('eirene') && namaLower.contains('sumeke')) ||
                emailLower.contains('eirene');

        String primaryMapel =
            (data['mapel'] ?? data['mata_pelajaran'] ?? '').toString().trim();
        final List<String> mapelList = _readStringList(data['mapel_ampu']);
        if (primaryMapel.isEmpty && mapelList.isNotEmpty) {
          primaryMapel = mapelList.first;
        }

        if (isChristian) {
          primaryMapel = 'Informatika';
          await doc.reference.set({
            'mapel': 'Informatika',
            'mata_pelajaran': 'Informatika',
            'mapel_ampu': <String>['Informatika'],
            'jurusan': FieldValue.delete(),
          }, SetOptions(merge: true));
        } else if (isEirene) {
          primaryMapel = 'Matematika Wajib';
          await doc.reference.set({
            'mapel': 'Matematika Wajib',
            'mata_pelajaran': 'Matematika Wajib',
            'mapel_ampu': <String>['Matematika Wajib'],
            'jurusan': FieldValue.delete(),
          }, SetOptions(merge: true));
        } else {
          final List<String> rawClasses = _readStringList(
            data['kelas_ampu'] ?? data['kelasMengajar'],
          );
          if (rawClasses.any(isLegacyClassName) || data.containsKey('jurusan')) {
            final List<String> sanitized = sanitizeClassList(rawClasses);
            await doc.reference.set({
              'kelas_ampu': sanitized,
              'kelasMengajar': sanitized,
              'jurusan': FieldValue.delete(),
            }, SetOptions(merge: true));
          }
        }

        if (nama.isEmpty) {
          final String emailName =
              (data['email'] ?? '').toString().split('@').first;
          nama = emailName.isNotEmpty
              ? emailName[0].toUpperCase() + emailName.substring(1)
              : 'Guru';
        }

        realTeachersByUid[doc.id] = <String, dynamic>{
          'uid': doc.id,
          'name': nama,
          'mapel': primaryMapel,
        };
        realTeacherUidByNormName[_normalizeNameKey(nama)] = doc.id;
      }

      // 2. Pindai `schedules`: hapus semua jadwal dummy / non-guru asli / weekend / kelas lama
      final QuerySnapshot<Map<String, dynamic>> schedSnap = await db
          .collection('schedules')
          .get()
          .timeout(const Duration(seconds: 6));

      final WriteBatch batch = db.batch();
      int opsCount = 0;

      for (final doc in schedSnap.docs) {
        final Map<String, dynamic> s = doc.data();
        final String kelas = (s['kelas'] ?? '').toString().trim();
        final String hari = (s['hari'] ?? '').toString().trim();
        final String guruId =
            (s['guruId'] ?? s['guru_id'] ?? '').toString().trim();
        final String guruName =
            (s['guruName'] ?? s['nama_guru'] ?? s['guru'] ?? '')
                .toString()
                .trim();

        if (isLegacyClassName(kelas) || isWeekendDay(hari)) {
          batch.delete(doc.reference);
          opsCount++;
          continue;
        }

        // Cocokkan dengan guru asli di koleksi `users`
        String? matchedUid;
        if (guruId.isNotEmpty && realTeachersByUid.containsKey(guruId)) {
          matchedUid = guruId;
        } else if (guruName.isNotEmpty) {
          final String normG = _normalizeNameKey(guruName);
          if (realTeacherUidByNormName.containsKey(normG)) {
            matchedUid = realTeacherUidByNormName[normG];
          } else {
            // Pencocokan aman nama tanpa gelar jika titik/spasi berbeda tipis
            for (final MapEntry<String, Map<String, dynamic>> entry
                in realTeachersByUid.entries) {
              final String baseReal = entry.value['name']
                  .toString()
                  .split(',')
                  .first
                  .trim()
                  .toLowerCase();
              final String baseSched =
                  guruName.split(',').first.trim().toLowerCase();
              if (baseReal.isNotEmpty && baseReal == baseSched) {
                matchedUid = entry.key;
                break;
              }
            }
          }
        }

        // Jika tidak cocok dengan guru asli terdaftar -> HAPUS (jadwal dummy)
        if (matchedUid == null) {
          batch.delete(doc.reference);
          opsCount++;
          continue;
        }

        // Jadwal milik guru asli: pastikan guruId, guruName, dan mataPelajaran sinkron akurat
        final Map<String, dynamic> realTeacher = realTeachersByUid[matchedUid]!;
        final String realName = realTeacher['name'].toString();
        final String realMapel = realTeacher['mapel'].toString();
        final String currentMapel = (s['mataPelajaran'] ??
                s['mapel'] ??
                s['mata_pelajaran'] ??
                '')
            .toString()
            .trim();
        final String effectiveMapel =
            realMapel.isNotEmpty ? realMapel : currentMapel;

        batch.set(
          doc.reference,
          <String, dynamic>{
            'guruId': matchedUid,
            'guru_id': matchedUid,
            'guruName': realName,
            'nama_guru': realName,
            'guru': realName,
            if (effectiveMapel.isNotEmpty) ...<String, dynamic>{
              'mataPelajaran': effectiveMapel,
              'mapel': effectiveMapel,
              'mata_pelajaran': effectiveMapel,
            },
            'updated_at': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        opsCount++;
      }

      if (opsCount > 0) {
        await batch.commit();
      }

      // 3. Sinkronkan `kelasMengajar` setiap guru asli dengan jadwal nyatanya
      for (final Map<String, dynamic> teacher in realTeachersByUid.values) {
        await ClassService.syncTeacherClassesFromSchedules(
          teacherUid: teacher['uid'].toString(),
          teacherName: teacher['name'].toString(),
        );
      }

      // 4. Tandai pembersihan dummy selesai agar hanya berjalan satu kali
      try {
        await db.collection('settings').doc('dummy_cleanup_v1').set({
          'cleaned': true,
          'updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
    } catch (_) {
      // Abaikan jika offline atau izin terbatas
    }
  }

  static Future<void> runOnceIfNeeded() async {
    if (_hasRunThisSession) return;
    _hasRunThisSession = true;

    await cleanupTestAccounts();
    await ClassService.bootstrapFromActiveUsersIfEmpty();
    await cleanupDummySchedulesOnce();
  }

  static List<String> _readStringList(dynamic raw) {
    if (raw is Iterable) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return <String>[];
  }
}
