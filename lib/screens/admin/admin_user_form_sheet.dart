import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/platform_io_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/schedule_import_service.dart';
import '../../data/repositories/subject_service.dart';
import '../../services/device_binding_service.dart';
import '../../widgets/common/responsive_container.dart';
import '../../widgets/common/student_attendance_history_widgets.dart';
import '../../widgets/pickers/grouped_class_picker.dart';
import '../../widgets/pickers/subject_picker_sheet.dart';
import '../../widgets/pickers/teacher_code_picker_sheet.dart';

class AdminUserFormSheet {
  static Future<String> _createAuthUserWithoutLogout(
    String email,
    String password,
  ) async {
    final FirebaseApp secondaryApp = await Firebase.initializeApp(
      name: 'SecondaryUserCreator_${DateTime.now().millisecondsSinceEpoch}',
      options: Firebase.app().options,
    );
    try {
      final UserCredential cred =
          await FirebaseAuth.instanceFor(app: secondaryApp)
              .createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return cred.user!.uid;
    } finally {
      await secondaryApp.delete();
    }
  }

  static List<String> _parseCommaList(String raw, List<String> fallback) {
    final List<String> parsed = raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    return parsed.isNotEmpty ? parsed : fallback;
  }

  static void showAddOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Tambah Pengguna Baru',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              Material(
                color: Colors.transparent,
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Icon(Icons.person_add, color: Colors.white),
                  ),
                  title: const Text(
                    'Isi Manual (Satu per Satu)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'Buat akun Admin, Guru, atau Siswa baru',
                  ),
                  onTap: () {
                    final NavigatorState rootNav = Navigator.of(
                      context,
                      rootNavigator: true,
                    );
                    Navigator.pop(ctx);
                    rootNav.push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => const _AdminUserFormPage(),
                      ),
                    );
                  },
                ),
              ),
              const Divider(),
              Material(
                color: Colors.transparent,
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.accent,
                    child: Icon(Icons.upload_file, color: Colors.white),
                  ),
                  title: const Text(
                    'Impor Massal dari CSV',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'Urutan kolom: nama, email, kata sandi, peran (siswa/guru/admin), NISN/NIP, kelas/mapel',
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _importUsersFromCsv(context);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _importUsersFromCsv(BuildContext context) async {
    final List<PlatformFile> pickedFiles = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    if (pickedFiles.isEmpty) return;

    final String? csvText = await readPlatformFileAsUtf8(pickedFiles.first);
    if (csvText == null || csvText.trim().isEmpty) return;

    final List<List<dynamic>> fields =
        await Stream<String>.value(csvText).transform(csv.decoder).toList();

    int successCount = 0;
    for (int i = 1; i < fields.length; i++) {
      final List<dynamic> row = fields[i];
      if (row.length < 6) continue;

      final String nama = row[0].toString().trim();
      final String rawEmail = row[1].toString().trim();
      final String email = rawEmail.contains('@')
          ? rawEmail
          : '$rawEmail@velora.sman2tondano.sch.id';
      final String pass = row[2].toString().trim();
      final String role = row[3].toString().trim().toLowerCase();
      final String id = row[4].toString().trim();
      final String extra = row[5].toString().trim();

      try {
        final String uid = await _createAuthUserWithoutLogout(email, pass);
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'uid': uid,
          'nama_lengkap': nama,
          'email': email,
          'role': role,
          'nisn_nip': id,
          'nis_nip': id,
          if (role == 'siswa') ...{
            'kelas': ClassService.normalizeToStandardClassName(extra) ??
                (extra.isNotEmpty
                    ? extra
                    : ClassService.standardClassNames.first),
            'tahun_ajaran': '2026/2027',
            'semester': 'Ganjil',
            'status_akun': 'Aktif',
            'status': 'Aktif',
            'registeredDevices': <Map<String, dynamic>>[],
            'deviceIds': <String>[],
          },
          if (role == 'guru') ...{
            'mapel': extra,
            'mata_pelajaran': extra,
            'mapel_ampu': _parseCommaList(extra, const []),
            'kelas_ampu': const <String>[],
            'kelasMengajar': const <String>[],
          },
        });
        successCount++;
      } catch (_) {
        // Lanjut ke baris berikutnya jika Email sudah terdaftar
      }
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Impor selesai: $successCount akun berhasil ditambahkan.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  static void showEditUser(
    BuildContext context,
    String docId,
    Map<String, dynamic> data,
  ) {
    Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _AdminUserFormPage(
          docId: docId,
          initialData: data,
        ),
      ),
    );
  }

  /// Menghapus dokumen pengguna beserta subkoleksi / koleksi perangkat tertaut,
  /// serta menjalankan Safe Unlink agar seluruh jadwal tetap utuh.
  static Future<void> deleteUserDocAndLinkedDevices(String docId) async {
    final FirebaseFirestore db = FirebaseFirestore.instance;

    // Safe Unlink: lepaskan `guru_uid` & `guru_nama` tanpa menghapus jadwal atau `kode_guru`
    try {
      await ScheduleImportService.unlinkTeacherFromSchedules(docId);
    } catch (_) {}

    try {
      final QuerySnapshot<Map<String, dynamic>> subDevices = await db
          .collection('users')
          .doc(docId)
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
            .where(field, isEqualTo: docId)
            .get()
            .timeout(const Duration(seconds: 4));
        for (final d in devDocs.docs) {
          await d.reference.delete();
        }
      } catch (_) {}
    }

    await db.collection('users').doc(docId).delete();
  }

  /// Menampilkan dialog konfirmasi tegas lalu menghapus akun permanen dan mencatat audit log.
  static Future<bool> confirmAndDeleteUser(
    BuildContext context, {
    required String docId,
    required String nama,
  }) async {
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (docId.isEmpty || docId == currentUid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xFFDC2626),
          content: Text('Anda tidak dapat menghapus akun Admin yang sedang aktif.'),
        ),
      );
      return false;
    }

    final String cleanName = nama.trim().isNotEmpty ? nama.trim() : 'Pengguna';
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.delete_forever_rounded,
              color: Color(0xFFDC2626),
              size: 24,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Hapus Akun Permanen',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0B2454),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Hapus permanen akun $cleanName? Data akun dan perangkat tertaut akan dihapus dari sistem.',
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF334155),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              minimumSize: const Size(110, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Hapus Akun',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return false;

    try {
      await deleteUserDocAndLinkedDevices(docId);

      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';
      try {
        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action': 'Menghapus akun pengguna ($cleanName)',
          'actor_name': actorName,
          'category': 'Kelola Data',
          'badge': 'Hapus',
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (_) {}

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.success,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            content: const Text('Akun berhasil dihapus'),
          ),
        );
      }
      return true;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFFDC2626),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            content: const Text(
              'Gagal menghapus akun. Periksa koneksi internet lalu coba lagi.',
            ),
          ),
        );
      }
      return false;
    }
  }
}

class _AdminUserFormPage extends StatefulWidget {
  final String? docId;
  final Map<String, dynamic>? initialData;

  const _AdminUserFormPage({
    this.docId,
    this.initialData,
  });

  @override
  State<_AdminUserFormPage> createState() => _AdminUserFormPageState();
}

