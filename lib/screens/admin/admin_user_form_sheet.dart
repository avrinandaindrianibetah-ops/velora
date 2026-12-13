import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/email_validation_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../data/repositories/class_service.dart';
import 'admin_bulk_import_screen.dart';
import '../../data/repositories/schedule_import_service.dart';
import '../../data/repositories/subject_service.dart';
import '../../services/device_binding_service.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import '../../widgets/pickers/grouped_class_picker.dart';
import '../../widgets/pickers/subject_picker_sheet.dart';

class AdminUserFormSheet {
  static Future<String> createAuthUserWithoutLogout(
    String email,
    String password,
  ) =>
      _createAuthUserWithoutLogout(email, password);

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

  static void showAddOptions(BuildContext context) {
    showVeloraAdaptiveModal<void>(
      context: context,
      maxWidth: 480,
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const VeloraModalDragHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Tambah Pengguna Baru',
                      style: AppTypography.sectionTitle(
                        fontSize: 16.5,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFF4F7FB),
                      foregroundColor: AppColors.primary,
                      minimumSize: const Size(36, 36),
                      padding: const EdgeInsets.all(6),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 0.8, color: Color(0xFFE8EEF5)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF4FB),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.person_add_alt_1_rounded,
                          color: AppColors.primary,
                          size: 21,
                        ),
                      ),
                      title: Text(
                        'Isi Manual (Satu per Satu)',
                        style: AppTypography.body(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                      subtitle: Text(
                        'Buat akun Admin, Guru, Siswa, Orang Tua, atau Pimpinan',
                        style: AppTypography.supporting(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppTypography.inkHint,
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
                  const Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: Color(0xFFF1F5F9),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.upload_file_rounded,
                          color: AppColors.accent,
                          size: 21,
                        ),
                      ),
                      title: Text(
                        'Impor Massal Siswa (Excel / CSV)',
                        style: AppTypography.body(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                      subtitle: Text(
                        'Unggah Excel/CSV dengan pratinjau validasi & pembuatan akun otomatis',
                        style: AppTypography.supporting(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppTypography.inkHint,
                      ),
                      onTap: () {
                        final NavigatorState rootNav = Navigator.of(
                          context,
                          rootNavigator: true,
                        );
                        Navigator.pop(ctx);
                        rootNav.push<bool>(
                          MaterialPageRoute<bool>(
                            builder: (_) => const AdminBulkImportScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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

    // Safe Unlink: lepaskan `guru_uid` & `guru_nama` tanpa menghapus jadwal
    try {
      await ScheduleImportService.unlinkTeacherFromSchedules(docId);
    } catch (_) {}

    // Lepaskan jabatan wali kelas pada dokumen `classes` terkait jika guru dihapus
    try {
      await ClassService.clearTeacherWaliKelas(
        docId,
        updateTargetUserDoc: false,
      );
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
  static const Color _softBg = Color(0xFFF8FAFC);
  static const Color _readOnlyBg = Color(0xFFEAF0F8);
  static const Color _fieldBorder = Color(0xFFDCE5F2);
  static const Color _dangerRed = Color(0xFFDC2626);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _idCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();

  late List<String> _availableAcademicYears;
  late List<SubjectItem> _availableSubjectItems;

  String _selectedRole = 'siswa';
  String _initialRole = 'siswa';
  String _initialSavedId = '';

  String? _selectedKelas;
  late String _selectedTahunAjaran;
  String _selectedSemester = 'Ganjil';
  String _initialAccountStatus = 'Aktif';
  String _selectedAccountStatus = 'Aktif';
  final Set<String> _selectedMapel = <String>{};
  String _selectedWaliKelas = '';
  Map<String, ({String uid, String name})> _otherWaliByNormClass =
      <String, ({String uid, String name})>{};

  String _nextAutoAdminId = 'ADMIN-SMAN2-01';
  bool _isLoadingAdminId = true;

  bool _isLoading = false;
  bool _obscurePassword = true;

  String? _emailServerError;
  String? _passwordServerError;
  String? _generalErrorBanner;

  bool get _isEdit => widget.docId != null;

  @override
  void initState() {
    super.initState();
    final Map<String, dynamic>? data = widget.initialData;
    final String existingYear =
        (data?['tahun_ajaran'] ?? '').toString().trim();
    _selectedTahunAjaran =
        AcademicYearHelper.normalizeAcademicYear(existingYear);
    _availableAcademicYears = AcademicYearHelper.getAcademicYearOptions(
      includeIfPresent: _isEdit ? existingYear : null,
    );
    _availableSubjectItems = List<SubjectItem>.from(
      SubjectService.defaultSubjects,
    );

    if (data != null) {
      _nameCtrl.text = UserFieldHelper.extractDisplayName(data, fallback: '');
      _initialSavedId =
          (data['nisn_anak'] ?? data['nisn_nip'] ?? data['nis_nip'] ?? '')
              .toString()
              .trim();
      _idCtrl.text = _initialSavedId;
      _emailCtrl.text = (data['email'] ?? '').toString().trim();

      final String rawRole =
          (data['role'] ?? 'siswa').toString().toLowerCase().trim();
      if (rawRole == 'guru' ||
          rawRole == 'admin' ||
          rawRole == 'operator' ||
          rawRole == 'kepsek' ||
          rawRole == 'wakasek' ||
          rawRole == 'ortu' ||
          rawRole == 'siswa') {
        _selectedRole = rawRole;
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

      _selectedWaliKelas = ClassService.normalizeWaliKelasValue(
        data['wali_kelas'] ?? data['waliKelas'],
      );
    }

    _loadFirestoreOptionsAndAdminId();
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
        FirebaseFirestore.instance
            .collection('classes')
            .get()
            .timeout(const Duration(seconds: 5))
            .then<QuerySnapshot<Map<String, dynamic>>?>((snap) => snap)
            .catchError((_) => null),
      ]);

      final QuerySnapshot<Map<String, dynamic>> snapshot =
          results[0] as QuerySnapshot<Map<String, dynamic>>;
      final List<SubjectItem> masterSubjects = results[1] as List<SubjectItem>;
      final QuerySnapshot<Map<String, dynamic>>? classesSnap =
          results[2] as QuerySnapshot<Map<String, dynamic>>?;

      final List<String> extraSubjects = <String>[];
      final Map<String, ({String uid, String name})> otherWaliMap =
          <String, ({String uid, String name})>{};
      String fallbackOwnWali = '';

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

        if (_isStaffAutoIdRole(role)) {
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
        } else if (role == 'guru' && doc.id != widget.docId) {
          final String wKelas = ClassService.normalizeWaliKelasValue(
            data['wali_kelas'] ?? data['waliKelas'],
          );
          if (wKelas.isNotEmpty) {
            final String normKey = ClassService.normalizeClassName(wKelas);
            final String teacherName =
                (data['nama_lengkap'] ?? data['nama'] ?? 'Guru')
                    .toString()
                    .trim();
            otherWaliMap[normKey] = (
              uid: doc.id,
              name: teacherName.isNotEmpty ? teacherName : 'Guru',
            );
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
      }

      // Lengkapi peta wali kelas dari koleksi `classes` (kompatibilitas data lama)
      if (classesSnap != null) {
        for (final QueryDocumentSnapshot<Map<String, dynamic>> cDoc
            in classesSnap.docs) {
          final Map<String, dynamic> cData = cDoc.data();
          final String className = ClassService.normalizeWaliKelasValue(
            cData['nama'],
          );
          final String wId = (cData['waliKelasId'] ?? '').toString().trim();
          final String wNama = (cData['waliKelasNama'] ?? '').toString().trim();
          if (className.isEmpty || wId.isEmpty) continue;

          if (widget.docId != null && wId == widget.docId) {
            if (_selectedWaliKelas.isEmpty && fallbackOwnWali.isEmpty) {
              fallbackOwnWali = className;
            }
          } else {
            final String normKey = ClassService.normalizeClassName(className);
            otherWaliMap.putIfAbsent(
              normKey,
              () => (uid: wId, name: wNama.isNotEmpty ? wNama : 'Guru'),
            );
          }
        }
      }

      final int nextSeq = math.max(adminCount, maxAdminSeq) + 1;
      final String generatedId =
          'ADMIN-SMAN2-${nextSeq.toString().padLeft(2, '0')}';

      if (!mounted) return;
      extraSubjects.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

      setState(() {
        _nextAutoAdminId = generatedId;
        _isLoadingAdminId = false;
        _otherWaliByNormClass = otherWaliMap;
        if (_selectedWaliKelas.isEmpty && fallbackOwnWali.isNotEmpty) {
          _selectedWaliKelas = fallbackOwnWali;
        }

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

        // Jika admin sudah memilih peran staf auto-ID saat query selesai, isi otomatis ID staf
        if (_isStaffAutoIdRole(_selectedRole) &&
            (!_isEdit ||
                !_isStaffAutoIdRole(_initialRole) ||
                _idCtrl.text.trim().isEmpty)) {
          _idCtrl.text = _nextAutoAdminId;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingAdminId = false;
        if (_isStaffAutoIdRole(_selectedRole) && _idCtrl.text.trim().isEmpty) {
          _idCtrl.text = _nextAutoAdminId;
        }
      });
    }
  }

  bool _isStaffAutoIdRole(String role) =>
      role == 'admin' ||
      role == 'operator' ||
      role == 'kepsek' ||
      role == 'wakasek';

  Future<String?> _resolveChildUidByNisn(String nisn) async {
    final String clean = nisn.trim();
    if (clean.isEmpty) return null;
    try {
      final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('users')
          .where('role', isEqualTo: 'siswa')
          .get();
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        final String docNisn = UserFieldHelper.extractIdentifier(
          doc.data(),
          fallback: '',
        );
        if (docNisn == clean) return doc.id;
      }
    } catch (_) {}
    return null;
  }

  void _onRoleChanged(String? nextRole) {
    if (nextRole == null || nextRole == _selectedRole) return;
    setState(() {
      _selectedRole = nextRole;
      // Bersihkan controller ID terlebih dahulu agar sisa teks peran sebelumnya tidak tertinggal
      _idCtrl.clear();

      if (_isStaffAutoIdRole(_selectedRole)) {
        if (_isEdit &&
            _isStaffAutoIdRole(_initialRole) &&
            _initialSavedId.isNotEmpty) {
          _idCtrl.text = _initialSavedId;
        } else if (!_isLoadingAdminId) {
          _idCtrl.text = _nextAutoAdminId;
        }
      }

      _emailServerError = null;
      _passwordServerError = null;
      _generalErrorBanner = null;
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
    if (_selectedRole == 'siswa' || _selectedRole == 'ortu') {
      final String labelName = _selectedRole == 'ortu' ? 'NISN Anak' : 'NISN';
      if (trimmed.isEmpty) {
        return '$labelName wajib diisi';
      }
      if (!RegExp(r'^\d+$').hasMatch(trimmed)) {
        return '$labelName hanya boleh berisi angka';
      }
      if (trimmed.length != 10) {
        return '$labelName harus terdiri dari 10 digit angka';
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
    return EmailValidationHelper.validateFormat(
      value ?? '',
      minLocalLength: 5,
      rejectDomainTypo: true,
    );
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

  Widget _buildLabeledField({
    required String label,
    required Widget child,
    String? badge,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.subtitle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF334155),
                ),
              ),
            ),
            if (badge != null && badge.trim().isNotEmpty) ...<Widget>[
              const SizedBox(width: 6),
              Text(
                badge,
                style: AppTypography.supporting(
                  fontSize: 11.5,
                  color: AppTypography.inkMuted,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }

  InputDecoration _buildInputDecoration({
    String? label,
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
      helperStyle: AppTypography.supporting(
        fontSize: 11.5,
        color: AppTypography.inkMuted,
      ),
      hintStyle: AppTypography.supporting(
        fontSize: 13.5,
        color: AppTypography.inkHint,
      ),
      labelStyle: AppTypography.subtitle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF475569),
      ),
      floatingLabelStyle: AppTypography.subtitle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: _navyDark,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: fillColor ?? const Color(0xFFF8FAFC),
      isDense: true,
      errorMaxLines: 2,
      errorStyle: AppTypography.subtitle(
        color: _dangerRed,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF1D4ED8), width: 1.5),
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
      _selectedMapel
        ..clear()
        ..addAll(picked.map((m) => _upsertSubjectItem(m)));
      _generalErrorBanner = null;
    });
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

    // Pastikan ID staf sudah terisi otomatis jika peran Admin/Operator/Kepsek/Wakasek dipilih
    if (_isStaffAutoIdRole(_selectedRole) && _idCtrl.text.trim().isEmpty) {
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
      _generalErrorBanner = null;
    });

    final bool isFormValid = _formKey.currentState?.validate() ?? false;

    if (!isFormValid) {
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
      final String idValue =
          _isStaffAutoIdRole(_selectedRole) && _idCtrl.text.trim().isEmpty
              ? _nextAutoAdminId
              : _idCtrl.text.trim();
      final String actorName = await UserFieldHelper.fetchCurrentActorName();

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
          'status_akun': 'Aktif',
          'status': 'Aktif',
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
        } else if (_selectedRole == 'ortu') {
          payload['nisn_anak'] = idValue;
          payload['status_akun'] = 'Aktif';
          payload['status'] = 'Aktif';
          final String? linkedChildUid = await _resolveChildUidByNisn(idValue);
          if (linkedChildUid != null && linkedChildUid.isNotEmpty) {
            payload['child_uid'] = linkedChildUid;
            payload['siswa_id'] = linkedChildUid;
          }
        } else if (_selectedRole == 'guru') {
          final List<String> mapelList = _selectedMapel.toList()
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
          final String primaryMapel =
              mapelList.isNotEmpty ? mapelList.first : '';
          payload['mapel'] = primaryMapel;
          payload['mata_pelajaran'] = primaryMapel;
          payload['mapel_ampu'] = mapelList;
          payload['wali_kelas'] = _selectedWaliKelas;
        }

        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set(payload);

        if (_selectedRole == 'guru') {
          await ClassService.assignTeacherWaliKelas(
            targetUid: uid,
            targetTeacherName: nama,
            rawWaliKelas: _selectedWaliKelas,
          );
        }

        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action': 'Menambahkan pengguna baru ($nama)',
          'actor_name': actorName,
          'category': 'Kelola Data',
          'badge': 'Pengguna',
          'timestamp': FieldValue.serverTimestamp(),
        });

        if (!mounted) return;
        final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop(true);
        messenger.showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Akun berhasil dibuat'),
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

        if (_selectedRole == 'siswa') {
          updatePayload['kelas'] =
              _selectedKelas ?? ClassService.standardClassNames.first;
          updatePayload['tahun_ajaran'] = _selectedTahunAjaran;
          updatePayload['semester'] = _selectedSemester;
          updatePayload['status_akun'] = _selectedAccountStatus;
          updatePayload['status'] = _selectedAccountStatus;
          updatePayload['status_akademik'] =
              _selectedAccountStatus == 'Lulus' ? 'Lulus' : 'Aktif';

          if (_selectedAccountStatus != _initialAccountStatus) {
            updatePayload['status_updated_at'] = FieldValue.serverTimestamp();
          }

          if (_selectedAccountStatus != 'Aktif') {
            updatePayload.addAll(
              DeviceBindingService.buildFirestorePayload(const []),
            );
          }
        } else if (_selectedRole == 'ortu') {
          updatePayload['nisn_anak'] = idValue;
          updatePayload['status_akun'] = _selectedAccountStatus;
          updatePayload['status'] = _selectedAccountStatus;
          final String? linkedChildUid = await _resolveChildUidByNisn(idValue);
          if (linkedChildUid != null && linkedChildUid.isNotEmpty) {
            updatePayload['child_uid'] = linkedChildUid;
            updatePayload['siswa_id'] = linkedChildUid;
          } else {
            // Hapus tautan anak lama bila NISN anak diganti ke NISN yang belum terdaftar
            updatePayload['child_uid'] = FieldValue.delete();
            updatePayload['siswa_id'] = FieldValue.delete();
          }
        } else if (_selectedRole == 'guru') {
          final List<String> mapelList = _selectedMapel.toList()
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
          final String primaryMapel =
              mapelList.isNotEmpty ? mapelList.first : '';
          updatePayload['mapel'] = primaryMapel;
          updatePayload['mata_pelajaran'] = primaryMapel;
          updatePayload['mapel_ampu'] = mapelList;
          updatePayload['wali_kelas'] = _selectedWaliKelas;
          updatePayload['status_akun'] = _selectedAccountStatus;
          updatePayload['status'] = _selectedAccountStatus;
        } else {
          updatePayload['status_akun'] = _selectedAccountStatus;
          updatePayload['status'] = _selectedAccountStatus;
        }

        await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.docId!)
            .set(updatePayload, SetOptions(merge: true));

        int unlinkedScheduleCount = 0;
        if (changedFromGuruToOther) {
          // Safe Unlink wajib saat peran diubah dari guru ke siswa/admin
          unlinkedScheduleCount =
              await ScheduleImportService.unlinkTeacherFromSchedules(
            widget.docId!,
          );
          await ClassService.clearTeacherWaliKelas(widget.docId!);
        } else if (_selectedRole == 'guru') {
          await ClassService.assignTeacherWaliKelas(
            targetUid: widget.docId!,
            targetTeacherName: nama,
            rawWaliKelas: _selectedWaliKelas,
          );
          // Perbarui `guru_nama` hanya pada jadwal yang sudah tertaut via `guru_uid`
          await ScheduleImportService.syncLinkedTeacherNameInSchedules(
            guruUid: widget.docId!,
            guruNama: nama,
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
              'action': 'Memperbarui data $_selectedRole ($nama)',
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

  Widget _buildPrimarySaveButton({bool compact = false}) {
    return SizedBox(
      height: compact ? 40 : 48,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: _navyDark,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 10 : 12),
          ),
        ),
        onPressed: _isLoading ? null : _handleSubmit,
        icon: _isLoading
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.save_outlined, size: 18),
        label: Text(
          _isEdit ? 'Simpan Perubahan' : 'Simpan Pengguna',
          style: AppTypography.button(
            fontSize: compact ? 13.5 : 14.5,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopAccountPreviewPanel({
    required String idLabel,
    required String? effectiveSelectedKelas,
    required String effectiveSelectedWali,
    required bool canDeleteAccount,
  }) {
    final String displayName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : (_isEdit ? 'Pengguna VELORA' : 'Pengguna Baru');
    final String initials = ProfileSharedWidgets.extractInitials(displayName);
    final String roleLabel = switch (_selectedRole) {
      'admin' => 'Administrator',
      'operator' => 'Operator Sekolah',
      'kepsek' => 'Kepala Sekolah',
      'wakasek' => 'Wakil Kepala Sekolah',
      'guru' => 'Guru',
      'ortu' => 'Orang Tua / Wali',
      _ => 'Siswa',
    };
    final Velora3DIconTone roleTone = switch (_selectedRole) {
      'admin' || 'operator' || 'kepsek' || 'wakasek' => Velora3DIconTone.primary,
      'guru' => Velora3DIconTone.info,
      'ortu' => Velora3DIconTone.warning,
      _ => Velora3DIconTone.success,
    };
    final String policyNote = switch (_selectedRole) {
      'admin' || 'operator' =>
        'Memiliki akses penuh multiperangkat untuk mengelola pengguna, kelas, jadwal, perangkat, dan kebijakan sistem sekolah.',
      'kepsek' || 'wakasek' =>
        'Memiliki akses Ringkasan Pimpinan untuk memantau kehadiran harian, analitik tren, EWS, dan laporan bulanan resmi.',
      'guru' =>
        'Mendukung akses multiperangkat, kontrol buka/tutup sesi presensi, rekap kehadiran, dan pemantauan kelas perwalian.',
      'ortu' =>
        'Memantau kehadiran anak secara real-time berdasarkan nomor NISN anak yang tertaut.',
      _ =>
        'Dapat masuk melalui Android APK maupun Chrome Web dengan pembatasan perangkat sesuai pengaturan keamanan sekolah.',
    };
    final String previewId = _idCtrl.text.trim().isNotEmpty
        ? _idCtrl.text.trim()
        : (_isStaffAutoIdRole(_selectedRole) ? _nextAutoAdminId : 'Belum diisi');
    final String previewEmail = _emailCtrl.text.trim().isNotEmpty
        ? _emailCtrl.text.trim()
        : 'Belum diisi';

    Widget metaRow(String k, String v) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 112,
              child: Text(
                k,
                style: AppTypography.supporting(
                  fontSize: 12.5,
                  color: AppTypography.inkMuted,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                v,
                textAlign: TextAlign.right,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.dataValue(
                  fontSize: 13,
                  color: AppTypography.inkHeading,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Kartu 1: Pratinjau Profil Real-Time
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'PRATINJAU AKUN',
                style: AppTypography.groupLabel(),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[Color(0xFF1F4287), Color(0xFF0B1F4B)],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initials.isNotEmpty ? initials : 'V',
                      style: AppTypography.pageTitle(
                        fontSize: 18,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.cardTitle(
                            fontSize: 15.5,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: <Widget>[
                            DesktopStatusDot(
                              label: _isEdit ? _selectedAccountStatus : 'Baru',
                              color: _selectedAccountStatus == 'Aktif'
                                  ? const Color(0xFF10B981)
                                  : (_selectedAccountStatus == 'Lulus'
                                      ? const Color(0xFF2563EB)
                                      : const Color(0xFFEF4444)),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '• $roleLabel',
                              style: AppTypography.supporting(
                                fontSize: 12.5,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 8),
              metaRow(idLabel, previewId),
              metaRow('Email', previewEmail),
              if (_selectedRole == 'siswa') ...<Widget>[
                metaRow('Kelas', effectiveSelectedKelas ?? 'Belum dipilih'),
                metaRow('Tahun Ajaran', '$_selectedTahunAjaran • $_selectedSemester'),
              ],
              if (_selectedRole == 'guru') ...<Widget>[
                metaRow(
                  'Wali Kelas',
                  effectiveSelectedWali.isNotEmpty
                      ? effectiveSelectedWali
                      : 'Bukan Wali Kelas',
                ),
              ],
              metaRow('Institusi', 'SMA Negeri 2 Tondano'),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Kartu 2: Ringkasan Hak Akses Peran
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Velora3DIconBadge(
                icon: _selectedRole == 'admin'
                    ? Icons.admin_panel_settings_outlined
                    : (_selectedRole == 'guru'
                        ? Icons.school_outlined
                        : Icons.person_outline_rounded),
                tone: roleTone,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Kebijakan Peran $roleLabel',
                      style: AppTypography.cardTitle(
                        fontSize: 14,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      policyNote,
                      style: AppTypography.supporting(
                        fontSize: 12.5,
                        color: AppTypography.inkMuted,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Kartu 3: Zona Berbahaya (khusus Edit pengguna lain)
        if (canDeleteAccount) ...<Widget>[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'ZONA BERBAHAYA',
                  style: AppTypography.groupLabel(color: _dangerRed),
                ),
                const SizedBox(height: 6),
                Text(
                  'Menghapus akun akan mencabut akses masuk secara permanen dan melepas perangkat tertaut.',
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkMuted,
                    height: 1.4,
                  ),
                ),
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
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _isLoading ? null : _handlePermanentDeleteUser,
                    icon: const Icon(Icons.delete_forever_rounded, size: 19),
                    label: Text(
                      'Hapus Akun Permanen',
                      style: AppTypography.button(
                        fontSize: 13.5,
                        color: _dangerRed,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _handlePermanentDeleteUser() async {
    if (widget.docId == null) return;
    final String targetName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : UserFieldHelper.extractDisplayName(
            widget.initialData ?? const <String, dynamic>{},
            fallback: 'Pengguna',
          );
    setState(() => _isLoading = true);
    final NavigatorState navigator = Navigator.of(context);
    final bool deleted = await AdminUserFormSheet.confirmAndDeleteUser(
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
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final bool isAdminRole = _isStaffAutoIdRole(_selectedRole);
    final bool canDeleteAccount = _isEdit &&
        widget.docId != null &&
        widget.docId != FirebaseAuth.instance.currentUser?.uid;
    final String idLabel = _selectedRole == 'guru'
        ? 'NIP'
        : isAdminRole
            ? (_selectedRole == 'operator'
                ? 'ID Operator'
                : _selectedRole == 'kepsek' || _selectedRole == 'wakasek'
                    ? 'ID Pimpinan'
                    : 'ID Admin')
            : _selectedRole == 'ortu'
                ? 'NISN Anak'
                : 'NISN';
    final String idHint = _selectedRole == 'guru'
        ? 'Masukkan NIP (8–18 digit)'
        : isAdminRole
            ? (_isLoadingAdminId
                ? 'Menyiapkan ID otomatis...'
                : _nextAutoAdminId)
            : _selectedRole == 'ortu'
                ? 'Masukkan 10 digit NISN Anak'
                : 'Masukkan 10 digit NISN';
    final List<TextInputFormatter> idFormatters = (_selectedRole == 'siswa' || _selectedRole == 'ortu')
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

    return PopScope(
      canPop: !_isLoading,
      child: Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _softBg,
      appBar: VeloraAdaptivePageHeader(
        title: _isEdit ? 'Edit Pengguna' : 'Tambah Pengguna',
        subtitle: 'SMA Negeri 2 Tondano',
        backEnabled: !_isLoading,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: StreamBuilder<List<SchoolClass>>(
        stream: ClassService.streamClasses(),
        builder: (context, classesSnapshot) {
            final List<String> liveClasses = (classesSnapshot.data ?? const [])
                .map((c) => c.nama)
                .toList();
            final List<String> studentClassOptions = liveClasses.isNotEmpty
                ? List<String>.from(liveClasses)
                : List<String>.from(ClassService.standardClassNames);

            // Pengaman fallback otomatis ke rombel valid pertama (`Kelas X`) bila state lama tidak ada di Firestore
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

            final List<String> waliClassOptions = liveClasses.isNotEmpty
                ? List<String>.from(liveClasses)
                : List<String>.from(ClassService.standardClassNames);
            if (_selectedWaliKelas.isNotEmpty) {
              final String resolvedWali =
                  ClassService.normalizeToStandardClassName(_selectedWaliKelas) ??
                      _selectedWaliKelas;
              if (!waliClassOptions.contains(resolvedWali)) {
                waliClassOptions.add(resolvedWali);
              }
            }
            waliClassOptions.sort(ClassService.compareClassNames);
            final String effectiveSelectedWali = _selectedWaliKelas.isEmpty
                ? ''
                : (ClassService.normalizeToStandardClassName(
                          _selectedWaliKelas,
                        ) ??
                        _selectedWaliKelas);
            final ({String uid, String name})? conflictingWali =
                effectiveSelectedWali.isNotEmpty
                    ? _otherWaliByNormClass[
                        ClassService.normalizeClassName(effectiveSelectedWali)]
                    : null;

            final Widget roleField = _buildLabeledField(
              label: 'Peran Pengguna',
              child: DropdownButtonFormField<String>(
                initialValue: _selectedRole,
                isExpanded: true,
                decoration: _buildInputDecoration(
                  prefixIcon: const Icon(
                    Icons.badge_outlined,
                    size: 18,
                    color: _navyDark,
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'siswa', child: Text('Siswa')),
                  DropdownMenuItem(value: 'ortu', child: Text('Orang Tua / Wali')),
                  DropdownMenuItem(value: 'guru', child: Text('Guru')),
                  DropdownMenuItem(value: 'operator', child: Text('Operator Sekolah')),
                  DropdownMenuItem(value: 'admin', child: Text('Administrator')),
                  DropdownMenuItem(value: 'kepsek', child: Text('Kepala Sekolah')),
                  DropdownMenuItem(value: 'wakasek', child: Text('Wakil Kepala Sekolah')),
                ],
                onChanged: _isLoading ? null : _onRoleChanged,
              ),
            );

            final Widget nameField = _buildLabeledField(
              label: 'Nama Lengkap',
              child: TextFormField(
                controller: _nameCtrl,
                enabled: !_isLoading,
                textCapitalization: TextCapitalization.words,
                decoration: _buildInputDecoration(
                  hint: 'Masukkan nama lengkap',
                  prefixIcon: const Icon(
                    Icons.person_outline_rounded,
                    size: 18,
                    color: _navyDark,
                  ),
                ),
                validator: _validateNama,
                onChanged: (_) {
                  setState(() {
                    if (_generalErrorBanner != null) {
                      _generalErrorBanner = null;
                    }
                  });
                },
              ),
            );

            final Widget idField = _buildLabeledField(
              label: idLabel,
              badge: isAdminRole ? '(Otomatis)' : null,
              child: TextFormField(
                key: ValueKey<String>('id_input_$_selectedRole'),
                controller: _idCtrl,
                enabled: !_isLoading,
                readOnly: isAdminRole,
                keyboardType: idKeyboardType,
                inputFormatters: idFormatters,
                style: AppTypography.dataValue(
                  fontSize: 14,
                  fontWeight: isAdminRole ? FontWeight.w600 : FontWeight.w500,
                  color: isAdminRole ? _navyDark : AppTypography.inkHeading,
                ),
                decoration: _buildInputDecoration(
                  hint: idHint,
                  helperText: isAdminRole
                      ? 'ID Admin dibuat otomatis oleh sistem'
                      : null,
                  fillColor: isAdminRole ? _readOnlyBg : const Color(0xFFF8FAFC),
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
                  setState(() {
                    if (_generalErrorBanner != null) {
                      _generalErrorBanner = null;
                    }
                  });
                },
              ),
            );

            final EmailTypoSuggestion? emailTypo =
                EmailValidationHelper.detectDomainTypo(_emailCtrl.text);

            final Widget? emailField = !_isEdit
                ? _buildLabeledField(
                    label: 'Email',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextFormField(
                          controller: _emailCtrl,
                          enabled: !_isLoading,
                          keyboardType: TextInputType.emailAddress,
                          decoration: _buildInputDecoration(
                            hint: 'Masukkan alamat email',
                            prefixIcon: const Icon(
                              Icons.mail_outline_rounded,
                              size: 18,
                              color: _navyDark,
                            ),
                          ),
                          validator: _validateEmail,
                          onChanged: (_) {
                            setState(() {
                              _emailServerError = null;
                              _generalErrorBanner = null;
                            });
                          },
                        ),
                        if (emailTypo != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFFCD34D),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Padding(
                                  padding: EdgeInsets.only(top: 1),
                                  child: Icon(
                                    Icons.spellcheck_rounded,
                                    size: 18,
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        emailTypo.message,
                                        style: AppTypography.supporting(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF92400E),
                                          height: 1.35,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFFFEF3C7),
                                          foregroundColor:
                                              const Color(0xFF92400E),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(7),
                                          ),
                                        ),
                                        onPressed: _isLoading
                                            ? null
                                            : () {
                                                setState(() {
                                                  _emailCtrl.text =
                                                      emailTypo.suggestedEmail;
                                                  _emailCtrl.selection =
                                                      TextSelection.collapsed(
                                                    offset:
                                                        _emailCtrl.text.length,
                                                  );
                                                  _emailServerError = null;
                                                });
                                              },
                                        icon: const Icon(
                                          Icons.auto_fix_high_rounded,
                                          size: 14,
                                        ),
                                        label: Text(
                                          'Perbaiki ke ${emailTypo.suggestedEmail}',
                                          style: AppTypography.subtitle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF92400E),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                : (_emailCtrl.text.trim().isNotEmpty
                    ? _buildLabeledField(
                        label: 'Email Terdaftar',
                        badge: '(Terkunci)',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            TextFormField(
                              controller: _emailCtrl,
                              enabled: false,
                              decoration: _buildInputDecoration(
                                fillColor: _readOnlyBg,
                                prefixIcon: const Icon(
                                  Icons.mail_outline_rounded,
                                  size: 18,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ),
                            if (emailTypo != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFFFCD34D),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const Padding(
                                      padding: EdgeInsets.only(top: 1),
                                      child: Icon(
                                        Icons.warning_amber_rounded,
                                        size: 18,
                                        color: Color(0xFFB45309),
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        'Terdeteksi kemungkinan salah ketik domain "@${emailTypo.typoDomain}" (seharusnya "@${emailTypo.suggestedDomain}"). '
                                        'Karena email login terkunci di Firebase Auth, hapus akun ini lalu daftarkan ulang dengan "${emailTypo.suggestedEmail}" agar pengguna dapat masuk tanpa kendala.',
                                        style: AppTypography.supporting(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF92400E),
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      )
                    : null);

            final Widget mainFormCard = Container(
              width: double.infinity,
              padding: EdgeInsets.all(isDesktop ? 28 : 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (isDesktop) ...<Widget>[
                    Text(
                      'Informasi Dasar & Kredensial',
                      style: AppTypography.sectionTitle(
                        fontSize: 16,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _isEdit
                          ? 'Perbarui peran, nama lengkap, dan atribut akademik akun terdaftar.'
                          : 'Lengkapi identitas akun baru untuk mendaftarkan pengguna ke sistem VELORA.',
                      style: AppTypography.supporting(
                        fontSize: 13,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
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
                    const SizedBox(height: 16),
                  ],

                  // BARIS 1: Peran Pengguna | Nama Lengkap
                  VeloraFormFieldRow(
                    left: roleField,
                    right: nameField,
                  ),
                  const SizedBox(height: 16),

                  // BARIS 2: ID / NISN / NIP | Email
                  VeloraFormFieldRow(
                    left: idField,
                    right: emailField,
                  ),

                  // BARIS 2B: Kata Sandi Awal (khusus Tambah Pengguna)
                  if (!_isEdit) ...<Widget>[
                    const SizedBox(height: 16),
                    _buildLabeledField(
                      label: 'Kata Sandi Awal',
                      child: TextFormField(
                        controller: _passCtrl,
                        enabled: !_isLoading,
                        obscureText: _obscurePassword,
                        decoration: _buildInputDecoration(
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
                    ),
                  ],

                  // 5. KOLOM KHUSUS ROLE SISWA
                  if (_selectedRole == 'siswa') ...[
                    if (isDesktop) ...<Widget>[
                      const SizedBox(height: 22),
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      const SizedBox(height: 18),
                      Text(
                        'Informasi Akademik Siswa',
                        style: AppTypography.sectionTitle(
                          fontSize: 15.5,
                          color: AppTypography.inkHeading,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ] else
                      const SizedBox(height: 16),
                    VeloraFormFieldRow(
                      left: _buildLabeledField(
                        label: 'Kelas',
                        child: studentClassOptions.isEmpty
                            ? Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFFCD34D),
                                  ),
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
                            : GroupedClassSelectorField(
                                classes: studentClassOptions,
                                selectedClass: (effectiveSelectedKelas != null &&
                                        studentClassOptions
                                            .contains(effectiveSelectedKelas))
                                    ? effectiveSelectedKelas
                                    : null,
                                labelText: '',
                                hintText: 'Pilih kelas siswa',
                                enabled: !_isLoading,
                                fillColor: const Color(0xFFF8FAFC),
                                borderRadius: 12,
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
                      ),
                      right: _buildLabeledField(
                        label: 'Tahun Ajaran',
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey<String>('siswa_tahun_dropdown'),
                          initialValue:
                              _availableAcademicYears
                                      .contains(_selectedTahunAjaran)
                                  ? _selectedTahunAjaran
                                  : _availableAcademicYears.first,
                          isExpanded: true,
                          style: AppTypography.dataValue(
                            fontSize: 13.5,
                            color: _navyDark,
                          ),
                          decoration: _buildInputDecoration(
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
                                  child: Text(
                                    tahun,
                                    style: AppTypography.dataValue(
                                      fontSize: 13.5,
                                      color: _navyDark,
                                    ),
                                  ),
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
                      ),
                    ),
                    const SizedBox(height: 16),
                    VeloraFormFieldRow(
                      left: _buildLabeledField(
                        label: 'Semester',
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey<String>(
                            'siswa_semester_dropdown',
                          ),
                          initialValue: _selectedSemester,
                          isExpanded: true,
                          decoration: _buildInputDecoration(
                            prefixIcon: const Icon(
                              Icons.date_range_outlined,
                              size: 18,
                              color: _navyDark,
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'Ganjil',
                              child: Text('Ganjil'),
                            ),
                            DropdownMenuItem(
                              value: 'Genap',
                              child: Text('Genap'),
                            ),
                          ],
                          onChanged: _isLoading
                              ? null
                              : (value) {
                                  if (value != null) {
                                    setState(() => _selectedSemester = value);
                                  }
                                },
                        ),
                      ),
                      right: _isEdit
                          ? _buildLabeledField(
                              label: 'Status Akun',
                              child: DropdownButtonFormField<String>(
                                key: const ValueKey<String>(
                                  'siswa_status_akun_dropdown',
                                ),
                                initialValue: _selectedAccountStatus,
                                isExpanded: true,
                                decoration: _buildInputDecoration(
                                  prefixIcon: const Icon(
                                    Icons.verified_user_outlined,
                                    size: 18,
                                    color: _navyDark,
                                  ),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'Aktif',
                                    child: Text('Aktif'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Lulus',
                                    child: Text('Lulus'),
                                  ),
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
                            )
                          : null,
                    ),
                    if (_isEdit && _selectedAccountStatus != 'Aktif') ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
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
                                  fontSize: 12,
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
                  ]

                  // 6. KOLOM KHUSUS ROLE GURU
                  else if (_selectedRole == 'guru') ...[
                    if (isDesktop) ...<Widget>[
                      const SizedBox(height: 22),
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      const SizedBox(height: 18),
                      Text(
                        'Informasi Mengajar & Perwalian',
                        style: AppTypography.sectionTitle(
                          fontSize: 15.5,
                          color: AppTypography.inkHeading,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ] else
                      const SizedBox(height: 16),
                    VeloraFormFieldRow(
                      left: _buildCompactMultiSelectField(
                        label: 'Bidang / Mapel Utama (Opsional)',
                        icon: Icons.menu_book_outlined,
                        placeholder: 'Pilih bidang / mapel utama (opsional)',
                        selectedItems: _selectedMapel.toList()
                          ..sort(
                            (a, b) =>
                                a.toLowerCase().compareTo(b.toLowerCase()),
                          ),
                        emptyErrorMessage: '',
                        showEmptyError: false,
                        onOpenPicker: _openMultiSubjectPicker,
                        onRemoveItem: (String item) {
                          setState(() {
                            _selectedMapel.remove(item);
                            _generalErrorBanner = null;
                          });
                        },
                      ),
                      right: _buildLabeledField(
                        label: 'Wali Kelas',
                        child: DropdownButtonFormField<String>(
                          key: ValueKey<String>(
                            'guru_wali_kelas_${effectiveSelectedWali}_${_otherWaliByNormClass.length}',
                          ),
                          initialValue: effectiveSelectedWali.isEmpty ||
                                  waliClassOptions
                                      .contains(effectiveSelectedWali)
                              ? effectiveSelectedWali
                              : '',
                          isExpanded: true,
                          decoration: _buildInputDecoration(
                            prefixIcon: const Icon(
                              Icons.school_outlined,
                              size: 18,
                              color: _navyDark,
                            ),
                          ),
                          items: <DropdownMenuItem<String>>[
                            DropdownMenuItem<String>(
                              value: '',
                              child: Text(
                                'Bukan Wali Kelas',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppTypography.inkSecondary,
                                ),
                              ),
                            ),
                            ...waliClassOptions.map((String kelas) {
                              final ({String uid, String name})? holder =
                                  _otherWaliByNormClass[
                                      ClassService.normalizeClassName(kelas)];
                              return DropdownMenuItem<String>(
                                value: kelas,
                                child: Text.rich(
                                  TextSpan(
                                    children: <InlineSpan>[
                                      TextSpan(
                                        text: kelas,
                                        style: AppTypography.body(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: _navyDark,
                                        ),
                                      ),
                                      if (holder != null)
                                        TextSpan(
                                          text: ' • Wali: ${holder.name}',
                                          style: AppTypography.supporting(
                                            fontSize: 12,
                                            color: AppTypography.inkMuted,
                                          ),
                                        ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }),
                          ],
                          selectedItemBuilder: (BuildContext context) =>
                              <Widget>[
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Bukan Wali Kelas',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppTypography.inkSecondary,
                                ),
                              ),
                            ),
                            ...waliClassOptions.map(
                              (String kelas) => Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  kelas,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.body(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _navyDark,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          onChanged: _isLoading
                              ? null
                              : (String? value) {
                                  setState(() {
                                    _selectedWaliKelas = (value ?? '').trim();
                                    _generalErrorBanner = null;
                                  });
                                },
                        ),
                      ),
                    ),
                    if (conflictingWali != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.swap_horiz_rounded,
                              size: 16,
                              color: Color(0xFFB45309),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Menyimpan akan memindahkan jabatan Wali Kelas $effectiveSelectedWali dari ${conflictingWali.name}.',
                                style: AppTypography.supporting(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF92400E),
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_isEdit && widget.docId != null) ...[
                      const SizedBox(height: 14),
                      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: FirebaseFirestore.instance
                            .collection('schedules')
                            .snapshots(),
                        builder: (context, schedSnap) {
                          final ({
                            int sessionCount,
                            List<String> classes,
                            List<String> subjects,
                          }) summary =
                              ClassService.extractTeacherTeachingSummaryFromDocs(
                            scheduleDocs: schedSnap.data?.docs ?? const [],
                            teacherUid: widget.docId!,
                            teacherName: _nameCtrl.text.trim(),
                          );

                          final String loadHeadline = summary.sessionCount > 0
                              ? 'Mengampu ${summary.sessionCount} sesi di ${summary.classes.length} kelas'
                              : 'Belum mengampu sesi jadwal';

                          return Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Velora3DIconBadge(
                                  icon: Icons.calendar_month_outlined,
                                  tone: Velora3DIconTone.info,
                                  size: Velora3DIconSize.medium,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        loadHeadline,
                                        style: AppTypography.dataValue(
                                          fontSize: 13.5,
                                          color: summary.sessionCount > 0
                                              ? _navyDark
                                              : AppTypography.inkSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Diatur melalui menu Kelola Jadwal Pelajaran',
                                        style: AppTypography.supporting(
                                          fontSize: 12,
                                          color: AppTypography.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],

                  // Footer aksi langsung di dalam kartu (Desktop)
                  if (isDesktop)
                    VeloraFormActionFooter(
                      helperNote: _isEdit
                          ? 'Perubahan data akun akan langsung diterapkan pada sesi pengguna.'
                          : 'Akun baru akan langsung aktif dan dapat digunakan masuk.',
                      onCancel:
                          _isLoading ? null : () => Navigator.of(context).pop(),
                      primaryAction: _buildPrimarySaveButton(),
                    ),

                  // Tombol hapus permanen di dalam kartu untuk Mobile/Tablet
                  if (!isDesktop && canDeleteAccount) ...[
                    const SizedBox(height: 20),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFE2E8F0),
                    ),
                    const SizedBox(height: 16),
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
                        onPressed:
                            _isLoading ? null : _handlePermanentDeleteUser,
                        icon: const Icon(
                          Icons.delete_forever_rounded,
                          size: 19,
                        ),
                        label: Text(
                          'Hapus Akun Permanen',
                          style: AppTypography.button(
                            fontSize: 13.5,
                            color: _dangerRed,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: ResponsiveLayout.horizontalPadding(context),
                vertical: isDesktop ? 24 : 16,
              ),
              child: ResponsivePageContainer(
                type: ResponsivePageWidth.form,
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: isDesktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(flex: 8, child: mainFormCard),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 4,
                              child: _buildDesktopAccountPreviewPanel(
                                idLabel: idLabel,
                                effectiveSelectedKelas: effectiveSelectedKelas,
                                effectiveSelectedWali: effectiveSelectedWali,
                                canDeleteAccount: canDeleteAccount,
                              ),
                            ),
                          ],
                        )
                      : mainFormCard,
                ),
              ),
            );
          },
      ),
      bottomNavigationBar: isDesktop
          ? null
          : VeloraFormBottomBar(
              child: SizedBox(
                width: double.infinity,
                child: _buildPrimarySaveButton(),
              ),
            ),
      ),
    );
  }
}
