import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/schedule_import_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class _WaliKelasOption {
  final String uid;
  final String name;
  final String mapelInfo;

  const _WaliKelasOption({
    required this.uid,
    required this.name,
    required this.mapelInfo,
  });
}

class AdminClassesScreen extends StatefulWidget {
  const AdminClassesScreen({super.key});

  @override
  State<AdminClassesScreen> createState() => _AdminClassesScreenState();
}

class _AdminClassesScreenState extends State<AdminClassesScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  String _selectedTingkatFilter = 'Semua';
  static const List<String> _filterOptions = <String>[
    'Semua',
    'Kelas X',
    'Kelas XI',
    'Kelas XII',
  ];

  @override
  void initState() {
    super.initState();
    ScheduleImportService.runOfficialScheduleMigrationV4();
    ClassService.bootstrapFromActiveUsersIfEmpty();
  }

  bool _matchesTingkatFilter(SchoolClass item) {
    if (_selectedTingkatFilter == 'Semua') return true;
    final String expected =
        _selectedTingkatFilter.replaceFirst('Kelas ', '').trim().toUpperCase();
    return item.tingkat.toUpperCase() == expected;
  }

  void _openClassFormDialog({
    SchoolClass? editingClass,
    required List<SchoolClass> existingClasses,
    required List<_WaliKelasOption> activeTeachers,
  }) {
    Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _ClassFormPage(
          editingClass: editingClass,
          existingClasses: existingClasses,
          activeTeachers: activeTeachers,
        ),
      ),
    );
  }

  Future<void> _showCannotDeleteDialog({
    required String className,
    required int studentCount,
    required int scheduleCount,
  }) async {
    final List<String> reasons = <String>[];
    if (studentCount > 0) {
      reasons.add('$studentCount siswa');
    }
    if (scheduleCount > 0) {
      reasons.add('$scheduleCount jadwal aktif');
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFFF59E0B),
              size: 24,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Kelas Tidak Dapat Dihapus',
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
          '$className tidak dapat dihapus karena masih digunakan oleh ${reasons.join(' dan ')}. Pindahkan siswa atau hapus jadwal terkait terlebih dahulu.',
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF334155),
            height: 1.45,
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _navyDark,
              foregroundColor: Colors.white,
              minimumSize: const Size(96, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(
              'Mengerti',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDeleteClass(SchoolClass schoolClass) async {
    try {
      final ({int activeStudentCount, int scheduleCount}) linked =
          await ClassService.countLinkedReferences(schoolClass.nama);
      if (!mounted) return;

      if (linked.activeStudentCount > 0 || linked.scheduleCount > 0) {
        await _showCannotDeleteDialog(
          className: schoolClass.nama,
          studentCount: linked.activeStudentCount,
          scheduleCount: linked.scheduleCount,
        );
        return;
      }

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
                  'Hapus Kelas',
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
            'Hapus ${schoolClass.nama} dari daftar kelas SMA Negeri 2 Tondano?',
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
                backgroundColor: _dangerRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(96, 40),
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

      if (confirmed != true || !mounted) return;

      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';
      final ClassSafeDeleteResult deleteResult =
          await ClassService.deleteClassSafely(
        schoolClass: schoolClass,
        actorName: actorName,
      );

      if (!mounted) return;
      if (!deleteResult.deleted) {
        await _showCannotDeleteDialog(
          className: schoolClass.nama,
          studentCount: deleteResult.studentCount,
          scheduleCount: deleteResult.scheduleCount,
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text('${schoolClass.nama} berhasil dihapus.'),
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
            'Gagal menghapus kelas. Periksa koneksi internet Anda.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SchoolClass>>(
      stream: ClassService.streamClasses(),
      builder: (context, classesSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('users').snapshots(),
          builder: (context, usersSnapshot) {
            final List<SchoolClass> allClasses =
                classesSnapshot.data ?? const <SchoolClass>[];
            final List<QueryDocumentSnapshot<Map<String, dynamic>>> userDocs =
                usersSnapshot.data?.docs ?? const [];

            final Map<String, int> activeStudentsByClass = <String, int>{};
            final List<_WaliKelasOption> activeTeachers = <_WaliKelasOption>[];

            for (final doc in userDocs) {
              final Map<String, dynamic> data = doc.data();
              final String role =
                  (data['role'] ?? '').toString().toLowerCase().trim();
              final String status =
                  (data['status_akun'] ?? data['status'] ?? 'Aktif')
                      .toString()
                      .toLowerCase()
                      .trim();
              if (status == 'nonaktif' || status == 'lulus') continue;

              if (role == 'siswa') {
                final String normK = ClassService.normalizeClassName(
                  (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                      .toString(),
                );
                if (normK.isNotEmpty) {
                  activeStudentsByClass[normK] =
                      (activeStudentsByClass[normK] ?? 0) + 1;
                }
              } else if (role == 'guru') {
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
                final String mapel =
                    (data['mapel'] ?? data['mata_pelajaran'] ?? '')
                        .toString()
                        .trim();
                activeTeachers.add(
                  _WaliKelasOption(
                    uid: doc.id,
                    name: displayName,
                    mapelInfo: mapel,
                  ),
                );
              }
            }

            activeTeachers.sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );

            final List<SchoolClass> filteredClasses =
                allClasses.where(_matchesTingkatFilter).toList();
            final double hPad = ResponsiveLayout.horizontalPadding(context);
            final bool isWide = !ResponsiveLayout.isMobile(context);

            return Scaffold(
              backgroundColor: _bgSoft,
              appBar: VeloraAdaptivePageHeader(
                title: 'Kelola Kelas',
                subtitle: 'SMA Negeri 2 Tondano • Daftar Rombongan Belajar',
                desktopActions: [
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
                    onPressed: () => _openClassFormDialog(
                      existingClasses: allClasses,
                      activeTeachers: activeTeachers,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Tambah Kelas'),
                  ),
                ],
              ),
              floatingActionButton: isWide
                  ? null
                  : FloatingActionButton.extended(
                      backgroundColor: const Color(0xFF1D6CE0),
                      foregroundColor: Colors.white,
                      elevation: 3,
                      shape: const StadiumBorder(),
                      onPressed: () => _openClassFormDialog(
                        existingClasses: allClasses,
                        activeTeachers: activeTeachers,
                      ),
                      icon: const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 20,
                      ),
                      label: const Text(
                        'Tambah Kelas',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
              body: ResponsivePageContainer(
                type: ResponsivePageWidth.wide,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. FILTER CHIP TINGKAT (Semua, Kelas X, Kelas XI, Kelas XII)
                    Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 10),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _filterOptions.map((option) {
                            final bool isSelected =
                                _selectedTingkatFilter == option;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(option),
                                selected: isSelected,
                                showCheckmark: false,
                                onSelected: (_) => setState(
                                  () => _selectedTingkatFilter = option,
                                ),
                                selectedColor: _navyDark,
                                backgroundColor: Colors.white,
                                labelStyle: TextStyle(
                                  color: isSelected ? Colors.white : _navyDark,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  side: BorderSide(
                                    color: isSelected
                                        ? _navyDark
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),

                    // 2. RINGKASAN JUMLAH KELAS
                    Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _selectedTingkatFilter == 'Semua'
                                  ? 'Semua Kelas Terdaftar'
                                  : 'Daftar $_selectedTingkatFilter',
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
                              '${filteredClasses.length} Kelas',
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

                    // 3. DAFTAR KELAS REAL-TIME
                    Expanded(
                      child: classesSnapshot.connectionState ==
                              ConnectionState.waiting
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: _navyDark,
                              ),
                            )
                          : filteredClasses.isEmpty
                              ? SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    96,
                                  ),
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
                                          Icons.class_outlined,
                                          size: 42,
                                          color: Colors.grey.shade400,
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          _selectedTingkatFilter == 'Semua'
                                              ? 'Belum ada data kelas terdaftar.'
                                              : 'Belum ada data untuk $_selectedTingkatFilter.',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            color: _navyDark,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        const Text(
                                          'Tekan tombol "+ Tambah Kelas" di bawah untuk menambahkan kelas baru.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: Color(0xFF64748B),
                                            height: 1.4,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : ResponsiveLayout.isDesktop(context)
                                  ? SingleChildScrollView(
                                      padding: EdgeInsets.fromLTRB(
                                        hPad,
                                        4,
                                        hPad,
                                        96,
                                      ),
                                      child: DesktopDataTableCard(
                                        columns: const <DesktopTableColumn>[
                                          DesktopTableColumn(
                                            label: 'Nama Kelas',
                                            flex: 22,
                                          ),
                                          DesktopTableColumn(
                                            label: 'Tingkat',
                                            flex: 14,
                                          ),
                                          DesktopTableColumn(
                                            label: 'Siswa Aktif',
                                            flex: 16,
                                          ),
                                          DesktopTableColumn(
                                            label: 'Wali Kelas',
                                            flex: 32,
                                          ),
                                          DesktopTableColumn(
                                            label: 'Aksi',
                                            fixedWidth: 120,
                                            alignment: Alignment.centerRight,
                                          ),
                                        ],
                                        rows: filteredClasses.map((item) {
                                          final String normK =
                                              ClassService.normalizeClassName(
                                            item.nama,
                                          );
                                          final int studentCount =
                                              activeStudentsByClass[normK] ?? 0;
                                          return DesktopTableRowData(
                                            onTap: () => _openClassFormDialog(
                                              editingClass: item,
                                              existingClasses: allClasses,
                                              activeTeachers: activeTeachers,
                                            ),
                                            cells: <Widget>[
                                              Text(
                                                item.nama,
                                                style: AppTypography.dataValue(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color:
                                                      AppTypography.inkHeading,
                                                ),
                                              ),
                                              Text(
                                                'Tingkat ${item.tingkat}',
                                                style: AppTypography.supporting(
                                                  fontSize: 12.5,
                                                  color: AppTypography
                                                      .inkSecondary,
                                                ),
                                              ),
                                              Text(
                                                '$studentCount siswa',
                                                style: AppTypography.dataValue(
                                                  fontSize: 12.5,
                                                  color: _navyDark,
                                                ),
                                              ),
                                              Text(
                                                item.waliKelasNama.isNotEmpty
                                                    ? item.waliKelasNama
                                                    : '— Belum diatur',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.supporting(
                                                  fontSize: 12.5,
                                                  color: item.waliKelasNama
                                                          .isNotEmpty
                                                      ? AppTypography
                                                          .inkSecondary
                                                      : AppTypography.inkMuted,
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
                                                        _openClassFormDialog(
                                                      editingClass: item,
                                                      existingClasses:
                                                          allClasses,
                                                      activeTeachers:
                                                          activeTeachers,
                                                    ),
                                                  ),
                                                  DesktopGhostAction(
                                                    label: 'Hapus',
                                                    color: _dangerRed,
                                                    onPressed: () =>
                                                        _handleDeleteClass(
                                                      item,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          );
                                        }).toList(),
                                      ),
                                    )
                                  : isWide
                                  ? SingleChildScrollView(
                                      padding: EdgeInsets.fromLTRB(
                                        hPad,
                                        0,
                                        hPad,
                                        96,
                                      ),
                                      child: ResponsiveCardGrid(
                                        mobileColumns: 1,
                                        tabletColumns: 2,
                                        desktopColumns: 2,
                                        spacing: 14,
                                        runSpacing: 12,
                                        children: filteredClasses.map((item) {
                                          final String normK =
                                              ClassService.normalizeClassName(
                                            item.nama,
                                          );
                                          final int studentCount =
                                              activeStudentsByClass[normK] ?? 0;
                                          return _buildClassCard(
                                            item: item,
                                            studentCount: studentCount,
                                            allClasses: allClasses,
                                            activeTeachers: activeTeachers,
                                            bottomMargin: 0,
                                          );
                                        }).toList(),
                                      ),
                                    )
                                  : ListView.builder(
                                      padding: EdgeInsets.fromLTRB(
                                        hPad,
                                        0,
                                        hPad,
                                        96,
                                      ),
                                      itemCount: filteredClasses.length,
                                      itemBuilder: (context, index) {
                                        final SchoolClass item =
                                            filteredClasses[index];
                                        final String normK =
                                            ClassService.normalizeClassName(
                                          item.nama,
                                        );
                                        final int studentCount =
                                            activeStudentsByClass[normK] ?? 0;
                                        return _buildClassCard(
                                          item: item,
                                          studentCount: studentCount,
                                          allClasses: allClasses,
                                          activeTeachers: activeTeachers,
                                          bottomMargin: 10,
                                        );
                                      },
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
  }

  Widget _buildClassCard({
    required SchoolClass item,
    required int studentCount,
    required List<SchoolClass> allClasses,
    required List<_WaliKelasOption> activeTeachers,
    double bottomMargin = 10,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: bottomMargin),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                item.tingkat,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: _navyDark,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: _navyDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE1F7EE),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Tingkat ${item.tingkat}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: _greenSuccess,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.groups_outlined,
                      size: 14,
                      color: _brightBlue,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$studentCount Siswa Aktif',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
                if (item.waliKelasNama.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Wali Kelas: ${item.waliKelasNama}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Edit Kelas',
            constraints: const BoxConstraints(
              minWidth: 36,
              minHeight: 36,
            ),
            padding: const EdgeInsets.all(6),
            onPressed: () => _openClassFormDialog(
              editingClass: item,
              existingClasses: allClasses,
              activeTeachers: activeTeachers,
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
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Hapus Kelas',
            constraints: const BoxConstraints(
              minWidth: 36,
              minHeight: 36,
            ),
            padding: const EdgeInsets.all(6),
            onPressed: () => _handleDeleteClass(item),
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
    );
  }
}

class _ClassFormPage extends StatefulWidget {
  final SchoolClass? editingClass;
  final List<SchoolClass> existingClasses;
  final List<_WaliKelasOption> activeTeachers;

  const _ClassFormPage({
    this.editingClass,
    required this.existingClasses,
    required this.activeTeachers,
  });

  @override
  State<_ClassFormPage> createState() => _ClassFormPageState();
}

class _ClassFormPageState extends State<_ClassFormPage> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _rombelCtrl;

  late String _selectedTingkat;
  String? _selectedWaliKelasId;
  bool _isSaving = false;
  String? _bannerError;

  bool get _isEdit => widget.editingClass != null;

  @override
  void initState() {
    super.initState();
    final SchoolClass? editing = widget.editingClass;
    _selectedTingkat = editing != null &&
            ClassService.tingkatOptions.contains(editing.tingkat.toUpperCase())
        ? editing.tingkat.toUpperCase()
        : 'X';
    final String initRombel = editing != null
        ? ClassService.extractRombelCode(editing.nama, _selectedTingkat)
        : '';
    _rombelCtrl = TextEditingController(text: initRombel);

    if (editing != null && editing.waliKelasId.isNotEmpty) {
      final bool teacherExists =
          widget.activeTeachers.any((t) => t.uid == editing.waliKelasId);
      if (teacherExists) {
        _selectedWaliKelasId = editing.waliKelasId;
      }
    }
  }

  @override
  void dispose() {
    _rombelCtrl.dispose();
    super.dispose();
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
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _dangerRed, width: 1.8),
      ),
    );
  }

  Future<void> _handleSave() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final String cleanRombel =
        ClassService.normalizeRombelInput(_selectedTingkat, _rombelCtrl.text);
    final String formattedName =
        ClassService.formatClassName(_selectedTingkat, cleanRombel);
    if (formattedName.isEmpty) {
      setState(() {
        _bannerError =
            'Kode rombel kelas wajib diisi untuk Tingkat $_selectedTingkat (contoh: A, B, C).';
      });
      return;
    }

    final String lowerCheck = formattedName.toLowerCase();
    if (lowerCheck.contains('ipa') || lowerCheck.contains('ips')) {
      setState(() {
        _bannerError =
            'Gunakan penamaan Kurikulum Merdeka tanpa label IPA/IPS.';
      });
      return;
    }

    final String normCandidate = ClassService.normalizeClassName(formattedName);
    final bool isDuplicateLocal = widget.existingClasses.any((c) {
      if (_isEdit && c.id == widget.editingClass!.id) return false;
      return ClassService.normalizeClassName(c.nama) == normCandidate;
    });
    if (isDuplicateLocal) {
      setState(() {
        _bannerError = '$formattedName sudah terdaftar di sistem.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _bannerError = null;
    });

    try {
      String waliId = '';
      String waliNama = '';
      if (_selectedWaliKelasId != null && _selectedWaliKelasId!.isNotEmpty) {
        for (final t in widget.activeTeachers) {
          if (t.uid == _selectedWaliKelasId) {
            waliId = t.uid;
            waliNama = t.name;
            break;
          }
        }
      }

      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';
      String successMessage;

      if (_isEdit) {
        final ClassCascadeUpdateResult cascadeResult =
            await ClassService.updateClassWithCascade(
          docId: widget.editingClass!.id,
          oldName: widget.editingClass!.nama,
          newName: formattedName,
          newTingkat: _selectedTingkat,
          waliKelasId: waliId,
          waliKelasNama: waliNama,
          actorName: actorName,
        );
        successMessage = cascadeResult.nameChanged
            ? 'Kelas berhasil diperbarui menjadi $formattedName. ${cascadeResult.updatedSchedules} jadwal dan ${cascadeResult.updatedStudents} data siswa terkait telah disinkronkan.'
            : '$formattedName berhasil diperbarui.';
      } else {
        final bool isDuplicateRemote =
            await ClassService.isClassNameDuplicate(formattedName);
        if (isDuplicateRemote) {
          if (!mounted) return;
          setState(() {
            _isSaving = false;
            _bannerError = '$formattedName sudah terdaftar di sistem.';
          });
          return;
        }

        final FirebaseFirestore db = FirebaseFirestore.instance;
        final String docId =
            'kelas_${normCandidate.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
        await db.collection('classes').doc(docId).set({
          'nama': formattedName,
          'tingkat': _selectedTingkat,
          'waliKelasId': waliId,
          'waliKelasNama': waliNama,
          'createdAt': FieldValue.serverTimestamp(),
        });

        if (waliId.isNotEmpty) {
          await ClassService.assignTeacherWaliKelas(
            targetUid: waliId,
            targetTeacherName: waliNama,
            rawWaliKelas: formattedName,
          );
        }

        try {
          await db.collection('audit_logs').add({
            'action': 'Menambahkan kelas $formattedName',
            'actor_name': actorName,
            'actor_role': 'Administrator',
            'kelas': formattedName,
            'category': 'Kelola Data',
            'badge': 'Kelas',
            'timestamp': FieldValue.serverTimestamp(),
          });
        } catch (_) {}

        successMessage = '$formattedName berhasil ditambahkan.';
      }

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
          content: Text(successMessage),
        ),
      );
    } on StateError catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _bannerError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _bannerError =
            'Gagal menyimpan data kelas. Periksa koneksi internet Anda.';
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
          _isEdit ? 'Simpan Perubahan' : 'Simpan Kelas',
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
    final String previewName =
        ClassService.formatClassName(_selectedTingkat, _rombelCtrl.text);
    final String previewWali = widget.activeTeachers
        .where((t) => t.uid == _selectedWaliKelasId)
        .map((t) => t.name)
        .firstOrNull ?? 'Belum diatur';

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
              const Icon(Icons.class_rounded, size: 19, color: _navyDark),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Informasi Kelas',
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
          VeloraFormFieldRow(
            left: DropdownButtonFormField<String>(
              initialValue: ClassService.tingkatOptions
                      .contains(_selectedTingkat)
                  ? _selectedTingkat
                  : ClassService.tingkatOptions.first,
              isExpanded: true,
              decoration: _inputDecoration(
                label: 'Tingkat',
                icon: Icons.layers_outlined,
              ),
              items: ClassService.tingkatOptions
                  .map(
                    (t) => DropdownMenuItem<String>(
                      value: t,
                      child: Text('Kelas $t'),
                    ),
                  )
                  .toList(),
              onChanged: _isSaving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() {
                          _selectedTingkat = value;
                          _bannerError = null;
                        });
                      }
                    },
            ),
            right: TextFormField(
              controller: _rombelCtrl,
              enabled: !_isSaving,
              textCapitalization: TextCapitalization.characters,
              decoration: _inputDecoration(
                label: _selectedTingkat == 'X'
                    ? 'Kode Rombel (Opsional untuk Kelas X)'
                    : 'Kode Rombel',
                hint: _selectedTingkat == 'X'
                    ? 'Kosongkan untuk Kelas X (1 Rombel)'
                    : 'Masukkan kode rombel (A, B, C, atau 1)',
                icon: Icons.tag_rounded,
              ),
              validator: (value) {
                final String text = (value ?? '').trim();
                if (text.isEmpty) {
                  if (_selectedTingkat != 'X') {
                    return 'Kode rombel wajib diisi (contoh: A, B, C)';
                  }
                } else if (!RegExp(r'^[A-Za-z0-9\-\s]+$').hasMatch(text)) {
                  return 'Gunakan huruf atau angka saja';
                }
                final String rombelClean = ClassService.normalizeRombelInput(
                  _selectedTingkat,
                  text,
                );
                final String candidate = ClassService.formatClassName(
                  _selectedTingkat,
                  rombelClean,
                );
                if (candidate.isEmpty) {
                  return 'Kode rombel wajib diisi (contoh: A, B, C)';
                }
                final String normCandidate =
                    ClassService.normalizeClassName(candidate);
                final bool duplicate = widget.existingClasses.any((c) {
                  if (_isEdit && c.id == widget.editingClass!.id) {
                    return false;
                  }
                  return ClassService.normalizeClassName(c.nama) ==
                      normCandidate;
                });
                if (duplicate) {
                  return '$candidate sudah terdaftar di sistem';
                }
                return null;
              },
              onChanged: (_) => setState(() => _bannerError = null),
            ),
          ),
          if (!isDesktop && previewName.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 15,
                    color: Color(0xFF1769D2),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Format tersimpan: $previewName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1769D2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_isEdit) ...[
            const SizedBox(height: 10),
            const Text(
              'Mengubah nama kelas akan otomatis menyinkronkan seluruh jadwal pelajaran dan data siswa terkait.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: (_selectedWaliKelasId != null &&
                    widget.activeTeachers.any(
                      (t) => t.uid == _selectedWaliKelasId,
                    ))
                ? _selectedWaliKelasId
                : '',
            isExpanded: true,
            decoration: _inputDecoration(
              label: 'Wali Kelas (Opsional)',
              icon: Icons.co_present_outlined,
            ),
            items: [
              const DropdownMenuItem<String>(
                value: '',
                child: Text(
                  'Belum diatur',
                  style: TextStyle(color: Color(0xFF64748B)),
                ),
              ),
              ...widget.activeTeachers.map(
                (t) => DropdownMenuItem<String>(
                  value: t.uid,
                  child: Text(
                    t.mapelInfo.isNotEmpty
                        ? '${t.name} (${t.mapelInfo})'
                        : t.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: _isSaving
                ? null
                : (value) {
                    setState(() {
                      _selectedWaliKelasId =
                          (value == null || value.isEmpty) ? null : value;
                      _bannerError = null;
                    });
                  },
          ),
          if (isDesktop)
            VeloraFormActionFooter(
              helperNote:
                  'Format standar rombel SMA Negeri 2 Tondano diterapkan otomatis.',
              onCancel: _isSaving ? null : () => Navigator.of(context).pop(),
              primaryAction: _buildSaveButton(),
            ),
        ],
      ),
    );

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
          Text('PRATINJAU KELAS', style: AppTypography.groupLabel()),
          const SizedBox(height: 14),
          Text(
            previewName.isNotEmpty ? previewName : 'Kelas Baru',
            style: AppTypography.pageTitle(
              fontSize: 22,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tingkat $_selectedTingkat • SMA Negeri 2 Tondano',
            style: AppTypography.supporting(
              fontSize: 13,
              color: AppTypography.inkMuted,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Text(
                'Wali Kelas',
                style: AppTypography.supporting(
                  fontSize: 12.5,
                  color: AppTypography.inkMuted,
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  previewWali,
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
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Text(
              'Struktur resmi meliputi Kelas X (1 rombel), XI-A s.d. XI-C, dan XII-A s.d. XII-C.',
              style: AppTypography.supporting(
                fontSize: 12,
                color: AppTypography.inkSecondary,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: _isEdit ? 'Edit Kelas' : 'Tambah Kelas',
        subtitle: 'SMA Negeri 2 Tondano',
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
}