class _AdminUserFormPageState extends State<_AdminUserFormPage> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _softBg = Color(0xFFF3F6FC);
  static const Color _readOnlyBg = Color(0xFFEAF0F8);
  static const Color _fieldBorder = Color(0xFFDCE5F2);
  static const Color _dangerRed = Color(0xFFDC2626);

  static const List<String> _defaultAcademicYears = <String>[
    '2025/2026',
    '2026/2027',
    '2027/2028',
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _idCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();

  late List<String> _availableAcademicYears;
  late List<SubjectItem> _availableSubjectItems;
  List<TeacherCodeSummary> _teacherCodeSummaries = const <TeacherCodeSummary>[];
  bool _isLoadingTeacherCodes = true;

  String _selectedRole = 'siswa';
  String _initialRole = 'siswa';
  String _initialSavedId = '';

  String? _selectedKelas;
  String _selectedTahunAjaran = '2026/2027';
  String _selectedSemester = 'Ganjil';
  String _initialAccountStatus = 'Aktif';
  String _selectedAccountStatus = 'Aktif';
  final Set<String> _selectedMapel = <String>{};
  final Set<String> _selectedKelasAmpu = <String>{};
  String _initialKodeGuru = '';
  String _selectedKodeGuru = '';

  String _nextAutoAdminId = 'ADMIN-SMAN2-01';
  bool _isLoadingAdminId = true;

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _hasAttemptedSubmit = false;
  bool _hasInteractedMapel = false;
  bool _hasInteractedKelasAmpu = false;

  String? _emailServerError;
  String? _passwordServerError;
  String? _kodeGuruConflictError;
  String? _generalErrorBanner;

  bool get _isEdit => widget.docId != null;

  @override
  void initState() {
    super.initState();
    _availableAcademicYears = List<String>.from(_defaultAcademicYears);
    _availableSubjectItems = List<SubjectItem>.from(
      SubjectService.defaultSubjects,
    );

    final Map<String, dynamic>? data = widget.initialData;
    if (data != null) {
      _nameCtrl.text = (data['nama_lengkap'] ?? '').toString().trim();
      _initialSavedId =
          (data['nisn_nip'] ?? data['nis_nip'] ?? '').toString().trim();
      _idCtrl.text = _initialSavedId;
      _emailCtrl.text = (data['email'] ?? '').toString().trim();

      final String rawRole =
          (data['role'] ?? 'siswa').toString().toLowerCase().trim();
      if (rawRole == 'guru') {
        _selectedRole = 'guru';
      } else if (rawRole == 'admin' || rawRole == 'operator') {
        _selectedRole = 'admin';
      } else {
        _selectedRole = 'siswa';
      }
      _initialRole = _selectedRole;

      final String existingKelas = (data['kelas'] ?? '').toString().trim();
      if (existingKelas.isNotEmpty && existingKelas != '-') {
        _selectedKelas =
            ClassService.normalizeToStandardClassName(existingKelas) ??
                existingKelas;
      }

      final String existingYear =
          (data['tahun_ajaran'] ?? '').toString().trim();
      if (existingYear.isNotEmpty && existingYear != '-') {
        _addUniqueOption(_availableAcademicYears, existingYear);
        _selectedTahunAjaran = existingYear;
      }

      final String existingSemester =
          (data['semester'] ?? 'Ganjil').toString().trim().toLowerCase();
      _selectedSemester = existingSemester == 'genap' ? 'Genap' : 'Ganjil';

      final String rawAccountStatus =
          (data['status_akun'] ?? data['status'] ?? 'Aktif')
              .toString()
              .trim()
              .toLowerCase();
      if (rawAccountStatus == 'lulus') {
        _initialAccountStatus = 'Lulus';
      } else if (rawAccountStatus == 'nonaktif' ||
          rawAccountStatus == 'non-aktif' ||
          rawAccountStatus == 'tidak aktif') {
        _initialAccountStatus = 'Nonaktif';
      } else {
        _initialAccountStatus = 'Aktif';
      }
      _selectedAccountStatus = _initialAccountStatus;

      final List<String> parsedMapel = _extractStringList(
        data['mapel_ampu'],
        fallbackRaw: data['mapel'] ?? data['mata_pelajaran'],
      );
      for (final String mapel in parsedMapel) {
        final String canonical = _upsertSubjectItem(mapel);
        _selectedMapel.add(canonical);
      }

      final List<String> parsedKelasAmpu = _extractStringList(
        data['kelas_ampu'] ?? data['kelasMengajar'],
      );
      for (final String kelas in parsedKelasAmpu) {
        _selectedKelasAmpu.add(
          ClassService.normalizeToStandardClassName(kelas) ?? kelas,
        );
      }

      final String existingKodeGuru =
          (data['kode_guru'] ?? data['kodeGuru'] ?? '')
              .toString()
              .trim()
              .toUpperCase();
      _initialKodeGuru = existingKodeGuru;
      _selectedKodeGuru = existingKodeGuru;
    }

    _loadFirestoreOptionsAndAdminId();
    _loadTeacherCodeSummaries();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _idCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  String _upsertSubjectItem(String candidate, {String kategori = 'Pilihan'}) {
    final String clean = candidate.trim();
    if (clean.isEmpty || clean == '-') return clean;
    final int idx = _availableSubjectItems.indexWhere(
      (item) => item.nama.toLowerCase() == clean.toLowerCase(),
    );
    if (idx != -1) {
      return _availableSubjectItems[idx].nama;
    }
    _availableSubjectItems.add(
      SubjectItem(id: '', nama: clean, kategori: kategori),
    );
    return clean;
  }

  TeacherCodeSummary? _findSummaryForCode(String code) {
    final String clean = code.trim().toUpperCase();
    if (clean.isEmpty) return null;
    for (final TeacherCodeSummary item in _teacherCodeSummaries) {
      if (item.code == clean) return item;
    }
    return null;
  }

  Future<void> _loadTeacherCodeSummaries() async {
    try {
      final List<TeacherCodeSummary> summaries =
          await ScheduleImportService.fetchTeacherCodeSummaries();
      if (!mounted) return;
      setState(() {
        _teacherCodeSummaries = summaries;
        _isLoadingTeacherCodes = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingTeacherCodes = false);
    }
  }

  String _addUniqueOption(List<String> target, String candidate) {
    final String clean = candidate.trim();
    if (clean.isEmpty || clean == '-') return clean;
    final int existingIndex = target.indexWhere(
      (item) => item.toLowerCase() == clean.toLowerCase(),
    );
    if (existingIndex != -1) {
      return target[existingIndex];
    }
    target.add(clean);
    return clean;
  }

  List<String> _extractStringList(dynamic raw, {dynamic fallbackRaw}) {
    final List<String> result = <String>[];
    if (raw is Iterable) {
      for (final dynamic item in raw) {
        final String text = item.toString().trim();
        if (text.isNotEmpty && text != '-') {
          result.add(text);
        }
      }
    } else if (raw is String && raw.trim().isNotEmpty && raw.trim() != '-') {
      for (final String part in raw.split(',')) {
        final String text = part.trim();
        if (text.isNotEmpty && text != '-') {
          result.add(text);
        }
      }
    }

    if (result.isEmpty && fallbackRaw != null) {
      final String fallbackStr = fallbackRaw.toString().trim();
      if (fallbackStr.isNotEmpty && fallbackStr != '-') {
        for (final String part in fallbackStr.split(',')) {
          final String text = part.trim();
          if (text.isNotEmpty && text != '-') {
            result.add(text);
          }
        }
      }
    }
    return result;
  }

  Future<void> _loadFirestoreOptionsAndAdminId() async {
    try {
      final List<dynamic> results = await Future.wait<dynamic>(<Future<dynamic>>[
        FirebaseFirestore.instance
            .collection('users')
            .get()
            .timeout(const Duration(seconds: 5)),
        SubjectService.getSubjects(onlyActive: true)
            .timeout(const Duration(seconds: 5))
            .catchError((_) => const <SubjectItem>[]),
      ]);

      final QuerySnapshot<Map<String, dynamic>> snapshot =
          results[0] as QuerySnapshot<Map<String, dynamic>>;
      final List<SubjectItem> masterSubjects = results[1] as List<SubjectItem>;

      final List<String> extraSubjects = <String>[];
      final List<String> extraYears = <String>[];

      int adminCount = 0;
      int maxAdminSeq = 0;
      final RegExp adminIdPattern = RegExp(
        r'^ADMIN-SMAN2-(\d+)$',
        caseSensitive: false,
      );

      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snapshot.docs) {
        final Map<String, dynamic> data = doc.data();
        final String role =
            (data['role'] ?? '').toString().toLowerCase().trim();

        if (role == 'admin' || role == 'operator') {
          adminCount++;
          final String existingId =
              (data['nisn_nip'] ?? data['nis_nip'] ?? '').toString().trim();
          final RegExpMatch? match = adminIdPattern.firstMatch(existingId);
          if (match != null) {
            final int parsedNum = int.tryParse(match.group(1) ?? '') ?? 0;
            if (parsedNum > maxAdminSeq) {
              maxAdminSeq = parsedNum;
            }
          }
        }

        for (final String m in _extractStringList(
          data['mapel_ampu'],
          fallbackRaw: data['mapel'] ?? data['mata_pelajaran'],
        )) {
          if (m.toLowerCase() == 'matematika peminatan') {
            extraSubjects.add('Matematika Tingkat Lanjut');
          } else {
            extraSubjects.add(m);
          }
        }

        final String tahun = (data['tahun_ajaran'] ?? '').toString().trim();
        if (RegExp(r'^\d{4}/\d{4}$').hasMatch(tahun)) {
          extraYears.add(tahun);
        }
      }

      final int nextSeq = math.max(adminCount, maxAdminSeq) + 1;
      final String generatedId =
          'ADMIN-SMAN2-${nextSeq.toString().padLeft(2, '0')}';

      if (!mounted) return;
      extraSubjects.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      extraYears.sort();

      setState(() {
        _nextAutoAdminId = generatedId;
        _isLoadingAdminId = false;

        for (final SubjectItem item in masterSubjects) {
          final int idx = _availableSubjectItems.indexWhere(
            (s) => s.nama.toLowerCase() == item.nama.toLowerCase(),
          );
          if (idx == -1) {
            _availableSubjectItems.add(item);
          } else {
            _availableSubjectItems[idx] = item;
          }
        }
        for (final String s in extraSubjects) {
          _upsertSubjectItem(s);
        }
        for (final String y in extraYears) {
          _addUniqueOption(_availableAcademicYears, y);
        }

        // Jika admin sudah memilih peran Admin saat query selesai, isi otomatis ID Admin
        if (_selectedRole == 'admin' &&
            (!_isEdit || _initialRole != 'admin' || _idCtrl.text.trim().isEmpty)) {
          _idCtrl.text = _nextAutoAdminId;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingAdminId = false;
        if (_selectedRole == 'admin' && _idCtrl.text.trim().isEmpty) {
          _idCtrl.text = _nextAutoAdminId;
        }
      });
    }
  }

  void _onRoleChanged(String? nextRole) {
    if (nextRole == null || nextRole == _selectedRole) return;
    setState(() {
      _selectedRole = nextRole;
      // Bersihkan controller ID terlebih dahulu agar sisa teks peran sebelumnya tidak tertinggal
      _idCtrl.clear();

      if (_selectedRole == 'admin') {
        if (_isEdit && _initialRole == 'admin' && _initialSavedId.isNotEmpty) {
          _idCtrl.text = _initialSavedId;
        } else if (!_isLoadingAdminId) {
          _idCtrl.text = _nextAutoAdminId;
        }
      }

      _emailServerError = null;
      _passwordServerError = null;
      _kodeGuruConflictError = null;
      _generalErrorBanner = null;
      _hasAttemptedSubmit = false;
      _hasInteractedMapel = false;
      _hasInteractedKelasAmpu = false;
    });
  }

  String? _validateNama(String? value) {
    final String trimmed = (value ?? '').trim();
    final int letterCount = RegExp(r'[a-zA-Z]').allMatches(trimmed).length;
    if (trimmed.isEmpty || letterCount < 3) {
      return 'Nama lengkap wajib diisi (minimal 3 huruf)';
    }
    return null;
  }

  String? _validateId(String? value) {
    final String trimmed = (value ?? '').trim();
    if (_selectedRole == 'siswa') {
      if (trimmed.isEmpty) {
        return 'NISN wajib diisi';
      }
      if (!RegExp(r'^\d+$').hasMatch(trimmed)) {
        return 'NISN hanya boleh berisi angka';
      }
      if (trimmed.length != 10) {
        return 'NISN harus terdiri dari 10 digit angka';
      }
      return null;
    }

    if (_selectedRole == 'guru') {
      if (trimmed.isEmpty) {
        return 'NIP wajib diisi';
      }
      if (!RegExp(r'^\d+$').hasMatch(trimmed)) {
        return 'NIP hanya boleh berisi angka';
      }
      if (trimmed.length < 8 || trimmed.length > 18) {
        return 'NIP harus terdiri dari 8–18 digit angka';
      }
      return null;
    }

    // Role Admin: ID dibuat otomatis oleh sistem
    if (trimmed.isEmpty) {
      return _isLoadingAdminId
          ? 'Sedang menyiapkan ID Admin otomatis...'
          : 'ID Admin wajib tersedia';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    if (_emailServerError != null) {
      return _emailServerError;
    }
    final String raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return 'Email wajib diisi';
    }
    if (RegExp(r'\s').hasMatch(raw)) {
      return 'Email tidak boleh mengandung spasi';
    }
    final List<String> parts = raw.split('@');
    if (parts.length != 2) {
      return 'Format alamat email tidak valid';
    }
    final String localPart = parts[0];
    if (localPart.length < 5) {
      return "Nama Email sebelum '@' minimal 5 karakter";
    }
    final RegExp emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]{5,}@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailRegex.hasMatch(raw)) {
      return 'Format alamat email tidak valid';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (_passwordServerError != null) {
      return _passwordServerError;
    }
    final String raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return 'Kata sandi awal wajib diisi';
    }
    if (raw.length < 6) {
      return 'Kata sandi minimal 6 karakter';
    }
    return null;
  }

  InputDecoration _buildInputDecoration({
    required String label,
    String? hint,
    String? helperText,
    Widget? prefixIcon,
    Widget? suffixIcon,
    Color? fillColor,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helperText,
      helperStyle: const TextStyle(
        fontSize: 11,
        color: Color(0xFF64748B),
        fontWeight: FontWeight.w500,
      ),
      hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
      labelStyle: const TextStyle(
        fontSize: 13.5,
        color: Color(0xFF475569),
        fontWeight: FontWeight.w600,
      ),
      floatingLabelStyle: const TextStyle(
        fontSize: 13.5,
        color: _navyDark,
        fontWeight: FontWeight.bold,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: fillColor ?? _softBg,
      isDense: true,
      errorMaxLines: 2,
      errorStyle: const TextStyle(
        color: _dangerRed,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _navyDark, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _dangerRed, width: 1.4),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _dangerRed, width: 1.8),
      ),
    );
  }

  bool _isSetMatchingCaseInsensitive(
    Iterable<String> current,
    Iterable<String> target,
  ) {
    final Set<String> a = current
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet();
    final Set<String> b = target
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet();
    return a.length == b.length && a.containsAll(b);
  }

  bool _shouldShowSyncScheduleSuggestion(TeacherCodeSummary? summary) {
    if (_selectedRole != 'guru' || _selectedKodeGuru.isEmpty) return false;
    if (summary == null) return false;
    if (summary.subjects.isEmpty && summary.classes.isEmpty) return false;
    if (_selectedMapel.isEmpty && _selectedKelasAmpu.isEmpty) return false;

    final bool mapelAligned = summary.subjects.isEmpty ||
        _isSetMatchingCaseInsensitive(_selectedMapel, summary.subjects);
    final bool kelasAligned = summary.classes.isEmpty ||
        _isSetMatchingCaseInsensitive(_selectedKelasAmpu, summary.classes);
    return !(mapelAligned && kelasAligned);
  }

  void _applyScheduleSummaryToForm(TeacherCodeSummary summary) {
    setState(() {
      if (summary.subjects.isNotEmpty) {
        _selectedMapel.clear();
        for (final String mapel in summary.subjects) {
          final String canonical = _upsertSubjectItem(mapel);
          _selectedMapel.add(canonical);
        }
        _hasInteractedMapel = true;
      }
      if (summary.classes.isNotEmpty) {
        _selectedKelasAmpu
          ..clear()
          ..addAll(summary.classes);
        _hasInteractedKelasAmpu = true;
      }
      _generalErrorBanner = null;
    });
  }

  Future<void> _openTeacherCodePicker() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();

    if (_isLoadingTeacherCodes && _teacherCodeSummaries.isEmpty) {
      await _loadTeacherCodeSummaries();
    }
    if (!mounted) return;

    final List<TeacherCodeSummary> summaries = _teacherCodeSummaries.isNotEmpty
        ? _teacherCodeSummaries
        : ScheduleImportService.officialTeacherCodes
            .map(
              (code) => TeacherCodeSummary(
                code: code,
                subjects: const <String>[],
                classes: const <String>[],
                sessionCount: 0,
              ),
            )
            .toList();

    final String? picked = await showTeacherCodePickerSheet(
      context: context,
      summaries: summaries,
      selectedCode: _selectedKodeGuru,
      currentUserUid: widget.docId,
    );
    if (picked == null || !mounted) return;

    final String cleanCode = picked.trim().toUpperCase();
    final TeacherCodeSummary? summary = _findSummaryForCode(cleanCode);
    final bool canAutoPrefill = cleanCode.isNotEmpty &&
        _selectedMapel.isEmpty &&
        _selectedKelasAmpu.isEmpty &&
        summary != null &&
        (summary.subjects.isNotEmpty || summary.classes.isNotEmpty);

    setState(() {
      _selectedKodeGuru = cleanCode;
      _kodeGuruConflictError = null;
      _generalErrorBanner = null;

      if (canAutoPrefill) {
        for (final String mapel in summary.subjects) {
          final String canonical = _upsertSubjectItem(mapel);
          _selectedMapel.add(canonical);
        }
        _selectedKelasAmpu.addAll(summary.classes);
      }
    });
  }

  Future<void> _openMultiSubjectPicker() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();

    final List<String>? picked = await showMultiSubjectPickerSheet(
      context: context,
      subjects: _availableSubjectItems,
      selectedSubjects: _selectedMapel,
      onAddNewSubject: (String nama, String kategori) async {
        try {
          await SubjectService.addSubject(nama: nama, kategori: kategori);
        } catch (_) {
          // Tetap tambahkan secara lokal jika offline atau sudah terdaftar
        }
        final SubjectItem item = SubjectItem(
          id: '',
          nama: nama,
          kategori: kategori,
        );
        if (mounted) {
          setState(() {
            _upsertSubjectItem(nama, kategori: kategori);
          });
        }
        return item;
      },
    );

    if (picked == null || !mounted) return;
    setState(() {
      _hasInteractedMapel = true;
      _selectedMapel
        ..clear()
        ..addAll(picked.map((m) => _upsertSubjectItem(m)));
      _generalErrorBanner = null;
    });
  }

  Future<void> _openMultiClassPicker(List<String> teacherClassOptions) async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();

    final List<String>? picked = await showMultiGroupedClassPicker(
      context: context,
      classes: teacherClassOptions,
      selectedClasses: _selectedKelasAmpu,
      title: 'Kelas Mengajar',
      subtitle: 'Dikelompokkan berdasarkan tingkat',
    );

    if (picked == null || !mounted) return;
    setState(() {
      _hasInteractedKelasAmpu = true;
      _selectedKelasAmpu
        ..clear()
        ..addAll(picked);
      _generalErrorBanner = null;
    });
  }

  Widget _buildTeacherCodeField() {
    final TeacherCodeSummary? summary = _findSummaryForCode(_selectedKodeGuru);
    final bool hasCode = _selectedKodeGuru.isNotEmpty;
    final bool hasError = _kodeGuruConflictError != null;
    final bool showSyncAction = _shouldShowSyncScheduleSuggestion(summary);

    final String summaryLine = summary != null && summary.subjects.isNotEmpty
        ? '${summary.subjects.join(', ')} • ${summary.sessionCount} sesi'
        : (summary != null ? '${summary.sessionCount} sesi' : '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: _softBg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _isLoading ? null : _openTeacherCodePicker,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: hasError ? _dangerRed : _fieldBorder,
                  width: hasError ? 1.4 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.badge_outlined,
                        size: 17,
                        color: hasError ? _dangerRed : _navyDark,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Inisial Jadwal',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.headingStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: hasError ? _dangerRed : _navyDark,
                          ),
                        ),
                      ),
                      Text(
                        'Opsional',
                        style: AppTypography.bodyStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkMuted,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      if (!hasCode)
                        Expanded(
                          child: Text(
                            'Belum ditautkan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: AppTypography.inkHint,
                              height: 1.3,
                            ),
                          ),
                        )
                      else ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _navyDark,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _selectedKodeGuru,
                            style: AppTypography.headingStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            summaryLine.isNotEmpty
                                ? summaryLine
                                : 'Inisial $_selectedKodeGuru',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.tabularNumStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppTypography.inkBody,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: _navyDark,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 10),
            child: Text(
              _kodeGuruConflictError!,
              style: AppTypography.bodyStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: _dangerRed,
                height: 1.3,
              ),
            ),
          ),
        if (showSyncAction && summary != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _isLoading
                  ? null
                  : () => _applyScheduleSummaryToForm(summary),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.sync_rounded,
                      size: 14,
                      color: _brightBlue,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Sesuaikan mapel & kelas dengan jadwal $_selectedKodeGuru',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _brightBlue,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCompactMultiSelectField({
    required String label,
    required IconData icon,
    required String placeholder,
    required List<String> selectedItems,
    required String emptyErrorMessage,
    required bool showEmptyError,
    required VoidCallback onOpenPicker,
    required ValueChanged<String> onRemoveItem,
  }) {
    final bool hasError = showEmptyError && selectedItems.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: _softBg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _isLoading ? null : onOpenPicker,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: hasError ? _dangerRed : _fieldBorder,
                  width: hasError ? 1.4 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        icon,
                        size: 17,
                        color: hasError ? _dangerRed : _navyDark,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.headingStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: hasError ? _dangerRed : _navyDark,
                          ),
                        ),
                      ),
                      Text(
                        'Ubah',
                        style: AppTypography.headingStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _brightBlue,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  if (selectedItems.isEmpty)
                    Text(
                      placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: AppTypography.inkHint,
                        height: 1.3,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: selectedItems.map((String item) {
                        return Container(
                          padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F5FF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _fieldBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  item,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodyStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _navyDark,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _isLoading
                                    ? null
                                    : () => onRemoveItem(item),
                                child: const Padding(
                                  padding: EdgeInsets.all(2),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                    color: _navyDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 10),
            child: Text(
              emptyErrorMessage,
              style: AppTypography.bodyStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: _dangerRed,
                height: 1.3,
              ),
            ),
          ),
      ],
    );
  }

  Future<bool> _confirmDeactivateStudent(
    String nama,
    String targetStatus,
  ) async {
    final bool isNonaktif = targetStatus == 'Nonaktif';
    final Color accentColor = isNonaktif ? _dangerRed : _brightBlue;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isNonaktif
                    ? Icons.person_off_rounded
                    : Icons.school_rounded,
                color: accentColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Konfirmasi Status Siswa',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: _navyDark,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Ubah status $nama menjadi $targetStatus?\n\n'
          'Seluruh perangkat yang tertaut pada akun ini akan otomatis dilepas dan siswa tidak dapat masuk ke aplikasi. Riwayat presensi lama tetap tersimpan dengan aman.',
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF475569),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Batal',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Ya, Tandai $targetStatus',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _handleSubmit() async {
    FocusScope.of(context).unfocus();

    // Pastikan ID Admin sudah terisi otomatis jika peran Admin dipilih
    if (_selectedRole == 'admin' && _idCtrl.text.trim().isEmpty) {
      if (_isLoadingAdminId) {
        await _loadFirestoreOptionsAndAdminId();
      }
      if (mounted && _idCtrl.text.trim().isEmpty) {
        _idCtrl.text = _nextAutoAdminId;
      }
    }

    setState(() {
      _emailServerError = null;
      _passwordServerError = null;
      _kodeGuruConflictError = null;
      _generalErrorBanner = null;
      _hasAttemptedSubmit = true;
    });

    final bool isFormValid = _formKey.currentState?.validate() ?? false;
    final bool isGuruChoicesValid = _selectedRole != 'guru' ||
        (_selectedMapel.isNotEmpty && _selectedKelasAmpu.isNotEmpty);

    if (!isFormValid || !isGuruChoicesValid) {
      setState(() {
        _generalErrorBanner = 'Periksa kembali kolom yang bertanda merah';
      });
      return;
    }

    final String nama = _nameCtrl.text.trim();
    final bool isDeactivatingStudent = _isEdit &&
        _selectedRole == 'siswa' &&
        _selectedAccountStatus != 'Aktif' &&
        _selectedAccountStatus != _initialAccountStatus;

    if (isDeactivatingStudent) {
      final bool confirmed = await _confirmDeactivateStudent(
        nama,
        _selectedAccountStatus,
      );
      if (!confirmed || !mounted) return;
    }

    setState(() => _isLoading = true);

    try {
      // Validasi integritas 1-to-1 `kode_guru` sebelum membuat/menyimpan akun
      if (_selectedRole == 'guru' && _selectedKodeGuru.isNotEmpty) {
        final ({String uid, String nama})? conflict =
            await ScheduleImportService.findTeacherCodeConflict(
          kodeGuru: _selectedKodeGuru,
          excludeUid: widget.docId,
        );
        if (conflict != null) {
          _loadTeacherCodeSummaries();
          if (!mounted) return;
          final String msg =
              'Inisial $_selectedKodeGuru sudah digunakan oleh ${conflict.nama}';
          setState(() {
            _isLoading = false;
            _kodeGuruConflictError = msg;
            _generalErrorBanner = msg;
          });
          return;
        }
      }

      final String idValue = _selectedRole == 'admin' &&
              _idCtrl.text.trim().isEmpty
          ? _nextAutoAdminId
          : _idCtrl.text.trim();
      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';

      if (!_isEdit) {
        final String emailToCreate = _emailCtrl.text.trim().toLowerCase();
        final String password = _passCtrl.text.trim();

        final String uid =
            await AdminUserFormSheet._createAuthUserWithoutLogout(
          emailToCreate,
          password,
        );

        final Map<String, dynamic> payload = <String, dynamic>{
          'uid': uid,
          'nama_lengkap': nama,
          'email': emailToCreate,
          'role': _selectedRole,
          'nisn_nip': idValue,
          'nis_nip': idValue,
        };

        if (_selectedRole == 'siswa') {
          payload['kelas'] =
              _selectedKelas ?? ClassService.standardClassNames.first;
          payload['tahun_ajaran'] = _selectedTahunAjaran;
          payload['semester'] = _selectedSemester;
          payload['status_akun'] = 'Aktif';
          payload['status'] = 'Aktif';
          payload['registeredDevices'] = <Map<String, dynamic>>[];
          payload['deviceIds'] = <String>[];
          payload['saved_uuid'] = null;
          payload['device_uuid'] = null;
        } else if (_selectedRole == 'guru') {
          final List<String> mapelList = _selectedMapel.toList()
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
          final List<String> kelasList = _selectedKelasAmpu.toList()
            ..sort(ClassService.compareClassNames);
          payload['mapel'] = mapelList.first;
          payload['mata_pelajaran'] = mapelList.first;
          payload['mapel_ampu'] = mapelList;
          payload['kelas_ampu'] = kelasList;
          payload['kelasMengajar'] = kelasList;
          payload['kode_guru'] = _selectedKodeGuru;
        }

        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set(payload);

        int linkedScheduleCount = 0;
        if (_selectedRole == 'guru' && _selectedKodeGuru.isNotEmpty) {
          linkedScheduleCount =
              await ScheduleImportService.syncTeacherToSchedules(
            guruUid: uid,
            guruNama: nama,
            kodeGuru: _selectedKodeGuru,
          );
        }

        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action': linkedScheduleCount > 0
              ? 'Menambahkan guru $nama (inisial $_selectedKodeGuru, tertaut ke $linkedScheduleCount jadwal)'
              : 'Menambahkan pengguna baru ($nama)',
          'actor_name': actorName,
          'category': 'Kelola Data',
          'badge': 'Pengguna',
          'timestamp': FieldValue.serverTimestamp(),
        });

        if (!mounted) return;
        final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop(true);
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              linkedScheduleCount > 0
                  ? 'Akun guru tersimpan dan ditautkan ke $linkedScheduleCount sesi jadwal $_selectedKodeGuru'
                  : 'Akun berhasil dibuat',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        final bool changedFromGuruToOther =
            _initialRole == 'guru' && _selectedRole != 'guru';

        final Map<String, dynamic> updatePayload = <String, dynamic>{
          'nama_lengkap': nama,
          'nisn_nip': idValue,
          'nis_nip': idValue,
          'role': _selectedRole,
          'jurusan': FieldValue.delete(),
        };

        if (changedFromGuruToOther) {
          updatePayload['kode_guru'] = '';
        }

        if (_selectedRole == 'siswa') {
          updatePayload['kelas'] =
              _selectedKelas ?? ClassService.standardClassNames.first;
          updatePayload['tahun_ajaran'] = _selectedTahunAjaran;
          updatePayload['semester'] = _selectedSemester;
          updatePayload['status_akun'] = _selectedAccountStatus;
          updatePayload['status'] = _selectedAccountStatus;

          if (_selectedAccountStatus != _initialAccountStatus) {
            updatePayload['status_updated_at'] = FieldValue.serverTimestamp();
          }

          if (_selectedAccountStatus != 'Aktif') {
            updatePayload.addAll(
              DeviceBindingService.buildFirestorePayload(const []),
            );
          }
        } else if (_selectedRole == 'guru') {
          final List<String> mapelList = _selectedMapel.toList()
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
          final List<String> kelasList = _selectedKelasAmpu.toList()
            ..sort(ClassService.compareClassNames);
          updatePayload['mapel'] = mapelList.first;
          updatePayload['mata_pelajaran'] = mapelList.first;
          updatePayload['mapel_ampu'] = mapelList;
          updatePayload['kelas_ampu'] = kelasList;
          updatePayload['kelasMengajar'] = kelasList;
          updatePayload['kode_guru'] = _selectedKodeGuru;
        }

        await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.docId!)
            .set(updatePayload, SetOptions(merge: true));

        int linkedScheduleCount = 0;
        int unlinkedScheduleCount = 0;
        final String effectiveNewCode =
            _selectedRole == 'guru' ? _selectedKodeGuru : '';

        if (changedFromGuruToOther) {
          // Safe Unlink wajib saat peran diubah dari guru ke siswa/admin
          unlinkedScheduleCount =
              await ScheduleImportService.unlinkTeacherFromSchedules(
            widget.docId!,
          );
        } else if (_selectedRole == 'guru') {
          linkedScheduleCount =
              await ScheduleImportService.syncTeacherToSchedules(
            guruUid: widget.docId!,
            guruNama: nama,
            kodeGuru: effectiveNewCode,
            previousKodeGuru: _initialKodeGuru,
          );
        }

        try {
          if (isDeactivatingStudent) {
            await FirebaseFirestore.instance.collection('audit_logs').add({
              'action':
                  'Menandai siswa $nama sebagai $_selectedAccountStatus & melepas perangkat',
              'actor_name': actorName,
              'category': 'Perangkat',
              'badge': _selectedAccountStatus,
              'timestamp': FieldValue.serverTimestamp(),
            });
          } else {
            await FirebaseFirestore.instance.collection('audit_logs').add({
              'action': linkedScheduleCount > 0
                  ? 'Memperbarui guru $nama (inisial $effectiveNewCode, tertaut ke $linkedScheduleCount jadwal)'
                  : 'Memperbarui data $_selectedRole ($nama)',
              'actor_name': actorName,
              'category': 'Kelola Data',
              'badge': 'Data',
              'timestamp': FieldValue.serverTimestamp(),
            });
          }
        } catch (_) {}

        if (!mounted) return;
        final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop(true);
        final String successMsg;
        if (isDeactivatingStudent) {
          successMsg =
              'Status $nama diubah menjadi $_selectedAccountStatus dan perangkat dilepas.';
        } else if (changedFromGuruToOther && unlinkedScheduleCount > 0) {
          successMsg =
              'Peran diperbarui dan tautan $unlinkedScheduleCount jadwal telah dilepas.';
        } else if (_selectedRole == 'guru' &&
            effectiveNewCode.isNotEmpty &&
            linkedScheduleCount > 0) {
          successMsg =
              'Akun guru tersimpan dan ditautkan ke $linkedScheduleCount sesi jadwal $effectiveNewCode';
        } else if (_initialKodeGuru.isNotEmpty && effectiveNewCode.isEmpty) {
          successMsg =
              'Akun guru tersimpan dan tautan jadwal $_initialKodeGuru telah dilepas.';
        } else {
          successMsg = 'Data pengguna berhasil diperbarui';
        }
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(successMsg),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } on StateError catch (e) {
      if (!mounted) return;
      final String msg = e.message.toString();
      setState(() {
        _isLoading = false;
        _kodeGuruConflictError = msg;
        _generalErrorBanner = msg;
      });
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      String? emailErr;
      String? passErr;
      String bannerMsg = 'Periksa kembali kolom yang bertanda merah';

      switch (e.code) {
        case 'email-already-in-use':
          emailErr = 'Alamat Email ini sudah digunakan oleh akun lain.';
          break;
        case 'invalid-email':
          emailErr = 'Format alamat email tidak valid';
          break;
        case 'weak-password':
          passErr = 'Kata sandi terlalu lemah. Gunakan minimal 6 karakter.';
          break;
        case 'network-request-failed':
          bannerMsg =
              'Koneksi internet bermasalah. Periksa jaringan lalu coba lagi.';
          break;
        case 'operation-not-allowed':
          bannerMsg =
              'Pendaftaran akun menggunakan Email belum diaktifkan di sistem.';
          break;
        case 'too-many-requests':
          bannerMsg =
              'Terlalu banyak percobaan pendaftaran. Silakan tunggu sebentar.';
          break;
        default:
          bannerMsg =
              'Gagal membuat akun. Periksa data yang diisi lalu coba lagi.';
      }

      setState(() {
        _isLoading = false;
        _emailServerError = emailErr;
        _passwordServerError = passErr;
        _generalErrorBanner = bannerMsg;
      });
      _formKey.currentState?.validate();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _generalErrorBanner =
            'Gagal menyimpan data pengguna. Periksa koneksi internet lalu coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAdminRole = _selectedRole == 'admin';
    final String idLabel = _selectedRole == 'guru'
        ? 'NIP'
        : isAdminRole
            ? 'ID Admin'
            : 'NISN';
    final String idHint = _selectedRole == 'guru'
        ? 'Masukkan NIP (8–18 digit)'
        : isAdminRole
            ? (_isLoadingAdminId
                ? 'Menyiapkan ID Admin otomatis...'
                : _nextAutoAdminId)
            : 'Masukkan 10 digit NISN';
    final List<TextInputFormatter> idFormatters = _selectedRole == 'siswa'
        ? <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ]
        : _selectedRole == 'guru'
            ? <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(18),
              ]
            : const <TextInputFormatter>[];
    final TextInputType idKeyboardType =
        isAdminRole ? TextInputType.text : TextInputType.number;

    return Scaffold(
      backgroundColor: _softBg,
      appBar: AppBar(
        backgroundColor: _navyDark,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isEdit ? 'Edit Pengguna' : 'Tambah Pengguna',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.headingStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyStyle(
                color: Colors.white70,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
      body: ResponsiveContainer(
        maxWidth: 760,
        child: StreamBuilder<List<SchoolClass>>(
          stream: ClassService.streamClasses(),
          builder: (context, classesSnapshot) {
            final List<String> liveClasses = (classesSnapshot.data ?? const [])
                .map((c) => c.nama)
                .toList();
            final List<String> studentClassOptions =
                List<String>.from(liveClasses);

            // Pengaman fallback otomatis ke rombel valid pertama (`Kelas X-A`) bila state lama tidak ada di Firestore
            String? effectiveSelectedKelas;
            if (studentClassOptions.isNotEmpty) {
              if (_selectedKelas != null &&
                  studentClassOptions.contains(_selectedKelas)) {
                effectiveSelectedKelas = _selectedKelas;
              } else if (_selectedKelas != null &&
                  _selectedKelas!.trim().isNotEmpty) {
                final String? normalized =
                    ClassService.normalizeToStandardClassName(_selectedKelas!);
                if (normalized != null &&
                    studentClassOptions.contains(normalized)) {
                  effectiveSelectedKelas = normalized;
                } else {
                  effectiveSelectedKelas = studentClassOptions.first;
                }
                if (effectiveSelectedKelas != _selectedKelas) {
                  final String fallbackValue = effectiveSelectedKelas;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    if (_selectedKelas != fallbackValue) {
                      setState(() => _selectedKelas = fallbackValue);
                    }
                  });
                }
              }
            }

            final List<String> teacherClassOptions =
                List<String>.from(liveClasses);
            for (final String k in _selectedKelasAmpu) {
              final String? normalized =
                  ClassService.normalizeToStandardClassName(k);
              final String resolved =
                  (normalized != null && teacherClassOptions.contains(normalized))
                      ? normalized
                      : k;
              if (!teacherClassOptions.contains(resolved)) {
                teacherClassOptions.add(resolved);
              }
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                if (_generalErrorBanner != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: _dangerRed,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _generalErrorBanner!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _dangerRed,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // 1. PERAN PENGGUNA
                DropdownButtonFormField<String>(
                  initialValue: _selectedRole,
                  isExpanded: true,
                  decoration: _buildInputDecoration(
                    label: 'Peran Pengguna',
                    prefixIcon: const Icon(
                      Icons.badge_outlined,
                      size: 18,
                      color: _navyDark,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'siswa', child: Text('Siswa')),
                    DropdownMenuItem(value: 'guru', child: Text('Guru')),
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  ],
                  onChanged: _isLoading ? null : _onRoleChanged,
                ),
                const SizedBox(height: 12),

                // 2. NAMA LENGKAP
                TextFormField(
                  controller: _nameCtrl,
                  enabled: !_isLoading,
                  textCapitalization: TextCapitalization.words,
                  decoration: _buildInputDecoration(
                    label: 'Nama Lengkap',
                    hint: 'Masukkan nama lengkap',
                    prefixIcon: const Icon(
                      Icons.person_outline_rounded,
                      size: 18,
                      color: _navyDark,
                    ),
                  ),
                  validator: _validateNama,
                  onChanged: (_) {
                    if (_generalErrorBanner != null) {
                      setState(() => _generalErrorBanner = null);
                    }
                  },
                ),
                const SizedBox(height: 12),

                // 3. NISN / NIP / ID ADMIN (Otomatis & readOnly khusus peran Admin)
                TextFormField(
                  key: ValueKey<String>('id_input_$_selectedRole'),
                  controller: _idCtrl,
                  enabled: !_isLoading,
                  readOnly: isAdminRole,
                  keyboardType: idKeyboardType,
                  inputFormatters: idFormatters,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight:
                        isAdminRole ? FontWeight.bold : FontWeight.normal,
                    color: isAdminRole ? _navyDark : const Color(0xFF0F172A),
                  ),
                  decoration: _buildInputDecoration(
                    label: idLabel,
                    hint: idHint,
                    helperText: isAdminRole
                        ? 'ID Admin dibuat otomatis oleh sistem'
                        : null,
                    fillColor: isAdminRole ? _readOnlyBg : _softBg,
                    prefixIcon: Icon(
                      isAdminRole
                          ? Icons.admin_panel_settings_outlined
                          : Icons.pin_outlined,
                      size: 18,
                      color: _navyDark,
                    ),
                    suffixIcon: isAdminRole
                        ? const Icon(
                            Icons.lock_outline_rounded,
                            size: 16,
                            color: Color(0xFF64748B),
                          )
                        : null,
                  ),
                  validator: _validateId,
                  onChanged: (_) {
                    if (_generalErrorBanner != null) {
                      setState(() => _generalErrorBanner = null);
                    }
                  },
                ),
                const SizedBox(height: 12),

                // 4. EMAIL & KATA SANDI AWAL
                if (!_isEdit) ...[
                  TextFormField(
                    controller: _emailCtrl,
                    enabled: !_isLoading,
                    keyboardType: TextInputType.emailAddress,
                    decoration: _buildInputDecoration(
                      label: 'Email',
                      hint: 'Masukkan alamat email',
                      prefixIcon: const Icon(
                        Icons.mail_outline_rounded,
                        size: 18,
                        color: _navyDark,
                      ),
                    ),
                    validator: _validateEmail,
                    onChanged: (_) {
                      if (_emailServerError != null ||
                          _generalErrorBanner != null) {
                        setState(() {
                          _emailServerError = null;
                          _generalErrorBanner = null;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passCtrl,
                    enabled: !_isLoading,
                    obscureText: _obscurePassword,
                    decoration: _buildInputDecoration(
                      label: 'Kata Sandi Awal',
                      hint: 'Minimal 6 karakter',
                      prefixIcon: const Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: _navyDark,
                      ),
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? 'Tampilkan kata sandi'
                            : 'Sembunyikan kata sandi',
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 18,
                          color: const Color(0xFF64748B),
                        ),
                        onPressed: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                      ),
                    ),
                    validator: _validatePassword,
                    onChanged: (_) {
                      if (_passwordServerError != null ||
                          _generalErrorBanner != null) {
                        setState(() {
                          _passwordServerError = null;
                          _generalErrorBanner = null;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ] else if (_emailCtrl.text.trim().isNotEmpty) ...[
                  TextFormField(
                    controller: _emailCtrl,
                    enabled: false,
                    decoration: _buildInputDecoration(
                      label: 'Email Terdaftar',
                      fillColor: _readOnlyBg,
                      prefixIcon: const Icon(
                        Icons.mail_outline_rounded,
                        size: 18,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // 5. KOLOM KHUSUS ROLE SISWA (Dropdown Real-Time dari koleksi `classes`)
                if (_selectedRole == 'siswa') ...[
                  if (studentClassOptions.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: Color(0xFFB45309),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Belum ada data kelas. Tambahkan terlebih dahulu di menu Kelola Kelas.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF78350F),
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    GroupedClassSelectorField(
                      classes: studentClassOptions,
                      selectedClass: (effectiveSelectedKelas != null &&
                              studentClassOptions
                                  .contains(effectiveSelectedKelas))
                          ? effectiveSelectedKelas
                          : null,
                      labelText: 'Kelas',
                      hintText: 'Pilih kelas siswa',
                      enabled: !_isLoading,
                      fillColor: _softBg,
                      borderRadius: 14,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Pilih kelas siswa terlebih dahulu';
                        }
                        return null;
                      },
                      onChanged: (value) {
                        setState(() {
                          _selectedKelas = value;
                          _generalErrorBanner = null;
                        });
                      },
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey<String>('siswa_tahun_dropdown'),
                    initialValue:
                        _availableAcademicYears.contains(_selectedTahunAjaran)
                            ? _selectedTahunAjaran
                            : _availableAcademicYears.first,
                    isExpanded: true,
                    decoration: _buildInputDecoration(
                      label: 'Tahun Ajaran',
                      prefixIcon: const Icon(
                        Icons.calendar_today_outlined,
                        size: 18,
                        color: _navyDark,
                      ),
                    ),
                    items: _availableAcademicYears
                        .map(
                          (tahun) => DropdownMenuItem<String>(
                            value: tahun,
                            child: Text(tahun),
                          ),
                        )
                        .toList(),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Pilih tahun ajaran terlebih dahulu';
                      }
                      return null;
                    },
                    onChanged: _isLoading
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() {
                              _selectedTahunAjaran = value;
                              _generalErrorBanner = null;
                            });
                          },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey<String>('siswa_semester_dropdown'),
                    initialValue: _selectedSemester,
                    isExpanded: true,
                    decoration: _buildInputDecoration(
                      label: 'Semester',
                      prefixIcon: const Icon(
                        Icons.date_range_outlined,
                        size: 18,
                        color: _navyDark,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Ganjil', child: Text('Ganjil')),
                      DropdownMenuItem(value: 'Genap', child: Text('Genap')),
                    ],
                    onChanged: _isLoading
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _selectedSemester = value);
                            }
                          },
                  ),
                  if (_isEdit) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: const ValueKey<String>('siswa_status_akun_dropdown'),
                      initialValue: _selectedAccountStatus,
                      isExpanded: true,
                      decoration: _buildInputDecoration(
                        label: 'Status Akun',
                        prefixIcon: const Icon(
                          Icons.verified_user_outlined,
                          size: 18,
                          color: _navyDark,
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Aktif', child: Text('Aktif')),
                        DropdownMenuItem(value: 'Lulus', child: Text('Lulus')),
                        DropdownMenuItem(
                          value: 'Nonaktif',
                          child: Text('Nonaktif'),
                        ),
                      ],
                      onChanged: _isLoading
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() {
                                  _selectedAccountStatus = value;
                                  _generalErrorBanner = null;
                                });
                              }
                            },
                    ),
                    if (_selectedAccountStatus != 'Aktif') ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: _selectedAccountStatus == 'Nonaktif'
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _selectedAccountStatus == 'Nonaktif'
                                ? const Color(0xFFFECACA)
                                : const Color(0xFFBFDBFE),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: _selectedAccountStatus == 'Nonaktif'
                                  ? _dangerRed
                                  : _brightBlue,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Menyimpan status $_selectedAccountStatus akan otomatis melepas semua perangkat tertaut dan memblokir akses masuk siswa. Riwayat presensi lama tetap tersimpan.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.35,
                                  color: _selectedAccountStatus == 'Nonaktif'
                                      ? const Color(0xFF991B1B)
                                      : const Color(0xFF1E3A8A),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (widget.docId != null) ...[
                      const SizedBox(height: 14),
                      AdminStudentAttendanceSummaryCard(
                        studentUid: widget.docId!,
                        studentNisn: _initialSavedId.isNotEmpty
                            ? _initialSavedId
                            : _idCtrl.text.trim(),
                      ),
                    ],
                  ],
                ]

                // 6. KOLOM KHUSUS ROLE GURU (Inisial Jadwal + Field Ringkas Mapel & Kelas)
                else if (_selectedRole == 'guru') ...[
                  _buildTeacherCodeField(),
                  const SizedBox(height: 12),
                  _buildCompactMultiSelectField(
                    label: 'Mata Pelajaran',
                    icon: Icons.menu_book_outlined,
                    placeholder: 'Pilih mata pelajaran',
                    selectedItems: _selectedMapel.toList()
                      ..sort(
                        (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
                      ),
                    emptyErrorMessage: 'Pilih minimal 1 mata pelajaran',
                    showEmptyError:
                        _hasAttemptedSubmit || _hasInteractedMapel,
                    onOpenPicker: _openMultiSubjectPicker,
                    onRemoveItem: (String item) {
                      setState(() {
                        _hasInteractedMapel = true;
                        _selectedMapel.remove(item);
                        _generalErrorBanner = null;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  if (teacherClassOptions.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: Color(0xFFB45309),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Belum ada data kelas. Tambahkan terlebih dahulu di menu Kelola Kelas.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF78350F),
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _buildCompactMultiSelectField(
                      label: 'Kelas Mengajar',
                      icon: Icons.class_outlined,
                      placeholder: 'Pilih kelas mengajar',
                      selectedItems: _selectedKelasAmpu.toList()
                        ..sort(ClassService.compareClassNames),
                      emptyErrorMessage: 'Pilih minimal 1 kelas mengajar',
                      showEmptyError:
                          _hasAttemptedSubmit || _hasInteractedKelasAmpu,
                      onOpenPicker: () =>
                          _openMultiClassPicker(teacherClassOptions),
                      onRemoveItem: (String item) {
                        setState(() {
                          _hasInteractedKelasAmpu = true;
                          _selectedKelasAmpu.remove(item);
                          _generalErrorBanner = null;
                        });
                      },
                    ),
                ],
                if (_isEdit &&
                    widget.docId != null &&
                    widget.docId != FirebaseAuth.instance.currentUser?.uid) ...[
                  const SizedBox(height: 18),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _dangerRed,
                        backgroundColor: const Color(0xFFFEF2F2),
                        side: const BorderSide(color: Color(0xFFFECACA)),
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isLoading
                          ? null
                          : () async {
                              final String targetName =
                                  _nameCtrl.text.trim().isNotEmpty
                                      ? _nameCtrl.text.trim()
                                      : (widget.initialData?['nama_lengkap'] ??
                                              'Pengguna')
                                          .toString();
                              setState(() => _isLoading = true);
                              final NavigatorState navigator =
                                  Navigator.of(context);
                              final bool deleted =
                                  await AdminUserFormSheet.confirmAndDeleteUser(
                                context,
                                docId: widget.docId!,
                                nama: targetName,
                              );
                              if (!mounted) return;
                              if (deleted) {
                                navigator.pop(true);
                              } else {
                                setState(() => _isLoading = false);
                              }
                            },
                      icon: const Icon(
                        Icons.delete_forever_rounded,
                        size: 19,
                      ),
                      label: const Text(
                        'Hapus Akun Permanen',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: ResponsiveContainer(
            maxWidth: 760,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _navyDark,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isLoading ? null : _handleSubmit,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save_outlined, size: 19),
                  label: Text(
                    _isEdit ? 'Simpan Perubahan' : 'Simpan Pengguna',
                    style: AppTypography.headingStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
