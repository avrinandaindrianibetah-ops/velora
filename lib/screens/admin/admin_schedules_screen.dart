import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/schedule_import_service.dart';
import '../../data/repositories/subject_service.dart';
import '../../services/teacher_schedule_sync_service.dart';
import '../../widgets/pickers/grouped_class_picker.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import 'admin_classes_screen.dart';
import 'widgets/auto_link_preview_sheet.dart';
import 'widgets/teacher_sync_preview_sheet.dart';

class _TeacherOption {
  final String uid;
  final String name;
  final String mapelInfo;
  final List<String> subjects;

  const _TeacherOption({
    required this.uid,
    required this.name,
    required this.mapelInfo,
    this.subjects = const <String>[],
  });
}

class AdminSchedulesScreen extends StatefulWidget {
  const AdminSchedulesScreen({super.key});

  @override
  State<AdminSchedulesScreen> createState() => _AdminSchedulesScreenState();
}

class _AdminSchedulesScreenState extends State<AdminSchedulesScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  static const List<String> _daftarHari = <String>[
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
  ];

  late final Stream<List<SchoolClass>> _classesStream;
  late final Stream<List<SubjectItem>> _subjectsStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _usersStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _schedulesStream;

  String? _selectedKelas;
  late String _selectedHari;

  @override
  void initState() {
    super.initState();
    _selectedHari = _getTodayWeekdayOrMonday();
    _classesStream = ClassService.streamClasses();
    _subjectsStream = SubjectService.streamSubjects(onlyActive: true);
    _usersStream = FirebaseFirestore.instance.collection('users').snapshots();
    _schedulesStream =
        FirebaseFirestore.instance.collection('schedules').snapshots();
    ScheduleImportService.runOfficialScheduleMigrationV4();
  }

  Future<void> _handleRefresh() async {
    await ScheduleImportService.runOfficialScheduleMigrationV4();
    if (!mounted) return;
    setState(() {});
  }

  ({Color bg, Color border, Color text}) _categoryRoomBadgePalette({
    required String kategoriJadwal,
    required String rawRuang,
  }) {
    final bool isMapil = ScheduleFormatHelper.isMapelPilihan(
      kategoriJadwal: kategoriJadwal,
      ruangan: rawRuang,
    );
    final String lower = rawRuang.trim().toLowerCase();
    if (isMapil) {
      if (lower.contains('r1')) {
        return (
          bg: const Color(0xFFEEF2FF),
          border: const Color(0xFFC7D2FE),
          text: const Color(0xFF4338CA),
        );
      }
      if (lower.contains('r2')) {
        return (
          bg: const Color(0xFFECFDF5),
          border: const Color(0xFFA7F3D0),
          text: const Color(0xFF047857),
        );
      }
      if (lower.contains('r3')) {
        return (
          bg: const Color(0xFFFFFBEB),
          border: const Color(0xFFFDE68A),
          text: const Color(0xFFB45309),
        );
      }
      return (
        bg: const Color(0xFFF3E8FF),
        border: const Color(0xFFD8B4FE),
        text: const Color(0xFF6B21A8),
      );
    }
    return (
      bg: const Color(0xFFF1F5F9),
      border: const Color(0xFFCBD5E1),
      text: const Color(0xFF334155),
    );
  }

  Widget _buildAdminScheduleCard({
    required QueryDocumentSnapshot<Map<String, dynamic>> doc,
    required String activeKelas,
    required List<String> availableClasses,
    required List<String> availableSubjects,
    required List<_TeacherOption> teachers,
  }) {
    final Map<String, dynamic> data = doc.data();
    final String mapel = (data['mataPelajaran'] ??
            data['mapel'] ??
            data['mata_pelajaran'] ??
            'Mata Pelajaran')
        .toString()
        .trim();
    final String rawGuruNama = (data['guru_nama'] ??
            data['guruName'] ??
            data['nama_guru'] ??
            data['guru'] ??
            '')
        .toString()
        .trim();
    final ScheduleTeacherDisplay teacherInfo =
        ScheduleFormatHelper.formatTeacherInfo(rawGuruNama);
    final String rawRuang =
        (data['ruangan'] ?? data['ruang'] ?? activeKelas).toString().trim();
    final String kategoriJadwal =
        (data['kategori_jadwal'] ?? data['kategoriJadwal'] ?? '')
            .toString()
            .trim();
    final bool isMapil = ScheduleFormatHelper.isMapelPilihan(
      kategoriJadwal: kategoriJadwal,
      ruangan: rawRuang,
    );
    final String categoryRoomBadgeLabel =
        ScheduleFormatHelper.formatCategoryRoomBadge(
      kategoriJadwal: kategoriJadwal,
      ruangan: rawRuang,
      fallbackKelas: activeKelas,
    );
    final ({Color bg, Color border, Color text}) roomPalette =
        _categoryRoomBadgePalette(
      kategoriJadwal: kategoriJadwal,
      rawRuang: rawRuang,
    );
    final String waktu = _formatTimeRange(data);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: _navyDark.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              _subjectIcon(mapel),
              color: _brightBlue,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _bgSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        waktu,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.clockStatus(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _brightBlue,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: roomPalette.bg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: roomPalette.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isMapil
                                ? Icons.auto_awesome_mosaic_outlined
                                : Icons.meeting_room_outlined,
                            size: 12,
                            color: roomPalette.text,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              categoryRoomBadgeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.subtitle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: roomPalette.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  mapel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: _navyDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  teacherInfo.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    fontWeight: teacherInfo.isLinked
                        ? FontWeight.w500
                        : FontWeight.w400,
                    color: teacherInfo.isLinked
                        ? const Color(0xFF475569)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Edit Jadwal',
                constraints: const BoxConstraints(
                  minWidth: 36,
                  minHeight: 36,
                ),
                padding: const EdgeInsets.all(6),
                onPressed: () => _openEditScheduleDialog(
                  docId: doc.id,
                  initialData: data,
                  initialKelas: activeKelas,
                  availableClasses: availableClasses,
                  availableSubjects: availableSubjects,
                  teachers: teachers,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFEAF2FF),
                  foregroundColor: _brightBlue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                ),
              ),
              const SizedBox(height: 6),
              IconButton(
                tooltip: 'Hapus Jadwal',
                constraints: const BoxConstraints(
                  minWidth: 36,
                  minHeight: 36,
                ),
                padding: const EdgeInsets.all(6),
                onPressed: () => _confirmDeleteSchedule(
                  docId: doc.id,
                  mapel: mapel,
                  kelas: activeKelas,
                  hari: _selectedHari,
                  waktu: waktu,
                  guruId: (data['guruId'] ??
                          data['guru_id'] ??
                          data['guru_uid'] ??
                          '')
                      .toString()
                      .trim(),
                  guruName: rawGuruNama,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFFFF5F5),
                  foregroundColor: _dangerRed,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(
                      color: Color(0xFFFCA5A5),
                    ),
                  ),
                ),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _getTodayWeekdayOrMonday() {
    final int weekday = DateTime.now().weekday;
    if (weekday >= 1 && weekday <= 5) {
      return _daftarHari[weekday - 1];
    }
    return 'Senin';
  }

  String _normalizeClassName(String raw) {
    return raw
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  int _parseStartMinutes(String timeStr) {
    final RegExpMatch? match =
        RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(timeStr);
    if (match == null) return 9999;
    final int h = int.tryParse(match.group(1) ?? '') ?? 99;
    final int m = int.tryParse(match.group(2) ?? '') ?? 99;
    return (h * 60) + m;
  }

  String _formatTimeRange(Map<String, dynamic> data) {
    final String jamMulai =
        (data['jamMulai'] ?? data['jam_mulai'] ?? data['waktu_mulai'] ?? '')
            .toString()
            .trim();
    final String jamSelesai = (data['jamSelesai'] ??
            data['jam_selesai'] ??
            data['waktu_tutup'] ??
            data['jam_tutup'] ??
            data['waktu_selesai'] ??
            '')
        .toString()
        .trim();
    if (jamMulai.isNotEmpty && jamSelesai.isNotEmpty) {
      final String startClean =
          jamMulai.replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '');
      final String endClean =
          jamSelesai.replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '');
      return '$startClean - $endClean WITA';
    }
    final String rawWaktu = (data['waktu'] ?? '').toString().trim();
    if (rawWaktu.isNotEmpty) return rawWaktu;
    return '-';
  }

  IconData _subjectIcon(String subjectName) {
    final String lower = subjectName.toLowerCase();
    if (lower.contains('matematika')) return Icons.calculate_rounded;
    if (lower.contains('fisika')) return Icons.science_outlined;
    if (lower.contains('kimia')) return Icons.biotech_rounded;
    if (lower.contains('biologi')) return Icons.eco_rounded;
    if (lower.contains('informatika') || lower.contains('komputer')) {
      return Icons.computer_rounded;
    }
    if (lower.contains('sejarah') || lower.contains('ppkn')) {
      return Icons.account_balance_rounded;
    }
    if (lower.contains('pjok') || lower.contains('olahraga')) {
      return Icons.sports_soccer_rounded;
    }
    return Icons.menu_book_rounded;
  }

  void _addUniqueCaseInsensitive(List<String> list, String value) {
    final String clean = value.trim();
    if (clean.isEmpty || clean == '-') return;
    final bool exists =
        list.any((item) => item.toLowerCase() == clean.toLowerCase());
    if (!exists) {
      list.add(clean);
    }
  }

  Future<void> _confirmDeleteSchedule({
    required String docId,
    required String mapel,
    required String kelas,
    required String hari,
    required String waktu,
    required String guruId,
    required String guruName,
  }) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: _dangerRed, size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Hapus Jadwal',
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
          'Apakah Anda yakin ingin menghapus jadwal $mapel untuk $kelas pada hari $hari ($waktu)?',
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF334155),
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _dangerRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(100, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Hapus',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await FirebaseFirestore.instance
          .collection('schedules')
          .doc(docId)
          .delete();

      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';
      try {
        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action': 'Menghapus jadwal $mapel ($kelas • $hari)',
          'actor_name': actorName,
          'actor_role': 'Administrator',
          'kelas': kelas,
          'mataPelajaran': mapel,
          'category': 'Hapus',
          'badge': 'Hapus',
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (_) {}

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text('Jadwal $mapel ($kelas) berhasil dihapus.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Gagal menghapus jadwal. Periksa koneksi internet Anda.',
          ),
        ),
      );
    }
  }

  Future<void> _openTeacherSyncPreviewSheet({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allScheduleDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allUserDocs,
  }) async {
    final OfficialSyncResult? result = await TeacherSyncPreviewSheet.show(
      context,
      allScheduleDocs: allScheduleDocs,
      allUserDocs: allUserDocs,
    );
    if (!mounted || result == null) return;
    await TeacherSyncPreviewSheet.showResultDialog(context, result);
  }

  Future<void> _openAutoLinkPreviewSheet({
    required String activeKelas,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allScheduleDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allUserDocs,
  }) async {
    final int? appliedCount = await AutoLinkPreviewSheet.show(
      context,
      activeClassName: activeKelas,
      allScheduleDocs: allScheduleDocs,
      allUserDocs: allUserDocs,
      onOpenOfficialSync: () {
        if (!mounted) return;
        _openTeacherSyncPreviewSheet(
          allScheduleDocs: allScheduleDocs,
          allUserDocs: allUserDocs,
        );
      },
    );
    if (!mounted || appliedCount == null || appliedCount <= 0) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: _greenSuccess,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Text(
          'Berhasil menautkan guru pada $appliedCount sesi jadwal',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  void _openAddScheduleDialog({
    required String initialKelas,
    required List<String> availableClasses,
    required List<String> availableSubjects,
    required List<_TeacherOption> teachers,
  }) {
    if (availableClasses.isEmpty) return;
    Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _ScheduleFormPage(
          initialKelas: initialKelas,
          initialHari: _selectedHari,
          availableClasses: availableClasses,
          availableSubjects: availableSubjects,
          teachers: teachers,
        ),
      ),
    );
  }

  void _openEditScheduleDialog({
    required String docId,
    required Map<String, dynamic> initialData,
    required String initialKelas,
    required List<String> availableClasses,
    required List<String> availableSubjects,
    required List<_TeacherOption> teachers,
  }) {
    Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _ScheduleFormPage(
          editingDocId: docId,
          initialData: initialData,
          initialKelas: initialKelas,
          initialHari: _selectedHari,
          availableClasses: availableClasses,
          availableSubjects: availableSubjects,
          teachers: teachers,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SchoolClass>>(
      stream: _classesStream,
      builder: (context, classesSnapshot) {
        return StreamBuilder<List<SubjectItem>>(
          stream: _subjectsStream,
          builder: (context, subjectsSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _usersStream,
              builder: (context, usersSnapshot) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _schedulesStream,
                  builder: (context, schedulesSnapshot) {
                    final List<String> availableClasses = <String>[];
                    final Set<String> seenClassNames = <String>{};
                    for (final SchoolClass c
                        in (classesSnapshot.data ?? const <SchoolClass>[])) {
                      final String name = c.nama.trim();
                      if (name.isEmpty) continue;
                      if (seenClassNames.add(name.toLowerCase())) {
                        availableClasses.add(name);
                      }
                    }
                    final List<SubjectItem> subjectItems =
                        (subjectsSnapshot.data != null &&
                                subjectsSnapshot.data!.isNotEmpty)
                            ? subjectsSnapshot.data!
                            : SubjectService.defaultSubjects;
                    final List<String> availableSubjects = <String>[];
                    final Map<String, String> canonicalSubjectByLower =
                        <String, String>{};
                    for (final item in subjectItems) {
                      final String name = item.nama.trim();
                      if (name.isEmpty) continue;
                      canonicalSubjectByLower[name.toLowerCase()] = name;
                      _addUniqueCaseInsensitive(availableSubjects, name);
                    }
                    String canonicalizeSubject(String raw) {
                      final String clean = raw.trim();
                      if (clean.isEmpty) return '';
                      final String normalized =
                          clean.toLowerCase() == 'matematika peminatan'
                              ? 'Matematika Tingkat Lanjut'
                              : clean;
                      return canonicalSubjectByLower[
                              normalized.toLowerCase()] ??
                          normalized;
                    }

                    final List<_TeacherOption> teachers = <_TeacherOption>[];

                    final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                        userDocs = usersSnapshot.data?.docs ?? const [];
                    for (final doc in userDocs) {
                      final Map<String, dynamic> data = doc.data();
                      final String role =
                          (data['role'] ?? '').toString().toLowerCase().trim();
                      final String status =
                          (data['status_akun'] ?? data['status'] ?? 'Aktif')
                              .toString()
                              .toLowerCase()
                              .trim();

                      final dynamic rawMapelAmpu = data['mapel_ampu'];
                      if (rawMapelAmpu is Iterable) {
                        for (final dynamic m in rawMapelAmpu) {
                          final String mapelStr =
                              canonicalizeSubject(m.toString());
                          _addUniqueCaseInsensitive(
                            availableSubjects,
                            mapelStr,
                          );
                        }
                      }
                      final String singleMapel = canonicalizeSubject(
                        (data['mapel'] ?? data['mata_pelajaran'] ?? '')
                            .toString(),
                      );
                      if (singleMapel.isNotEmpty && singleMapel != '-') {
                        _addUniqueCaseInsensitive(
                          availableSubjects,
                          singleMapel,
                        );
                      }

                      // Muat seluruh akun Guru berstatus 'Aktif' tanpa filter wali_kelas / mata_pelajaran
                      if (role == 'guru' &&
                          status != 'nonaktif' &&
                          status != 'non-aktif' &&
                          status != 'tidak aktif' &&
                          status != 'lulus') {
                        final String rawName =
                            (data['nama_lengkap'] ?? data['nama'] ?? '')
                                .toString()
                                .trim();
                        final String emailFallback =
                            (data['email'] ?? '').toString().split('@').first;
                        final String displayName = rawName.isNotEmpty
                            ? rawName
                            : (emailFallback.isNotEmpty
                                ? emailFallback[0].toUpperCase() +
                                    emailFallback.substring(1)
                                : 'Guru');
                        final List<String> teacherSubjs = <String>[];
                        if (rawMapelAmpu is Iterable) {
                          for (final dynamic m in rawMapelAmpu) {
                            final String cleanM =
                                canonicalizeSubject(m.toString());
                            if (cleanM.isNotEmpty && cleanM != '-') {
                              _addUniqueCaseInsensitive(teacherSubjs, cleanM);
                            }
                          }
                        }
                        if (singleMapel.isNotEmpty && singleMapel != '-') {
                          _addUniqueCaseInsensitive(teacherSubjs, singleMapel);
                        }
                        teachers.add(
                          _TeacherOption(
                            uid: doc.id,
                            name: displayName,
                            mapelInfo: teacherSubjs.isNotEmpty
                                ? teacherSubjs.join(', ')
                                : singleMapel,
                            subjects: teacherSubjs,
                          ),
                        );
                      }
                    }

                    teachers.sort(
                      (a, b) =>
                          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                    );

                    final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                        scheduleDocs = schedulesSnapshot.data?.docs ?? const [];
                    for (final doc in scheduleDocs) {
                      final Map<String, dynamic> data = doc.data();
                      final String mapel = canonicalizeSubject(
                        (data['mataPelajaran'] ??
                                data['mapel'] ??
                                data['mata_pelajaran'] ??
                                '')
                            .toString(),
                      );
                      if (mapel.isNotEmpty) {
                        _addUniqueCaseInsensitive(availableSubjects, mapel);
                      }
                    }

                    availableSubjects.sort(
                      (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
                    );

                final bool hasClasses = availableClasses.isNotEmpty;
                final bool selectedClassStillExists = _selectedKelas != null &&
                    availableClasses.contains(_selectedKelas);
                final String activeKelas = !hasClasses
                    ? ''
                    : selectedClassStillExists
                        ? _selectedKelas!
                        : availableClasses.first;
                if (hasClasses &&
                    _selectedKelas != null &&
                    !selectedClassStillExists) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    if (_selectedKelas != activeKelas) {
                      setState(() => _selectedKelas = activeKelas);
                    }
                  });
                }

                final String normSelectedClass =
                    hasClasses ? _normalizeClassName(activeKelas) : '';

                // Hari yang memiliki jadwal aktif untuk kelas terpilih (indikator titik)
                final Set<String> activeDaysForClass = <String>{};
                if (hasClasses) {
                  for (final doc in scheduleDocs) {
                    final Map<String, dynamic> data = doc.data();
                    final String docClass = _normalizeClassName(
                      (data['kelas'] ?? '').toString(),
                    );
                    if (docClass != normSelectedClass) continue;
                    final String docHari =
                        (data['hari'] ?? '').toString().trim().toLowerCase();
                    if (docHari.isNotEmpty) {
                      activeDaysForClass.add(docHari);
                    }
                  }
                }

                final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                    daySchedules = !hasClasses
                        ? <QueryDocumentSnapshot<Map<String, dynamic>>>[]
                        : List<QueryDocumentSnapshot<Map<String, dynamic>>>.of(
                            scheduleDocs.where((doc) {
                              final Map<String, dynamic> data = doc.data();
                              final String docClass = _normalizeClassName(
                                (data['kelas'] ?? '').toString(),
                              );
                              final String docHari = (data['hari'] ?? '')
                                  .toString()
                                  .toLowerCase()
                                  .trim();
                              return docClass == normSelectedClass &&
                                  docHari == _selectedHari.toLowerCase().trim();
                            }),
                          );

                int compareByTimeAndRoom(
                  QueryDocumentSnapshot<Map<String, dynamic>> a,
                  QueryDocumentSnapshot<Map<String, dynamic>> b,
                ) {
                  final Map<String, dynamic> da = a.data();
                  final Map<String, dynamic> db = b.data();
                  final String startA = (da['jamMulai'] ??
                          da['jam_mulai'] ??
                          da['waktu_mulai'] ??
                          da['waktu'] ??
                          '')
                      .toString();
                  final String startB = (db['jamMulai'] ??
                          db['jam_mulai'] ??
                          db['waktu_mulai'] ??
                          db['waktu'] ??
                          '')
                      .toString();
                  final int timeCmp = _parseStartMinutes(startA)
                      .compareTo(_parseStartMinutes(startB));
                  if (timeCmp != 0) return timeCmp;

                  final String ruangA =
                      (da['ruangan'] ?? da['ruang'] ?? '').toString().trim();
                  final String ruangB =
                      (db['ruangan'] ?? db['ruang'] ?? '').toString().trim();
                  final int roomOrderCmp = ScheduleFormatHelper.roomSortOrder(
                    ruangA,
                  ).compareTo(ScheduleFormatHelper.roomSortOrder(ruangB));
                  if (roomOrderCmp != 0) return roomOrderCmp;
                  final int roomTextCmp =
                      ruangA.toLowerCase().compareTo(ruangB.toLowerCase());
                  if (roomTextCmp != 0) return roomTextCmp;

                  final String mapelA = (da['mataPelajaran'] ??
                          da['mapel'] ??
                          da['mata_pelajaran'] ??
                          '')
                      .toString();
                  final String mapelB = (db['mataPelajaran'] ??
                          db['mapel'] ??
                          db['mata_pelajaran'] ??
                          '')
                      .toString();
                  return mapelA.toLowerCase().compareTo(mapelB.toLowerCase());
                }

                daySchedules.sort(compareByTimeAndRoom);

                final String sessionCountBadge =
                    '${daySchedules.length} Sesi';

            return Scaffold(
              backgroundColor: _bgSoft,
              appBar: VeloraAdaptivePageHeader(
                title: 'Kelola Jadwal Pelajaran',
                subtitle: 'SMA Negeri 2 Tondano • Jadwal Kelas Senin–Jumat',
                desktopActions: [
                  if (hasClasses) ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _navyDark,
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _openAutoLinkPreviewSheet(
                        activeKelas: activeKelas,
                        allScheduleDocs: scheduleDocs,
                        allUserDocs: userDocs,
                      ),
                      icon: const Icon(Icons.link_rounded, size: 17),
                      label: const Text('Tautkan Guru'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _navyDark,
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _openTeacherSyncPreviewSheet(
                        allScheduleDocs: scheduleDocs,
                        allUserDocs: userDocs,
                      ),
                      icon: const Icon(Icons.sync_rounded, size: 17),
                      label: const Text('Sinkron Jadwal'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _navyDark,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _openAddScheduleDialog(
                        initialKelas: activeKelas,
                        availableClasses: availableClasses,
                        availableSubjects: availableSubjects,
                        teachers: teachers,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Tambah Jadwal'),
                    ),
                  ],
                ],
                mobileActions: [
                  if (hasClasses)
                    PopupMenuButton<String>(
                      tooltip: 'Opsi Jadwal',
                      color: Colors.white,
                      surfaceTintColor: Colors.transparent,
                      elevation: 6,
                      position: PopupMenuPosition.under,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      onSelected: (String value) {
                        if (value == 'auto_link') {
                          _openAutoLinkPreviewSheet(
                            activeKelas: activeKelas,
                            allScheduleDocs: scheduleDocs,
                            allUserDocs: userDocs,
                          );
                        } else if (value == 'official_sync') {
                          _openTeacherSyncPreviewSheet(
                            allScheduleDocs: scheduleDocs,
                            allUserDocs: userDocs,
                          );
                        }
                      },
                      itemBuilder: (BuildContext menuContext) =>
                          <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'auto_link',
                          height: 44,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.link_rounded,
                                size: 19,
                                color: _navyDark,
                              ),
                              const SizedBox(width: 11),
                              Text(
                                'Tautkan Guru Otomatis',
                                style: AppTypography.bodyStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: _navyDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'official_sync',
                          height: 44,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.sync_rounded,
                                size: 19,
                                color: _navyDark,
                              ),
                              const SizedBox(width: 11),
                              Text(
                                'Sinkronisasi Guru & Jadwal',
                                style: AppTypography.bodyStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: _navyDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              floatingActionButton: (hasClasses && ResponsiveLayout.isMobile(context))
                  ? FloatingActionButton.extended(
                      backgroundColor: const Color(0xFF1D6CE0),
                      foregroundColor: Colors.white,
                      elevation: 3,
                      shape: const StadiumBorder(),
                      onPressed: () => _openAddScheduleDialog(
                        initialKelas: activeKelas,
                        availableClasses: availableClasses,
                        availableSubjects: availableSubjects,
                        teachers: teachers,
                      ),
                      icon: const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 20,
                      ),
                      label: const Text(
                        'Tambah Jadwal',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    )
                  : null,
              body: ResponsivePageContainer(
                type: ResponsivePageWidth.wide,
                child: classesSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !hasClasses
                    ? const Center(
                        child: CircularProgressIndicator(color: _navyDark),
                      )
                    : !hasClasses
                        ? RefreshIndicator(
                            color: _navyDark,
                            onRefresh: _handleRefresh,
                            child: LayoutBuilder(
                              builder: (context, constraints) =>
                                  SingleChildScrollView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(24),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: constraints.maxHeight - 48,
                                  ),
                                  child: Center(
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(24),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.class_outlined,
                                            size: 42,
                                            color: AppTypography.inkHint,
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            'Belum ada data kelas. Tambahkan terlebih dahulu di menu Kelola Kelas.',
                                            textAlign: TextAlign.center,
                                            style: AppTypography.subtitle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppTypography.inkHeading,
                                              height: 1.45,
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: _navyDark,
                                              foregroundColor: Colors.white,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 18,
                                                vertical: 11,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            onPressed: () {
                                              Navigator.of(context).push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      const AdminClassesScreen(),
                                                ),
                                              );
                                            },
                                            icon: const Icon(
                                              Icons.class_rounded,
                                              size: 18,
                                            ),
                                            label: const Text(
                                              'Buka Kelola Kelas',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        : Column(
                  children: [
                  // 1. KARTU FILTER KELAS & PILL HARI (Senin–Jumat)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: _navyDark.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GroupedClassSelectorField(
                          classes: availableClasses,
                          selectedClass: availableClasses.contains(activeKelas)
                              ? activeKelas
                              : availableClasses.first,
                          labelText: 'Pilih Kelas',
                          borderRadius: 12,
                          fillColor: _bgSoft,
                          onChanged: (value) {
                            setState(() {
                              _selectedKelas = value;
                            });
                          },
                        ),
                        const SizedBox(height: 12),

                        // Pill Hari (Senin - Jumat) dengan indikator titik hari aktif
                        Row(
                          children: List<Widget>.generate(
                            _daftarHari.length,
                            (index) {
                              final String hari = _daftarHari[index];
                              final bool isSelected = _selectedHari == hari;
                              final bool hasDaySchedule = activeDaysForClass
                                  .contains(hari.toLowerCase());
                              return Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right:
                                        index == _daftarHari.length - 1 ? 0 : 6,
                                  ),
                                  child: Material(
                                    color:
                                        isSelected ? _navyDark : _bgSoft,
                                    borderRadius: BorderRadius.circular(20),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(20),
                                      onTap: () => setState(() {
                                        _selectedHari = hari;
                                      }),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: isSelected
                                                ? _navyDark
                                                : const Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                hari,
                                                maxLines: 1,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: isSelected
                                                      ? Colors.white
                                                      : _navyDark,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Container(
                                              width: 4.5,
                                              height: 4.5,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: hasDaySchedule
                                                    ? (isSelected
                                                        ? const Color(
                                                            0xFF93C5FD,
                                                          )
                                                        : _brightBlue)
                                                    : Colors.transparent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. HEADER RINGKASAN HARI & METRIK SESI/RUANG AKURAT
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$activeKelas • Hari $_selectedHari',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            sessionCountBadge,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: _brightBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 3. DAFTAR JADWAL PELAJARAN REAL-TIME (KRONOLOGIS PER ROMBEL / PULL-TO-REFRESH)
                  Expanded(
                    child: RefreshIndicator(
                      color: _navyDark,
                      onRefresh: _handleRefresh,
                      child: schedulesSnapshot.connectionState ==
                              ConnectionState.waiting
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 120),
                                Center(
                                  child: CircularProgressIndicator(
                                    color: _navyDark,
                                  ),
                                ),
                              ],
                            )
                          : daySchedules.isEmpty
                              ? SingleChildScrollView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 0, 16, 96),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _selectedHari.toLowerCase() == 'jumat'
                                              ? Icons.event_available_rounded
                                              : Icons.calendar_today_outlined,
                                          size: 42,
                                          color: _selectedHari.toLowerCase() ==
                                                  'jumat'
                                              ? _brightBlue.withValues(
                                                  alpha: 0.75,
                                                )
                                              : AppTypography.inkHint,
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          _selectedHari.toLowerCase() == 'jumat'
                                              ? "Tidak ada jadwal pelajaran reguler pada hari Jumat (KBM reguler berlangsung Senin–Kamis). Tekan '+ Tambah Jadwal' untuk menambah sesi tambahan."
                                              : "Belum ada jadwal untuk $activeKelas pada hari $_selectedHari. Tekan tombol '+ Tambah Jadwal' untuk menambahkan.",
                                          textAlign: TextAlign.center,
                                          style: AppTypography.supporting(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: AppTypography.inkMuted,
                                            height: 1.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : ResponsiveLayout.isDesktop(context)
                                  ? SingleChildScrollView(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      padding: EdgeInsets.fromLTRB(
                                        ResponsiveLayout.horizontalPadding(
                                          context,
                                        ),
                                        0,
                                        ResponsiveLayout.horizontalPadding(
                                          context,
                                        ),
                                        96,
                                      ),
                                      child: DesktopDataTableCard(
                                        columns: const <DesktopTableColumn>[
                                          DesktopTableColumn(
                                            label: 'Waktu (WITA)',
                                            flex: 16,
                                          ),
                                          DesktopTableColumn(
                                            label: 'Mata Pelajaran',
                                            flex: 26,
                                          ),
                                          DesktopTableColumn(
                                            label: 'Guru Pengampu',
                                            flex: 24,
                                          ),
                                          DesktopTableColumn(
                                            label: 'Kategori & Ruangan',
                                            flex: 20,
                                          ),
                                          DesktopTableColumn(
                                            label: 'Aksi',
                                            fixedWidth: 120,
                                            alignment: Alignment.centerRight,
                                          ),
                                        ],
                                        rows: daySchedules.map((doc) {
                                          final Map<String, dynamic> data =
                                              doc.data();
                                          final String mapel = (data[
                                                      'mataPelajaran'] ??
                                                  data['mapel'] ??
                                                  data['mata_pelajaran'] ??
                                                  'Mata Pelajaran')
                                              .toString()
                                              .trim();
                                          final String rawGuruNama = (data[
                                                      'guru_nama'] ??
                                                  data['guruName'] ??
                                                  data['nama_guru'] ??
                                                  data['guru'] ??
                                                  '')
                                              .toString()
                                              .trim();
                                          final ScheduleTeacherDisplay
                                              teacherInfo =
                                              ScheduleFormatHelper
                                                  .formatTeacherInfo(
                                            rawGuruNama,
                                          );
                                          final String rawRuang =
                                              (data['ruangan'] ??
                                                      data['ruang'] ??
                                                      activeKelas)
                                                  .toString()
                                                  .trim();
                                          final String kategoriJadwal =
                                              (data['kategori_jadwal'] ??
                                                      data['kategoriJadwal'] ??
                                                      '')
                                                  .toString()
                                                  .trim();
                                          final String badgeLabel =
                                              ScheduleFormatHelper
                                                  .formatCategoryRoomBadge(
                                            kategoriJadwal: kategoriJadwal,
                                            ruangan: rawRuang,
                                            fallbackKelas: activeKelas,
                                          );
                                          final String waktu =
                                              _formatTimeRange(data);

                                          return DesktopTableRowData(
                                            onTap: () =>
                                                _openEditScheduleDialog(
                                              docId: doc.id,
                                              initialData: data,
                                              initialKelas: activeKelas,
                                              availableClasses:
                                                  availableClasses,
                                              availableSubjects:
                                                  availableSubjects,
                                              teachers: teachers,
                                            ),
                                            cells: <Widget>[
                                              Text(
                                                waktu,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.dataValue(
                                                  fontSize: 12.5,
                                                  color: _navyDark,
                                                ),
                                              ),
                                              Text(
                                                mapel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.dataValue(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color:
                                                      AppTypography.inkHeading,
                                                ),
                                              ),
                                              Text(
                                                teacherInfo.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.supporting(
                                                  fontSize: 12.5,
                                                  color: teacherInfo.isLinked
                                                      ? AppTypography
                                                          .inkSecondary
                                                      : AppTypography.inkMuted,
                                                ),
                                              ),
                                              Text(
                                                badgeLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.supporting(
                                                  fontSize: 12.5,
                                                  color: AppTypography
                                                      .inkSecondary,
                                                ),
                                              ),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.end,
                                                children: [
                                                  DesktopGhostAction(
                                                    label: 'Edit',
                                                    color: _brightBlue,
                                                    onPressed: () =>
                                                        _openEditScheduleDialog(
                                                      docId: doc.id,
                                                      initialData: data,
                                                      initialKelas: activeKelas,
                                                      availableClasses:
                                                          availableClasses,
                                                      availableSubjects:
                                                          availableSubjects,
                                                      teachers: teachers,
                                                    ),
                                                  ),
                                                  DesktopGhostAction(
                                                    label: 'Hapus',
                                                    color: _dangerRed,
                                                    onPressed: () =>
                                                        _confirmDeleteSchedule(
                                                      docId: doc.id,
                                                      mapel: mapel,
                                                      kelas: activeKelas,
                                                      hari: _selectedHari,
                                                      waktu: waktu,
                                                      guruId: (data['guruId'] ??
                                                              data['guru_id'] ??
                                                              data[
                                                                  'guru_uid'] ??
                                                              '')
                                                          .toString()
                                                          .trim(),
                                                      guruName: rawGuruNama,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          );
                                        }).toList(),
                                      ),
                                    )
                                  : (!ResponsiveLayout.isMobile(context))
                                  ? SingleChildScrollView(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      padding: EdgeInsets.fromLTRB(
                                        ResponsiveLayout.horizontalPadding(
                                          context,
                                        ),
                                        0,
                                        ResponsiveLayout.horizontalPadding(
                                          context,
                                        ),
                                        96,
                                      ),
                                      child: ResponsiveCardGrid(
                                        mobileColumns: 1,
                                        tabletColumns: 2,
                                        desktopColumns: 2,
                                        spacing: 12,
                                        runSpacing: 10,
                                        children: daySchedules
                                            .map(
                                              (doc) => _buildAdminScheduleCard(
                                                doc: doc,
                                                activeKelas: activeKelas,
                                                availableClasses:
                                                    availableClasses,
                                                availableSubjects:
                                                    availableSubjects,
                                                teachers: teachers,
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    )
                                  : ListView.builder(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        0,
                                        16,
                                        96,
                                      ),
                                      itemCount: daySchedules.length,
                                      itemBuilder: (context, index) =>
                                          _buildAdminScheduleCard(
                                        doc: daySchedules[index],
                                        activeKelas: activeKelas,
                                        availableClasses: availableClasses,
                                        availableSubjects: availableSubjects,
                                        teachers: teachers,
                                      ),
                                    ),
                    ),
                  ),
                ],
                ),
              ),
            );
              },
            );
          },
        );
          },
        );
      },
    );
  }
}

class _ScheduleFormPage extends StatefulWidget {
  final String? editingDocId;
  final Map<String, dynamic>? initialData;
  final String initialKelas;
  final String initialHari;
  final List<String> availableClasses;
  final List<String> availableSubjects;
  final List<_TeacherOption> teachers;

  const _ScheduleFormPage({
    this.editingDocId,
    this.initialData,
    required this.initialKelas,
    required this.initialHari,
    required this.availableClasses,
    required this.availableSubjects,
    required this.teachers,
  });

  @override
  State<_ScheduleFormPage> createState() => _ScheduleFormPageState();
}

class _ScheduleFormPageState extends State<_ScheduleFormPage> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  static const List<String> _daftarHari = <String>[
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _ruangCtrl;

  late String _selectedKelas;
  late String _selectedHari;
  String? _selectedMapel;
  String _selectedTeacherUid = '';
  String _lastAutoRoom = '';

  TimeOfDay _jamMulai = const TimeOfDay(hour: 7, minute: 30);
  TimeOfDay _jamSelesai = const TimeOfDay(hour: 9, minute: 0);

  bool _isSaving = false;
  String? _timeError;
  String? _bannerError;

  bool get _isEdit => widget.editingDocId != null;

  _TeacherOption? get _selectedTeacher {
    if (_selectedTeacherUid.trim().isEmpty) return null;
    for (final t in widget.teachers) {
      if (t.uid == _selectedTeacherUid) return t;
    }
    return null;
  }

  bool _teacherMatchesSubject(_TeacherOption teacher, String? targetMapel) {
    final String cleanTarget = (targetMapel ?? '').trim().toLowerCase();
    if (cleanTarget.isEmpty || teacher.subjects.isEmpty) return false;
    return teacher.subjects.any(
      (String s) => s.trim().toLowerCase() == cleanTarget,
    );
  }

  List<_TeacherOption> _sortedTeachersForSubject(String? targetMapel) {
    final List<_TeacherOption> sorted = List<_TeacherOption>.from(widget.teachers);
    sorted.sort((a, b) {
      final bool aMatch = _teacherMatchesSubject(a, targetMapel);
      final bool bMatch = _teacherMatchesSubject(b, targetMapel);
      if (aMatch != bMatch) return aMatch ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return sorted;
  }

  Future<void> _openTeacherPickerSheet(
    List<_TeacherOption> orderedTeachers,
  ) async {
    FocusScope.of(context).unfocus();
    final String? picked = await showVeloraAdaptiveModal<String>(
      context: context,
      maxWidth: 520,
      maxHeightFactor: 0.80,
      builder: (_) => _TeacherPickerSheet(
        teachers: orderedTeachers,
        selectedTeacherUid: _selectedTeacherUid,
        targetMapel: _selectedMapel,
        matchesSubject: _teacherMatchesSubject,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedTeacherUid = picked;
      _bannerError = null;
    });
  }

  @override
  void initState() {
    super.initState();
    final Map<String, dynamic>? init = widget.initialData;
    final String rawInitKelas =
        (init?['kelas'] ?? widget.initialKelas).toString().trim();
    final String normalizedInitKelas =
        ClassService.normalizeToStandardClassName(rawInitKelas) ?? rawInitKelas;
    final String rawInitHari =
        (init?['hari'] ?? widget.initialHari).toString().trim();

    _selectedKelas = widget.availableClasses.contains(normalizedInitKelas)
        ? normalizedInitKelas
        : (widget.availableClasses.contains(widget.initialKelas)
            ? widget.initialKelas
            : widget.availableClasses.first);
    _selectedHari = _daftarHari.contains(rawInitHari)
        ? rawInitHari
        : (_daftarHari.contains(widget.initialHari)
            ? widget.initialHari
            : _daftarHari.first);

    _lastAutoRoom = _defaultRoomFromClass(_selectedKelas);
    final String rawInitRuang =
        (init?['ruangan'] ?? init?['ruang'] ?? '').toString().trim();
    final String initRuangLower = rawInitRuang.toLowerCase();
    final String initRuang = (initRuangLower == 'ruang x-a' ||
            initRuangLower == 'ruang x-b' ||
            initRuangLower == 'ruang x-c')
        ? 'Ruang X'
        : rawInitRuang;
    _ruangCtrl = TextEditingController(
      text: initRuang.isNotEmpty ? initRuang : _lastAutoRoom,
    );

    if (init != null) {
      final String initMapel = (init['mataPelajaran'] ??
              init['mapel'] ??
              init['mata_pelajaran'] ??
              '')
          .toString()
          .trim();
      if (initMapel.isNotEmpty) {
        _selectedMapel = initMapel;
      }

      final String initGuruId =
          (init['guru_uid'] ?? init['guruId'] ?? init['guru_id'] ?? '')
              .toString()
              .trim();
      final String rawInitGuruName = (init['guru_nama'] ??
              init['guruName'] ??
              init['nama_guru'] ??
              init['guru'] ??
              '')
          .toString()
          .trim();
      final String initGuruName =
          ScheduleFormatHelper.formatTeacherInfo(rawInitGuruName).cleanName;
      final String normInitName = initGuruName
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll(RegExp(r'\.+$'), '');
      final String baseInitName =
          initGuruName.split(',').first.trim().toLowerCase();

      for (final t in widget.teachers) {
        final String normTName = t.name
            .toLowerCase()
            .replaceAll(RegExp(r'\s+'), ' ')
            .replaceAll(RegExp(r'\.+$'), '');
        final String baseTName =
            t.name.split(',').first.trim().toLowerCase();
        if ((initGuruId.isNotEmpty && t.uid == initGuruId) ||
            (normInitName.isNotEmpty && normTName == normInitName) ||
            (baseInitName.isNotEmpty && baseTName == baseInitName)) {
          _selectedTeacherUid = t.uid;
          if ((_selectedMapel == null || _selectedMapel!.isEmpty) &&
              t.subjects.isNotEmpty) {
            _selectedMapel = t.subjects.first;
          }
          break;
        }
      }

      final String startStr = (init['jamMulai'] ??
              init['jam_mulai'] ??
              init['waktu_mulai'] ??
              '')
          .toString()
          .trim();
      final String endStr = (init['jamSelesai'] ??
              init['jam_selesai'] ??
              init['waktu_tutup'] ??
              init['waktu_selesai'] ??
              '')
          .toString()
          .trim();
      final int? sMin = _parseTimeToMinutes(startStr);
      final int? eMin = _parseTimeToMinutes(endStr);
      if (sMin != null) {
        _jamMulai = TimeOfDay(hour: sMin ~/ 60, minute: sMin % 60);
      }
      if (eMin != null) {
        _jamSelesai = TimeOfDay(hour: eMin ~/ 60, minute: eMin % 60);
      }
    }
  }

  @override
  void dispose() {
    _ruangCtrl.dispose();
    super.dispose();
  }

  String _defaultRoomFromClass(String kelas) {
    return ScheduleFormatHelper.formatCleanRoomName(
      kelas,
      fallbackKelas: kelas,
    );
  }

  String _formatHHmm(TimeOfDay time) {
    final String h = time.hour.toString().padLeft(2, '0');
    final String m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  int _toMinutes(TimeOfDay time) => (time.hour * 60) + time.minute;

  int? _parseTimeToMinutes(String raw) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (m == null) return null;
    final int? h = int.tryParse(m.group(1) ?? '');
    final int? min = int.tryParse(m.group(2) ?? '');
    if (h == null || min == null) return null;
    return (h * 60) + min;
  }

  String _normalizeClass(String raw) {
    return raw
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  Future<void> _pickTime({required bool isStart}) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _jamMulai : _jamSelesai,
      helpText: isStart ? 'PILIH JAM MULAI' : 'PILIH JAM SELESAI',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _jamMulai = picked;
      } else {
        _jamSelesai = picked;
      }
      _timeError = _toMinutes(_jamSelesai) <= _toMinutes(_jamMulai)
          ? 'Jam selesai harus lebih besar dari jam mulai'
          : null;
      _bannerError = null;
    });
  }

  InputDecoration _inputDecoration({
    required String label,
    String? hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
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
      prefixIcon: Icon(icon, size: 18, color: _navyDark),
      filled: true,
      fillColor: _bgSoft,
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
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _dangerRed, width: 1.4),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _dangerRed, width: 1.8),
      ),
    );
  }

  Future<void> _handleSave() async {
    FocusScope.of(context).unfocus();
    final bool formValid = _formKey.currentState?.validate() ?? false;
    final bool timeValid = _toMinutes(_jamSelesai) > _toMinutes(_jamMulai);

    if (!timeValid) {
      setState(() {
        _timeError = 'Jam selesai harus lebih besar dari jam mulai';
      });
    } else {
      setState(() => _timeError = null);
    }

    if (!formValid || !timeValid) {
      setState(() {
        _bannerError = 'Periksa kembali kolom yang bertanda merah';
      });
      return;
    }

    final _TeacherOption? selectedTeacher = _selectedTeacher;

    setState(() {
      _isSaving = true;
      _bannerError = null;
    });

    try {
      final String jamMulaiStr = _formatHHmm(_jamMulai);
      final String jamSelesaiStr = _formatHHmm(_jamSelesai);
      final int newStartMin = _toMinutes(_jamMulai);
      final int newEndMin = _toMinutes(_jamSelesai);
      final String ruangClean = _ruangCtrl.text.trim();
      final String mapel = _selectedMapel!;
      final String normNewClass = _normalizeClass(_selectedKelas);
      final String normNewDay = _selectedHari.toLowerCase().trim();

      // Validasi anti-bentrok (startA < endB && startB < endA)
      final QuerySnapshot<Map<String, dynamic>> existingSnap =
          await FirebaseFirestore.instance
              .collection('schedules')
              .get()
              .timeout(const Duration(seconds: 5));

      for (final doc in existingSnap.docs) {
        if (_isEdit && doc.id == widget.editingDocId) continue;

        final Map<String, dynamic> ex = doc.data();
        final String exDay =
            (ex['hari'] ?? '').toString().toLowerCase().trim();
        if (exDay != normNewDay) continue;

        final String exStartRaw = (ex['jamMulai'] ??
                ex['jam_mulai'] ??
                ex['waktu_mulai'] ??
                '')
            .toString()
            .trim();
        final String exEndRaw = (ex['jamSelesai'] ??
                ex['jam_selesai'] ??
                ex['waktu_tutup'] ??
                ex['waktu_selesai'] ??
                '')
            .toString()
            .trim();
        final int? exStart = _parseTimeToMinutes(exStartRaw);
        final int? exEnd = _parseTimeToMinutes(exEndRaw);
        if (exStart == null || exEnd == null) continue;

        final bool overlaps = newStartMin < exEnd && exStart < newEndMin;
        if (!overlaps) continue;

        final String exClass = (ex['kelas'] ?? '').toString().trim();
        final String exNormClass = _normalizeClass(exClass);
        final String exMapel = (ex['mataPelajaran'] ??
                ex['mapel'] ??
                ex['mata_pelajaran'] ??
                'Mata Pelajaran')
            .toString()
            .trim();
        final String exGuruId =
            (ex['guru_uid'] ?? ex['guruId'] ?? ex['guru_id'] ?? '')
                .toString()
                .trim();
        final String exGuruName = (ex['guru_nama'] ??
                ex['guruName'] ??
                ex['nama_guru'] ??
                ex['guru'] ??
                '')
            .toString()
            .trim();

        final bool sameClass =
            exNormClass.isNotEmpty && exNormClass == normNewClass;
        final bool sameTeacher = selectedTeacher != null &&
            ((exGuruId.isNotEmpty && exGuruId == selectedTeacher.uid) ||
                (exGuruName.isNotEmpty &&
                    exGuruName.toLowerCase() ==
                        selectedTeacher.name.toLowerCase()));

        if (sameTeacher) {
          if (!mounted) return;
          setState(() {
            _isSaving = false;
            _bannerError =
                'Jadwal bentrok! ${selectedTeacher.name} sudah mengajar di $exClass pada jam $exStartRaw - $exEndRaw WITA.';
          });
          return;
        }
        if (sameClass) {
          final String exKategori = ScheduleFormatHelper.resolveCategoryLabel(
            kategoriJadwal:
                (ex['kategori_jadwal'] ?? ex['kategoriJadwal'] ?? '').toString(),
            ruangan: (ex['ruangan'] ?? ex['ruang'] ?? '').toString(),
          );
          final String newKategori = ScheduleFormatHelper.resolveCategoryLabel(
            kategoriJadwal: (widget.initialData?['kategori_jadwal'] ??
                    widget.initialData?['kategoriJadwal'] ??
                    '')
                .toString(),
            ruangan: ruangClean,
          );
          final String exRuang = (ex['ruangan'] ?? ex['ruang'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          final String newRuang = ruangClean.trim().toLowerCase();
          final bool isParallelPilihan = exKategori == 'Pilihan' &&
              newKategori == 'Pilihan' &&
              exRuang.isNotEmpty &&
              newRuang.isNotEmpty &&
              exRuang != newRuang;
          if (!isParallelPilihan) {
            if (!mounted) return;
            setState(() {
              _isSaving = false;
              _bannerError =
                  'Jadwal bentrok! $_selectedKelas sudah memiliki jadwal "$exMapel" pada hari $_selectedHari jam $exStartRaw - $exEndRaw WITA.';
            });
            return;
          }
        }
      }

      final String resolvedKategori = ScheduleFormatHelper.resolveCategoryLabel(
        kategoriJadwal: (widget.initialData?['kategori_jadwal'] ??
                widget.initialData?['kategoriJadwal'] ??
                '')
            .toString(),
        ruangan: ruangClean,
      );
      final String teacherUid = selectedTeacher?.uid ?? '';
      final String teacherName = selectedTeacher?.name ?? '';
      final Map<String, dynamic> payload = <String, dynamic>{
        'kelas': _selectedKelas,
        'hari': _selectedHari,
        'mataPelajaran': mapel,
        'mapel': mapel,
        'mata_pelajaran': mapel,
        'guruId': teacherUid,
        'guru_id': teacherUid,
        'guru_uid': teacherUid,
        'guruName': teacherName,
        'nama_guru': teacherName,
        'guru': teacherName,
        'guru_nama': teacherName,
        'jamMulai': jamMulaiStr,
        'jamSelesai': jamSelesaiStr,
        'jam_mulai': jamMulaiStr,
        'jam_selesai': jamSelesaiStr,
        'waktu_mulai': jamMulaiStr,
        'waktu_tutup': jamSelesaiStr,
        'waktu': '$jamMulaiStr - $jamSelesaiStr WITA',
        'ruangan': ruangClean,
        'ruang': ruangClean,
        'kategori_jadwal': resolvedKategori,
        'updated_at': FieldValue.serverTimestamp(),
      };

      if (_isEdit) {
        payload['kode_guru'] = FieldValue.delete();
        await FirebaseFirestore.instance
            .collection('schedules')
            .doc(widget.editingDocId!)
            .set(payload, SetOptions(merge: true));
      } else {
        payload['created_at'] = FieldValue.serverTimestamp();
        await FirebaseFirestore.instance.collection('schedules').add(payload);
      }

      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';
      try {
        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action': _isEdit
              ? 'Memperbarui jadwal $mapel ($_selectedKelas • $_selectedHari)'
              : 'Menambahkan jadwal $mapel ($_selectedKelas • $_selectedHari)',
          'actor_name': actorName,
          'actor_role': 'Administrator',
          'kelas': _selectedKelas,
          'mataPelajaran': mapel,
          'category': 'Kelola Data',
          'badge': 'Jadwal',
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (_) {}

      if (!mounted) return;
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            _isEdit
                ? 'Jadwal $mapel ($_selectedKelas) berhasil diperbarui!'
                : 'Jadwal $mapel ($_selectedKelas) berhasil ditambahkan!',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _bannerError =
            'Gagal menyimpan jadwal. Periksa koneksi internet lalu coba lagi.';
      });
    }
  }

  Widget _buildSaveButton({bool compact = false}) {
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
        onPressed: _isSaving ? null : _handleSave,
        icon: _isSaving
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
          _isEdit ? 'Simpan Perubahan' : 'Simpan Jadwal',
          style: AppTypography.button(
            fontSize: compact ? 13.5 : 14.5,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final bool hasTeachers = widget.teachers.isNotEmpty;
    final String previewKelas =
        widget.availableClasses.contains(_selectedKelas)
            ? _selectedKelas
            : widget.availableClasses.first;
    final String previewTime =
        '${_formatHHmm(_jamMulai)} – ${_formatHHmm(_jamSelesai)} WITA';

    final Widget classSelector = GroupedClassSelectorField(
      classes: widget.availableClasses,
      selectedClass: previewKelas,
      labelText: 'Kelas',
      hintText: 'Pilih kelas',
      enabled: !_isSaving,
      fillColor: const Color(0xFFF8FAFC),
      borderRadius: 12,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      validator: (value) => (value == null || value.trim().isEmpty)
          ? 'Pilih kelas terlebih dahulu'
          : null,
      onChanged: (value) {
        setState(() {
          _selectedKelas = value;
          final String nextAutoRoom = _defaultRoomFromClass(value);
          if (_ruangCtrl.text.trim().isEmpty ||
              _ruangCtrl.text.trim() == _lastAutoRoom) {
            _ruangCtrl.text = nextAutoRoom;
          }
          _lastAutoRoom = nextAutoRoom;
          _bannerError = null;
        });
      },
    );

    final Widget daySelector = DropdownButtonFormField<String>(
      initialValue: _selectedHari,
      isExpanded: true,
      decoration: _inputDecoration(
        label: 'Hari',
        icon: Icons.today_outlined,
      ),
      items: _daftarHari
          .map(
            (hari) => DropdownMenuItem<String>(value: hari, child: Text(hari)),
          )
          .toList(),
      validator: (value) => (value == null || value.trim().isEmpty)
          ? 'Pilih hari terlebih dahulu'
          : null,
      onChanged: _isSaving
          ? null
          : (value) {
              if (value != null) {
                setState(() {
                  _selectedHari = value;
                  _bannerError = null;
                });
              }
            },
    );

    final Widget subjectSelector = Builder(
      builder: (context) {
        final List<String> allSubjects =
            List<String>.from(widget.availableSubjects);
        if (_selectedMapel != null &&
            _selectedMapel!.isNotEmpty &&
            !allSubjects.contains(_selectedMapel)) {
          allSubjects.insert(0, _selectedMapel!);
        }
        return DropdownButtonFormField<String>(
          key: ValueKey<String>('mapel_${_selectedMapel ?? ''}'),
          initialValue:
              allSubjects.contains(_selectedMapel) ? _selectedMapel : null,
          isExpanded: true,
          hint: const Text(
            'Pilih mata pelajaran',
            style: TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
          ),
          decoration: _inputDecoration(
            label: 'Mata Pelajaran',
            icon: Icons.menu_book_outlined,
          ),
          items: allSubjects
              .map(
                (mapel) => DropdownMenuItem<String>(
                  value: mapel,
                  child: Text(mapel, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          validator: (value) => (value == null || value.trim().isEmpty)
              ? 'Pilih mata pelajaran terlebih dahulu'
              : null,
          onChanged: _isSaving
              ? null
              : (value) {
                  setState(() {
                    _selectedMapel = value;
                    if ((value ?? '').toLowerCase().contains('informatika') &&
                        (_ruangCtrl.text.trim().isEmpty ||
                            _ruangCtrl.text.trim() == _lastAutoRoom)) {
                      _ruangCtrl.text = 'Lab Komputer';
                    }
                    _bannerError = null;
                  });
                },
        );
      },
    );

    final Widget teacherSelector = hasTeachers
        ? Builder(
            builder: (context) {
              final _TeacherOption? currentTeacher = _selectedTeacher;
              final bool currentMatches = currentTeacher != null &&
                  _teacherMatchesSubject(currentTeacher, _selectedMapel);

              return Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _isSaving
                      ? null
                      : () => _openTeacherPickerSheet(
                            _sortedTeachersForSubject(_selectedMapel),
                          ),
                  child: InputDecorator(
                    decoration: _inputDecoration(
                      label: 'Guru Pengampu (Opsional)',
                      icon: Icons.co_present_outlined,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: currentTeacher == null
                              ? Text(
                                  'Belum ditetapkan',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.body(
                                    fontSize: 13.5,
                                    color: AppTypography.inkMuted,
                                  ),
                                )
                              : Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        currentTeacher.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.body(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: _navyDark,
                                        ),
                                      ),
                                    ),
                                    if (currentMatches) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        'Sesuai bidang',
                                        style: AppTypography.subtitle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF0F766E),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: AppTypography.inkMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          )
        : Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: const Text(
              'Belum ada akun Guru aktif di sistem. Jadwal dapat disimpan terlebih dahulu dengan status Guru belum ditetapkan.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF475569),
                fontWeight: FontWeight.w500,
              ),
            ),
          );

    final Widget formCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 26 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                size: 19,
                color: _navyDark,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Rincian Jadwal Pelajaran',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionTitle(
                    fontSize: isDesktop ? 16 : 14.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          VeloraFormFieldRow(left: classSelector, right: daySelector),
          const SizedBox(height: 16),
          VeloraFormFieldRow(left: subjectSelector, right: teacherSelector),
          const SizedBox(height: 18),
          Text(
            'Jam Pelajaran (WITA)',
            style: AppTypography.subtitle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildTimePickerBox(
                  label: 'Jam Mulai',
                  timeText: _formatHHmm(_jamMulai),
                  hasError: _timeError != null,
                  onTap: _isSaving ? null : () => _pickTime(isStart: true),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildTimePickerBox(
                  label: 'Jam Selesai',
                  timeText: _formatHHmm(_jamSelesai),
                  hasError: _timeError != null,
                  onTap: _isSaving ? null : () => _pickTime(isStart: false),
                ),
              ),
            ],
          ),
          if (_timeError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 6),
              child: Text(
                _timeError!,
                style: const TextStyle(
                  color: _dangerRed,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _ruangCtrl,
            enabled: !_isSaving,
            decoration: _inputDecoration(
              label: 'Ruangan',
              hint: 'Masukkan nama ruangan',
              icon: Icons.meeting_room_outlined,
            ),
            validator: (value) {
              if ((value ?? '').trim().isEmpty) {
                return 'Ruang kelas wajib diisi';
              }
              return null;
            },
            onChanged: (_) {
              setState(() {
                if (_bannerError != null) _bannerError = null;
              });
            },
          ),
          if (isDesktop)
            VeloraFormActionFooter(
              helperNote:
                  'Sistem otomatis memeriksa bentrok jam kelas dan guru pengampu.',
              onCancel: _isSaving ? null : () => Navigator.of(context).pop(),
              primaryAction: _buildSaveButton(),
            ),
        ],
      ),
    );

    Widget previewRow(String k, String v) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 96,
              child: Text(
                k,
                style: AppTypography.supporting(
                  fontSize: 12.5,
                  color: AppTypography.inkMuted,
                ),
              ),
            ),
            Expanded(
              child: Text(
                v,
                textAlign: TextAlign.right,
                maxLines: 1,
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

    final Widget previewPanel = Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('RINGKASAN SESI JADWAL', style: AppTypography.groupLabel()),
          const SizedBox(height: 14),
          Text(
            _selectedMapel?.isNotEmpty == true
                ? _selectedMapel!
                : 'Mata Pelajaran Belum Dipilih',
            style: AppTypography.sectionTitle(
              fontSize: 17,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$previewKelas • $_selectedHari',
            style: AppTypography.subtitle(
              fontSize: 13,
              color: AppTypography.inkSecondary,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 8),
          previewRow('Waktu', previewTime),
          previewRow(
            'Guru',
            _selectedTeacher?.name ?? 'Belum ditetapkan',
          ),
          previewRow(
            'Ruangan',
            _ruangCtrl.text.trim().isNotEmpty ? _ruangCtrl.text.trim() : '-',
          ),
        ],
      ),
    );

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: _isEdit ? 'Edit Jadwal Pelajaran' : 'Tambah Jadwal Pelajaran',
        subtitle: 'SMA Negeri 2 Tondano • Senin–Jumat',
        backEnabled: !_isSaving,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: isDesktop ? 24 : 16,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_bannerError != null) ...[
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
                            _bannerError!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _dangerRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(flex: 8, child: formCard),
                      const SizedBox(width: 24),
                      Expanded(flex: 4, child: previewPanel),
                    ],
                  )
                else
                  formCard,
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: isDesktop
          ? null
          : VeloraFormBottomBar(
              child: SizedBox(
                width: double.infinity,
                child: _buildSaveButton(),
              ),
            ),
      ),
    );
  }

  Widget _buildTimePickerBox({
    required String label,
    required String timeText,
    required bool hasError,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: _bgSoft,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasError ? _dangerRed : const Color(0xFFCBD5E1),
              width: hasError ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 18,
                color: _brightBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      timeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _navyDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeacherPickerSheet extends StatefulWidget {
  final List<_TeacherOption> teachers;
  final String selectedTeacherUid;
  final String? targetMapel;
  final bool Function(_TeacherOption, String?) matchesSubject;

  const _TeacherPickerSheet({
    required this.teachers,
    required this.selectedTeacherUid,
    required this.targetMapel,
    required this.matchesSubject,
  });

  @override
  State<_TeacherPickerSheet> createState() => _TeacherPickerSheetState();
}

class _TeacherPickerSheetState extends State<_TeacherPickerSheet> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);

  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocus;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _searchFocus = FocusNode();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String q = _query.trim().toLowerCase();
    final List<_TeacherOption> filtered = q.isEmpty
        ? widget.teachers
        : widget.teachers.where((t) {
            return t.name.toLowerCase().contains(q) ||
                t.mapelInfo.toLowerCase().contains(q);
          }).toList();

    return ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.78,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const VeloraModalDragHandle(
                mobileMargin: EdgeInsets.only(top: 10, bottom: 6),
                desktopTopSpacing: 10,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pilih Guru Pengampu',
                            style: AppTypography.sectionTitle(
                              fontSize: 16,
                              color: _navyDark,
                            ),
                          ),
                          if ((widget.targetMapel ?? '').trim().isNotEmpty)
                            Text(
                              'Guru bidang ${widget.targetMapel} diurutkan teratas',
                              style: AppTypography.supporting(fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  textInputAction: TextInputAction.search,
                  onChanged: (String val) => setState(() => _query = val),
                  onSubmitted: (_) => _searchFocus.unfocus(),
                  style: AppTypography.body(fontSize: 13.5, color: _navyDark),
                  decoration: InputDecoration(
                    hintText: 'Cari nama guru atau bidang utama...',
                    hintStyle: AppTypography.supporting(
                      fontSize: 12.5,
                      color: AppTypography.inkHint,
                    ),
                    prefixIcon: IconButton(
                      tooltip: 'Fokus pencarian',
                      onPressed: () => _searchFocus.requestFocus(),
                      icon: const Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppTypography.inkMuted,
                            ),
                          )
                        : null,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: _brightBlue,
                        width: 1.3,
                      ),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              Flexible(
                child: filtered.isEmpty && q.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.search_off_rounded,
                              size: 36,
                              color: AppTypography.inkHint,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Tidak ada guru yang cocok dengan "$q"',
                              textAlign: TextAlign.center,
                              style: AppTypography.supporting(fontSize: 13),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                              child: const Text('Reset Pencarian'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: filtered.length + (q.isEmpty ? 1 : 0),
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          thickness: 0.7,
                          color: Color(0xFFF1F5F9),
                        ),
                        itemBuilder: (context, index) {
                          if (q.isEmpty && index == 0) {
                            final bool isSelected =
                                widget.selectedTeacherUid.isEmpty;
                            return ListTile(
                              dense: true,
                              onTap: () => Navigator.of(context).pop(''),
                              title: Text(
                                'Belum ditetapkan',
                                style: AppTypography.body(
                                  fontSize: 13.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                              trailing: isSelected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 19,
                                      color: _brightBlue,
                                    )
                                  : null,
                            );
                          }
                          final _TeacherOption guru =
                              filtered[q.isEmpty ? index - 1 : index];
                          final bool isSelected =
                              guru.uid == widget.selectedTeacherUid;
                          final bool matches = widget.matchesSubject(
                            guru,
                            widget.targetMapel,
                          );
                          return ListTile(
                            dense: true,
                            onTap: () => Navigator.of(context).pop(guru.uid),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    guru.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body(
                                      fontSize: 13.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: _navyDark,
                                    ),
                                  ),
                                ),
                                if (matches) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF0FDFA),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: const Color(0xFF99F6E4),
                                      ),
                                    ),
                                    child: Text(
                                      'Sesuai bidang',
                                      style: AppTypography.subtitle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF0F766E),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: (!matches && guru.mapelInfo.isNotEmpty)
                                ? Text(
                                    guru.mapelInfo,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.supporting(
                                      fontSize: 11.5,
                                    ),
                                  )
                                : null,
                            trailing: isSelected
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 19,
                                    color: _brightBlue,
                                  )
                                : null,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
