import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/class_service.dart';
import '../../widgets/common/class_level_filter.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import 'admin_bulk_import_screen.dart';
import 'admin_user_form_sheet.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _usersStream;

  String _searchQuery = '';
  String _selectedRole = 'Semua'; // 'Semua' | 'Siswa' | 'Guru' | 'Admin'
  String _selectedAccountStatus = 'Semua'; // 'Semua' | 'Aktif' | 'Nonaktif'
  ClassLevelFilter _selectedStudentLevel = ClassLevelFilter.all;
  bool _isBulkDeleting = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _usersStream = FirebaseFirestore.instance.collection('users').snapshots();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _selectedRole != 'Semua' ||
      _selectedAccountStatus != 'Semua' ||
      (_selectedRole == 'Siswa' &&
          _selectedStudentLevel != ClassLevelFilter.all);

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  void _resetAllFilters() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchQuery = '';
      _selectedRole = 'Semua';
      _selectedAccountStatus = 'Semua';
      _selectedStudentLevel = ClassLevelFilter.all;
    });
  }

  void _selectRole(String role) {
    setState(() {
      _selectedRole = role;
      if (role != 'Siswa') {
        _selectedStudentLevel = ClassLevelFilter.all;
      }
    });
  }

  String _normalizeRole(Map<String, dynamic> data) {
    final String rawRole =
        (data['role'] ?? '').toString().toLowerCase().trim();
    if (rawRole == 'operator') return 'admin';
    if (rawRole == 'kepsek' || rawRole == 'wakasek') return 'pimpinan';
    if (rawRole == 'siswa' ||
        rawRole == 'guru' ||
        rawRole == 'admin' ||
        rawRole == 'ortu') {
      return rawRole;
    }
    return rawRole;
  }

  String _extractAccountStatusLower(Map<String, dynamic> data) {
    final String akad =
        (data['status_akademik'] ?? '').toString().toLowerCase().trim();
    if (akad == 'lulus') return 'lulus';
    final String raw = (data['status_akun'] ?? data['status'] ?? 'Aktif')
        .toString()
        .toLowerCase()
        .trim();
    if (raw == 'non-aktif' || raw == 'tidak aktif') return 'nonaktif';
    return raw.isEmpty ? 'aktif' : raw;
  }

  String _extractSubjectsSearchBlob(Map<String, dynamic> data) {
    final List<String> parts = <String>[];

    void addRaw(dynamic value) {
      if (value == null) return;
      if (value is Iterable) {
        for (final dynamic item in value) {
          final String text = (item ?? '').toString().trim();
          if (text.isNotEmpty && text != '-') {
            parts.add(text);
          }
        }
      } else {
        final String text = value.toString().trim();
        if (text.isNotEmpty && text != '-') {
          parts.add(text);
        }
      }
    }

    addRaw(data['mata_pelajaran']);
    addRaw(data['mapel']);
    addRaw(data['mapel_ampu']);
    return parts.join(' ').toLowerCase();
  }

  bool _matchesSearchQuery(Map<String, dynamic> data, String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;

    final List<String> searchableFields = <String>[
      (data['nama_lengkap'] ?? '').toString(),
      (data['nama'] ?? '').toString(),
      (data['name'] ?? '').toString(),
      (data['nisn_nip'] ?? '').toString(),
      (data['nis_nip'] ?? '').toString(),
      (data['nisn'] ?? '').toString(),
      (data['nis'] ?? '').toString(),
      (data['nip'] ?? '').toString(),
      (data['email'] ?? '').toString(),
      (data['kelas'] ?? '').toString(),
      (data['className'] ?? '').toString(),
      (data['class'] ?? '').toString(),
      (data['wali_kelas'] ?? '').toString(),
      (data['waliKelas'] ?? '').toString(),
      _extractSubjectsSearchBlob(data),
    ];

    for (final String field in searchableFields) {
      if (field.toLowerCase().contains(normalizedQuery)) {
        return true;
      }
    }
    return false;
  }

  Future<void> _confirmDeleteAllNonaktif(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> nonaktifDocs,
  ) async {
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> deletableDocs =
        nonaktifDocs.where((d) => d.id != currentUid).toList();
    if (deletableDocs.isEmpty || _isBulkDeleting) return;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            const Icon(
              Icons.delete_sweep_rounded,
              color: _dangerRed,
              size: 24,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Hapus Semua Nonaktif',
                style: AppTypography.sectionTitle(
                  fontSize: 16,
                  color: _navyPrimary,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Hapus permanen ${deletableDocs.length} akun berstatus Nonaktif? Seluruh data akun dan perangkat tertaut akan dihapus dari sistem.',
          style: AppTypography.body(
            fontSize: 13,
            color: AppTypography.inkSecondary,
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
              minimumSize: const Size(110, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Hapus Semua',
              style: AppTypography.button(fontSize: 13.5, color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isBulkDeleting = true);
    int deletedCount = 0;

    try {
      for (final doc in deletableDocs) {
        await AdminUserFormSheet.deleteUserDocAndLinkedDevices(doc.id);
        deletedCount++;
      }

      if (deletedCount > 0) {
        final String actorName =
            FirebaseAuth.instance.currentUser?.email?.split('@').first ??
                'Admin';
        try {
          await FirebaseFirestore.instance.collection('audit_logs').add({
            'action':
                'Menghapus akun pengguna ($deletedCount akun berstatus Nonaktif)',
            'actor_name': actorName,
            'category': 'Kelola Data',
            'badge': 'Hapus',
            'timestamp': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _isBulkDeleting = false;
        if (_selectedAccountStatus == 'Nonaktif') {
          _selectedAccountStatus = 'Semua';
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text('$deletedCount akun Nonaktif berhasil dihapus'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBulkDeleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Sebagian atau seluruh akun gagal dihapus. Periksa koneksi internet Anda.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final String currentAdminUid =
        FirebaseAuth.instance.currentUser?.uid ?? '';

    final bool isDesktopViewport = ResponsiveLayout.isDesktop(context);

    return Scaffold(
      backgroundColor:
          isDesktopViewport ? const Color(0xFFF1F5F9) : _bgSoft,
      floatingActionButton: isDesktopViewport
          ? null
          : FloatingActionButton.extended(
              onPressed: () => AdminUserFormSheet.showAddOptions(context),
              backgroundColor: const Color(0xFF1D6CE0),
              foregroundColor: Colors.white,
              elevation: 3,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
              label: Text(
                'Tambah',
                style: AppTypography.button(fontSize: 14, color: Colors.white),
              ),
            ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _usersStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: _navyPrimary),
            );
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return Center(
              child: Text('Terjadi kesalahan: ${snapshot.error}'),
            );
          }

          final List<QueryDocumentSnapshot<Map<String, dynamic>>> allDocs =
              snapshot.data?.docs ??
                  const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

          // Hitungan pada 4 kartu ringkasan selalu dihitung dari seluruh pengguna (sebelum filter)
          int countSiswa = 0;
          int countGuru = 0;
          int countAdmin = 0;
          int countOrtu = 0;
          int countPimpinan = 0;
          final List<QueryDocumentSnapshot<Map<String, dynamic>>> nonaktifDocs =
              <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          final List<String> studentClassSamples = <String>[];
          final Map<ClassLevelFilter, int> studentLevelCounts =
              <ClassLevelFilter, int>{
            ClassLevelFilter.all: 0,
            ClassLevelFilter.x: 0,
            ClassLevelFilter.xi: 0,
            ClassLevelFilter.xii: 0,
          };

          for (final doc in allDocs) {
            final Map<String, dynamic> data = doc.data();
            final String role = _normalizeRole(data);
            final String statusLower = _extractAccountStatusLower(data);

            if (role == 'siswa') {
              countSiswa++;
              final String rawClass =
                  (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                      .toString()
                      .trim();
              if (rawClass.isNotEmpty && rawClass != '-') {
                studentClassSamples.add(rawClass);
              }
              studentLevelCounts[ClassLevelFilter.all] =
                  (studentLevelCounts[ClassLevelFilter.all] ?? 0) + 1;
              final ClassLevelFilter? parsedLevel =
                  ClassLevelFilterHelper.parseLevel(rawClass);
              if (parsedLevel != null) {
                studentLevelCounts[parsedLevel] =
                    (studentLevelCounts[parsedLevel] ?? 0) + 1;
              }
            } else if (role == 'guru') {
              countGuru++;
            } else if (role == 'admin') {
              countAdmin++;
            } else if (role == 'ortu') {
              countOrtu++;
            } else if (role == 'pimpinan') {
              countPimpinan++;
            }

            final bool matchesRoleForBulk = _selectedRole == 'Semua' ||
                role == _selectedRole.toLowerCase();
            if (statusLower == 'nonaktif' &&
                doc.id != currentAdminUid &&
                matchesRoleForBulk) {
              nonaktifDocs.add(doc);
            }
          }

          final int countTotal = allDocs.length;
          final int countNonaktif = nonaktifDocs.length;

          // Pipeline filter tunggal berbasis logika AND: Role + Status Akun + Tingkat (Siswa) + Search Query
          final String normalizedQuery = _searchQuery.trim().toLowerCase();
          final ClassLevelFilter effectiveStudentLevel =
              _selectedRole == 'Siswa' &&
                      _selectedStudentLevel != ClassLevelFilter.all &&
                      (studentLevelCounts[_selectedStudentLevel] ?? 0) > 0
                  ? _selectedStudentLevel
                  : ClassLevelFilter.all;

          final List<QueryDocumentSnapshot<Map<String, dynamic>>> filteredDocs =
              allDocs.where((doc) {
            final Map<String, dynamic> data = doc.data();
            final String role = _normalizeRole(data);
            final String statusLower = _extractAccountStatusLower(data);

            // 1. Filter Peran
            final bool matchesRole = _selectedRole == 'Semua' ||
                role == _selectedRole.toLowerCase();
            if (!matchesRole) return false;

            // 2. Filter Status Akun (Semua | Aktif | Nonaktif | Lulus)
            if (_selectedAccountStatus == 'Aktif' &&
                (statusLower == 'nonaktif' || statusLower == 'lulus')) {
              return false;
            }
            if (_selectedAccountStatus == 'Nonaktif' &&
                statusLower != 'nonaktif') {
              return false;
            }
            if (_selectedAccountStatus == 'Lulus' && statusLower != 'lulus') {
              return false;
            }

            // 3. Filter Kontekstual Tingkat Kelas (khusus peran Siswa)
            if (_selectedRole == 'Siswa' &&
                effectiveStudentLevel != ClassLevelFilter.all) {
              final String rawClass =
                  (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                      .toString()
                      .trim();
              if (!ClassLevelFilterHelper.matchesLevel(
                rawClass,
                effectiveStudentLevel,
              )) {
                return false;
              }
            }

            // 4. Pencarian real-time multi-field (case-insensitive)
            return _matchesSearchQuery(data, normalizedQuery);
          }).toList();

          // Urutkan hasil secara alfabetis berdasarkan nama agar mudah dipindai
          filteredDocs.sort((a, b) {
            final String nameA =
                (a.data()['nama_lengkap'] ?? a.data()['nama'] ?? '')
                    .toString()
                    .trim()
                    .toLowerCase();
            final String nameB =
                (b.data()['nama_lengkap'] ?? b.data()['nama'] ?? '')
                    .toString()
                    .trim()
                    .toLowerCase();
            return nameA.compareTo(nameB);
          });

          final int rolePoolTotal = _selectedRole == 'Siswa'
              ? countSiswa
              : _selectedRole == 'Guru'
                  ? countGuru
                  : _selectedRole == 'Admin'
                      ? countAdmin
                      : _selectedRole == 'Ortu'
                          ? countOrtu
                          : _selectedRole == 'Pimpinan'
                              ? countPimpinan
                              : countTotal;
          final String rolePoolNoun = _selectedRole == 'Semua'
              ? 'pengguna'
              : _selectedRole.toLowerCase();
          final bool showStudentLevelFilter = _selectedRole == 'Siswa' &&
              ClassLevelFilterHelper.availableLevels(studentClassSamples)
                      .length >
                  1;

          final bool isDesktop = ResponsiveLayout.isDesktop(context);
          final double hPad = ResponsiveLayout.horizontalPadding(context);

          if (isDesktop) {
            return ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              maxWidthOverride: 1180,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. 4 Kartu KPI Desktop Rata Kiri
                    Row(
                      children: [
                        Expanded(
                          child: DesktopKpiCard(
                            label: 'Total Pengguna',
                            value: '$countTotal',
                            icon: Icons.groups_outlined,
                            iconColor: _navyPrimary,
                            isActive: _selectedRole == 'Semua',
                            onTap: () => _selectRole('Semua'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: DesktopKpiCard(
                            label: 'Siswa',
                            value: '$countSiswa',
                            icon: Icons.school_outlined,
                            iconColor: _brightBlue,
                            isActive: _selectedRole == 'Siswa',
                            onTap: () => _selectRole('Siswa'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: DesktopKpiCard(
                            label: 'Guru',
                            value: '$countGuru',
                            icon: Icons.co_present_outlined,
                            iconColor: _greenSuccess,
                            isActive: _selectedRole == 'Guru',
                            onTap: () => _selectRole('Guru'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: DesktopKpiCard(
                            label: 'Admin',
                            value: '$countAdmin',
                            icon: Icons.shield_outlined,
                            iconColor: const Color(0xFF64748B),
                            isActive: _selectedRole == 'Admin',
                            onTap: () => _selectRole('Admin'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 2. Filter Toolbar Satu Baris + Tombol Tambah
                    DesktopFilterToolbar(
                      options: <DesktopFilterOption>[
                        DesktopFilterOption(
                          value: 'Semua',
                          label: 'Semua',
                          count: countTotal,
                        ),
                        DesktopFilterOption(
                          value: 'Siswa',
                          label: 'Siswa',
                          count: countSiswa,
                        ),
                        DesktopFilterOption(
                          value: 'Guru',
                          label: 'Guru',
                          count: countGuru,
                        ),
                        DesktopFilterOption(
                          value: 'Admin',
                          label: 'Admin',
                          count: countAdmin,
                        ),
                        if (countOrtu > 0)
                          DesktopFilterOption(
                            value: 'Ortu',
                            label: 'Ortu',
                            count: countOrtu,
                          ),
                        if (countPimpinan > 0)
                          DesktopFilterOption(
                            value: 'Pimpinan',
                            label: 'Pimpinan',
                            count: countPimpinan,
                          ),
                      ],
                      selectedValue: _selectedRole,
                      onSelected: _selectRole,
                      searchController: _searchController,
                      searchFocusNode: _searchFocusNode,
                      searchHint: 'Cari nama, NISN, NIP, kelas, atau mapel...',
                      searchWidth:
                          MediaQuery.sizeOf(context).width >= 1320 ? 280 : 210,
                      onSearchChanged: (String val) =>
                          setState(() => _searchQuery = val),
                      onClearSearch: _clearSearch,
                      trailingAction: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DropdownButtonHideUnderline(
                            child: Container(
                              height: 38,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: DropdownButton<String>(
                                value: _selectedAccountStatus,
                                isDense: true,
                                style: AppTypography.subtitle(
                                  fontSize: 12.5,
                                  color: AppTypography.inkBody,
                                ),
                                items: <DropdownMenuItem<String>>[
                                  const DropdownMenuItem<String>(
                                    value: 'Semua',
                                    child: Text('Semua Status'),
                                  ),
                                  const DropdownMenuItem<String>(
                                    value: 'Aktif',
                                    child: Text('Aktif'),
                                  ),
                                  DropdownMenuItem<String>(
                                    value: 'Nonaktif',
                                    child: Text(
                                      countNonaktif > 0
                                          ? 'Nonaktif ($countNonaktif)'
                                          : 'Nonaktif',
                                    ),
                                  ),
                                  const DropdownMenuItem<String>(
                                    value: 'Lulus',
                                    child: Text('Lulus'),
                                  ),
                                ],
                                onChanged: (String? v) {
                                  if (v != null) {
                                    setState(() => _selectedAccountStatus = v);
                                  }
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 38,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _navyPrimary,
                                side: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                              onPressed: () {
                                Navigator.of(context, rootNavigator: true).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const AdminBulkImportScreen(),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.upload_file_rounded,
                                size: 17,
                              ),
                              label: Text(
                                'Impor PPDB',
                                style: AppTypography.subtitle(
                                  fontSize: 12.5,
                                  color: _navyPrimary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 38,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _navyPrimary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                              onPressed: () =>
                                  AdminUserFormSheet.showAddOptions(context),
                              icon: const Icon(Icons.add_rounded, size: 17),
                              label: Text(
                                'Tambah Pengguna',
                                style: AppTypography.button(
                                  fontSize: 12.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (showStudentLevelFilter) ...[
                      const SizedBox(height: 12),
                      ClassLevelSegmentedFilter(
                        classes: studentClassSamples,
                        customCounts: studentLevelCounts,
                        selectedLevel: effectiveStudentLevel,
                        onChanged: (ClassLevelFilter next) {
                          setState(() => _selectedStudentLevel = next);
                        },
                      ),
                    ],

                    if (countNonaktif > 0 &&
                        (_selectedAccountStatus == 'Nonaktif' ||
                            _selectedAccountStatus == 'Semua')) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.person_off_outlined,
                              size: 17,
                              color: _dangerRed,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$countNonaktif akun Nonaktif',
                                style: AppTypography.subtitle(
                                  fontSize: 12.5,
                                  color: const Color(0xFF991B1B),
                                ),
                              ),
                            ),
                            DesktopGhostAction(
                              label: _isBulkDeleting
                                  ? 'Menghapus...'
                                  : 'Hapus Semua Nonaktif',
                              icon: Icons.delete_sweep_outlined,
                              color: _dangerRed,
                              onPressed: _isBulkDeleting
                                  ? null
                                  : () =>
                                      _confirmDeleteAllNonaktif(nonaktifDocs),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // 3. Tabel Data Pengguna Desktop
                    _buildDesktopUsersTable(
                      context,
                      filteredDocs,
                      currentAdminUid: currentAdminUid,
                    ),
                  ],
                ),
              ),
            );
          }

          return ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, isDesktop ? 20 : 14, hPad, 0),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. KOLOM PENCARIAN REAL-TIME MULTI-FIELD
                TextField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  textInputAction: TextInputAction.search,
                  onChanged: (String val) => setState(() => _searchQuery = val),
                  onSubmitted: (_) => _searchFocusNode.unfocus(),
                  style: AppTypography.body(
                    fontSize: 13.5,
                    color: _navyPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Cari nama, NISN, NIP, kelas, atau mapel...',
                    hintStyle: AppTypography.supporting(
                      fontSize: 12.5,
                      color: AppTypography.inkHint,
                    ),
                    prefixIcon: IconButton(
                      tooltip: 'Fokus pencarian',
                      onPressed: () => _searchFocusNode.requestFocus(),
                      icon: const Icon(
                        Icons.search_rounded,
                        color: AppTypography.inkMuted,
                        size: 20,
                      ),
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: _clearSearch,
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AppTypography.inkMuted,
                              size: 18,
                            ),
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: _brightBlue,
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // 2. BARIS FILTER PERAN & STATUS AKUN (PIPELINE AND)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ...<String>[
                        'Semua',
                        'Siswa',
                        'Guru',
                        'Admin',
                        'Ortu',
                        'Pimpinan',
                      ].map(
                        (String roleLabel) {
                          final bool isSelected = _selectedRole == roleLabel;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(roleLabel),
                              selected: isSelected,
                              showCheckmark: false,
                              onSelected: (_) => _selectRole(roleLabel),
                              selectedColor: _navyPrimary,
                              backgroundColor: Colors.white,
                              labelStyle: AppTypography.subtitle(
                                color: isSelected ? Colors.white : _navyPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                                side: BorderSide(
                                  color: isSelected
                                      ? _navyPrimary
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                          );
                        },
                      ),
                      Container(
                        width: 1,
                        height: 20,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        color: const Color(0xFFCBD5E1),
                      ),
                      ...<String>['Aktif', 'Nonaktif'].map((String stLabel) {
                        final bool isSelected =
                            _selectedAccountStatus == stLabel;
                        final bool isNonaktif = stLabel == 'Nonaktif';
                        final Color activeColor =
                            isNonaktif ? _dangerRed : _greenSuccess;
                        final Color idleBg = isNonaktif
                            ? const Color(0xFFFEF2F2)
                            : const Color(0xFFF0FDF4);
                        final Color idleBorder = isNonaktif
                            ? const Color(0xFFFECACA)
                            : const Color(0xFFBBF7D0);
                        final String chipText = isNonaktif && countNonaktif > 0
                            ? 'Nonaktif ($countNonaktif)'
                            : stLabel;
                        return Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: ChoiceChip(
                            label: Text(chipText),
                            selected: isSelected,
                            showCheckmark: false,
                            onSelected: (_) => setState(() {
                              _selectedAccountStatus =
                                  isSelected ? 'Semua' : stLabel;
                            }),
                            selectedColor: activeColor,
                            backgroundColor: idleBg,
                            labelStyle: AppTypography.clockStatus(
                              color: isSelected ? Colors.white : activeColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(
                                color: isSelected ? activeColor : idleBorder,
                              ),
                            ),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // 3. 4 KARTU RINGKASAN INTERAKTIF (Total, Siswa, Guru, Admin — dari seluruh pengguna)
                Row(
                  children: [
                    Expanded(
                      child: _buildPastelStatCard(
                        label: 'Total',
                        count: '$countTotal',
                        icon: Icons.groups_rounded,
                        iconColor: _navyPrimary,
                        bgColor: const Color(0xFFE8EEF8),
                        isSelected: _selectedRole == 'Semua',
                        onTap: () => _selectRole('Semua'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPastelStatCard(
                        label: 'Siswa',
                        count: '$countSiswa',
                        icon: Icons.school_rounded,
                        iconColor: _brightBlue,
                        bgColor: const Color(0xFFEAF2FF),
                        isSelected: _selectedRole == 'Siswa',
                        onTap: () => _selectRole('Siswa'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPastelStatCard(
                        label: 'Guru',
                        count: '$countGuru',
                        icon: Icons.co_present_rounded,
                        iconColor: _greenSuccess,
                        bgColor: const Color(0xFFE1F7EE),
                        isSelected: _selectedRole == 'Guru',
                        onTap: () => _selectRole('Guru'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPastelStatCard(
                        label: 'Admin',
                        count: '$countAdmin',
                        icon: Icons.shield_rounded,
                        iconColor: const Color(0xFF7C3AED),
                        bgColor: const Color(0xFFF3E8FF),
                        isSelected: _selectedRole == 'Admin',
                        onTap: () => _selectRole('Admin'),
                      ),
                    ),
                  ],
                ),

                // 3A. FILTER TINGKAT KELAS KONTEKSTUAL (khusus saat peran Siswa aktif)
                if (showStudentLevelFilter) ...[
                  const SizedBox(height: 10),
                  ClassLevelSegmentedFilter(
                    classes: studentClassSamples,
                    customCounts: studentLevelCounts,
                    selectedLevel: effectiveStudentLevel,
                    onChanged: (ClassLevelFilter next) {
                      setState(() => _selectedStudentLevel = next);
                    },
                  ),
                ],

                // 3B. BANNER AKSI CEPAT "HAPUS SEMUA NONAKTIF"
                if (countNonaktif > 0 &&
                    (_selectedAccountStatus == 'Nonaktif' ||
                        _selectedAccountStatus == 'Semua')) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.person_off_outlined,
                          size: 17,
                          color: _dangerRed,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$countNonaktif akun Nonaktif',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.clockStatus(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF991B1B),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: _dangerRed,
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: const BorderSide(color: Color(0xFFFECACA)),
                            ),
                          ),
                          onPressed: _isBulkDeleting
                              ? null
                              : () => _confirmDeleteAllNonaktif(nonaktifDocs),
                          icon: _isBulkDeleting
                              ? const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _dangerRed,
                                  ),
                                )
                              : const Icon(
                                  Icons.delete_sweep_rounded,
                                  size: 15,
                                ),
                          label: Text(
                            'Hapus Semua Nonaktif',
                            style: AppTypography.subtitle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _dangerRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // 3C. STATUS FEEDBACK HASIL PENCARIAN / FILTER
                if (_hasActiveFilters) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.filter_list_rounded,
                        size: 15,
                        color: AppTypography.inkMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Menampilkan ${filteredDocs.length} dari $rolePoolTotal $rolePoolNoun',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.clockStatus(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppTypography.inkSecondary,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: _brightBlue,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _resetAllFilters,
                        child: Text(
                          'Reset',
                          style: AppTypography.subtitle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _brightBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),

                // 4. DAFTAR PENGGUNA REAL-TIME DARI FIRESTORE
                Expanded(
                  child: filteredDocs.isEmpty
                      ? Align(
                          alignment: Alignment.topCenter,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 28,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border:
                                  Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _hasActiveFilters
                                      ? Icons.search_off_rounded
                                      : Icons.people_outline_rounded,
                                  size: 40,
                                  color: AppTypography.inkHint,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _hasActiveFilters
                                      ? 'Tidak ada pengguna yang cocok dengan filter saat ini'
                                      : 'Belum ada pengguna terdaftar',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.subtitle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppTypography.inkSecondary,
                                  ),
                                ),
                                if (_hasActiveFilters) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Coba ubah kata kunci atau atur ulang filter peran dan status.',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.supporting(
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _navyPrimary,
                                      side: const BorderSide(
                                        color: Color(0xFFCBD5E1),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: _resetAllFilters,
                                    icon: const Icon(
                                      Icons.restart_alt_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      'Reset Filter',
                                      style: AppTypography.button(
                                        fontSize: 12.5,
                                        color: _navyPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : isDesktop
                          ? _buildDesktopUsersTable(
                              context,
                              filteredDocs,
                              currentAdminUid: currentAdminUid,
                            )
                          : ListView.builder(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: const EdgeInsets.only(bottom: 88),
                              itemCount: filteredDocs.length,
                              itemBuilder: (context, index) {
                                final doc = filteredDocs[index];
                                return _buildUserCard(
                                  context,
                                  doc.id,
                                  doc.data(),
                                  currentAdminUid: currentAdminUid,
                                );
                              },
                            ),
                ),
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDesktopUsersTable(
    BuildContext context,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    required String currentAdminUid,
  }) {
    return DesktopDataTableCard(
      columns: const <DesktopTableColumn>[
        DesktopTableColumn(label: 'Nama & Email', flex: 30),
        DesktopTableColumn(label: 'Peran', flex: 12),
        DesktopTableColumn(label: 'NIP / NISN', flex: 18),
        DesktopTableColumn(label: 'Kelas / Wali Kelas', flex: 22),
        DesktopTableColumn(label: 'Status', flex: 12),
        DesktopTableColumn(
          label: 'Aksi',
          fixedWidth: 120,
          alignment: Alignment.centerRight,
        ),
      ],
      emptyIcon: _hasActiveFilters
          ? Icons.search_off_rounded
          : Icons.people_outline_rounded,
      emptyTitle: _hasActiveFilters
          ? 'Tidak ada pengguna yang cocok dengan filter saat ini'
          : 'Belum ada pengguna terdaftar',
      emptySubtitle: _hasActiveFilters
          ? 'Ubah kata kunci pencarian atau atur ulang filter peran dan status.'
          : null,
      emptyAction: _hasActiveFilters
          ? OutlinedButton.icon(
              onPressed: _resetAllFilters,
              icon: const Icon(Icons.restart_alt_rounded, size: 16),
              label: const Text('Reset Filter'),
            )
          : null,
      rows: docs.map((QueryDocumentSnapshot<Map<String, dynamic>> doc) {
        final Map<String, dynamic> data = doc.data();
        final String nama = (data['nama_lengkap'] ??
                data['nama'] ??
                data['name'] ??
                'Tanpa Nama')
            .toString()
            .trim();
        final String email = (data['email'] ?? '-').toString().trim();
        final String role = _normalizeRole(data);
        final String idNumber = (data['nisn_anak'] ??
                data['nisn_nip'] ??
                data['nis_nip'] ??
                data['nisn'] ??
                data['nis'] ??
                data['nip'] ??
                '-')
            .toString()
            .trim();
        final String waliKelas = ClassService.normalizeWaliKelasValue(
          data['wali_kelas'] ?? data['waliKelas'],
        );
        final String mapel =
            (data['mapel'] ?? data['mata_pelajaran'] ?? '').toString().trim();
        final String studentClass =
            (data['kelas'] ?? data['className'] ?? data['class'] ?? '-')
                .toString()
                .trim();

        final String rawRoleExact =
            (data['role'] ?? '').toString().trim().toLowerCase();
        final String roleDisplay = role == 'guru'
            ? 'Guru'
            : role == 'siswa'
                ? 'Siswa'
                : role == 'ortu'
                    ? 'Wali'
                    : role == 'pimpinan'
                        ? (rawRoleExact == 'wakasek' ? 'Wakasek' : 'Kepsek')
                        : (rawRoleExact == 'operator' ? 'Operator' : 'Admin');
        final String classOrRoleDetail = role == 'guru'
            ? (waliKelas.isNotEmpty
                ? 'Wali $waliKelas${mapel.isNotEmpty ? ' • $mapel' : ''}'
                : (mapel.isNotEmpty ? mapel : 'Guru Pengampu'))
            : role == 'siswa'
                ? (studentClass.isNotEmpty ? studentClass : '—')
                : role == 'ortu'
                    ? 'Wali Siswa'
                    : role == 'pimpinan'
                        ? (rawRoleExact == 'wakasek'
                            ? 'Wakil Kepala Sekolah'
                            : 'Kepala Sekolah')
                        : (rawRoleExact == 'operator'
                            ? 'Operator Sekolah'
                            : 'Administrator');

        final String lowerStatus = _extractAccountStatusLower(data);
        final DesktopStatusDot statusDot = lowerStatus == 'lulus'
            ? const DesktopStatusDot(
                label: 'Lulus',
                color: Color(0xFF2563EB),
                textColor: Color(0xFF1E40AF),
              )
            : lowerStatus == 'nonaktif'
                ? const DesktopStatusDot(
                    label: 'Nonaktif',
                    color: Color(0xFFEF4444),
                    textColor: Color(0xFF991B1B),
                  )
                : DesktopStatusDot.active();
        final bool showQuickDelete =
            (lowerStatus == 'nonaktif' || lowerStatus == 'lulus') &&
                doc.id != currentAdminUid;

        return DesktopTableRowData(
          onTap: () => AdminUserFormSheet.showEditUser(context, doc.id, data),
          cells: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.dataValue(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppTypography.inkHeading,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.supporting(
                    fontSize: 11.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ),
            Text(
              roleDisplay,
              style: AppTypography.subtitle(
                fontSize: 12.5,
                color: _navyPrimary,
              ),
            ),
            Text(
              idNumber.isEmpty ? '—' : idNumber,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.dataValue(
                fontSize: 12.5,
                color: AppTypography.inkSecondary,
              ),
            ),
            Text(
              classOrRoleDetail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.supporting(
                fontSize: 12.5,
                color: AppTypography.inkSecondary,
              ),
            ),
            statusDot,
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                DesktopGhostAction(
                  label: 'Edit',
                  color: _brightBlue,
                  onPressed: () =>
                      AdminUserFormSheet.showEditUser(context, doc.id, data),
                ),
                if (showQuickDelete)
                  DesktopGhostAction(
                    label: 'Hapus',
                    color: _dangerRed,
                    onPressed: () => AdminUserFormSheet.confirmAndDeleteUser(
                      context,
                      docId: doc.id,
                      nama: nama.isNotEmpty ? nama : 'Pengguna',
                    ),
                  ),
              ],
            ),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildPastelStatCard({
    required String label,
    required String count,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bgColor,
      elevation: isSelected ? 2 : 0,
      shadowColor: iconColor.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color:
                  isSelected ? iconColor : iconColor.withValues(alpha: 0.16),
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: iconColor, size: 17),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  count,
                  maxLines: 1,
                  style: AppTypography.clockStatus(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _navyPrimary,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.subtitle(
                  fontSize: 10.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color:
                      isSelected ? _navyPrimary : AppTypography.inkSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserCard(
    BuildContext context,
    String docId,
    Map<String, dynamic> data, {
    required String currentAdminUid,
  }) {
    final String nama =
        (data['nama_lengkap'] ?? data['nama'] ?? data['name'] ?? 'Tanpa Nama')
            .toString()
            .trim();
    final String role = _normalizeRole(data);
    final String idNumber = (data['nisn_anak'] ??
            data['nisn_nip'] ??
            data['nis_nip'] ??
            data['nisn'] ??
            data['nis'] ??
            data['nip'] ??
            '')
        .toString()
        .trim();
    final String mapel =
        (data['mapel'] ?? data['mata_pelajaran'] ?? '').toString().trim();
    final String waliKelas = ClassService.normalizeWaliKelasValue(
      data['wali_kelas'] ?? data['waliKelas'],
    );
    final String waliShort = waliKelas.isNotEmpty
        ? ClassLevelFilterHelper.shortClassLabel(waliKelas)
        : '';
    final String rawStudentClass =
        (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
            .toString()
            .trim();
    final bool hasValidStudentClass = rawStudentClass.isNotEmpty &&
        rawStudentClass != '-' &&
        rawStudentClass.toLowerCase() != 'null';
    final String guruBaseInfo = mapel.isEmpty
        ? 'Guru Pengampu'
        : (mapel.toLowerCase().startsWith('guru') ? mapel : 'Guru $mapel');
    final String rawRoleExactMobile =
        (data['role'] ?? '').toString().trim().toLowerCase();
    final String subInfo = role == 'guru'
        ? (waliShort.isNotEmpty
            ? '$guruBaseInfo • Wali Kelas $waliShort'
            : guruBaseInfo)
        : role == 'siswa'
            ? (hasValidStudentClass ? rawStudentClass : 'Kelas belum diatur')
            : role == 'ortu'
                ? 'Orang Tua / Wali'
                : role == 'pimpinan'
                    ? (rawRoleExactMobile == 'wakasek'
                        ? 'Wakil Kepala Sekolah'
                        : 'Kepala Sekolah')
                    : (rawRoleExactMobile == 'operator'
                        ? 'Operator Sekolah'
                        : 'Administrator Sistem');

    final String idPrefix = role == 'guru'
        ? 'NIP: '
        : role == 'siswa'
            ? 'NISN: '
            : role == 'ortu'
                ? 'NISN Anak: '
                : 'ID: ';
    final bool hasValidId = idNumber.isNotEmpty &&
        idNumber != '-' &&
        idNumber.toLowerCase() != 'null';
    final bool showIdLine = role != 'guru' || hasValidId;

    final String lowerStatus = _extractAccountStatusLower(data);
    final String accountStatusLabel = lowerStatus == 'lulus'
        ? 'Lulus'
        : lowerStatus == 'nonaktif'
            ? 'Nonaktif'
            : 'Aktif';
    final Color statusBgColor = lowerStatus == 'lulus'
        ? const Color(0xFFEAF2FF)
        : lowerStatus == 'nonaktif'
            ? const Color(0xFFFEE2E2)
            : const Color(0xFFE1F7EE);
    final Color statusTextColor = lowerStatus == 'lulus'
        ? _brightBlue
        : lowerStatus == 'nonaktif'
            ? _dangerRed
            : _greenSuccess;
    final bool showQuickDelete =
        (lowerStatus == 'nonaktif' || lowerStatus == 'lulus') &&
            docId != currentAdminUid;

    Color avatarBg = const Color(0xFFEAF2FF);
    Color avatarColor = _brightBlue;
    IconData avatarIcon = Icons.person_rounded;

    if (role == 'guru') {
      avatarBg = const Color(0xFFE1F7EE);
      avatarColor = _greenSuccess;
      avatarIcon = Icons.co_present_rounded;
    } else if (role == 'admin') {
      avatarBg = const Color(0xFFF3E8FF);
      avatarColor = const Color(0xFF7C3AED);
      avatarIcon = Icons.admin_panel_settings_rounded;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => AdminUserFormSheet.showEditUser(context, docId, data),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: avatarBg,
                  child: Icon(avatarIcon, color: avatarColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama.isNotEmpty ? nama : 'Tanpa Nama',
                        style: AppTypography.cardTitle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTypography.inkHeading,
                          height: 1.25,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      if (showIdLine)
                        Text(
                          '$idPrefix${hasValidId ? idNumber : '-'}',
                          style: AppTypography.supporting(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: AppTypography.inkMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Text(
                        subInfo,
                        style: AppTypography.subtitle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkSecondary,
                          height: 1.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusBgColor,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    accountStatusLabel,
                    style: AppTypography.subtitle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: statusTextColor,
                    ),
                  ),
                ),
                if (showQuickDelete) ...[
                  const SizedBox(width: 2),
                  IconButton(
                    tooltip: 'Hapus Akun',
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    padding: const EdgeInsets.all(6),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: _dangerRed,
                      size: 20,
                    ),
                    onPressed: () => AdminUserFormSheet.confirmAndDeleteUser(
                      context,
                      docId: docId,
                      nama: nama.isNotEmpty ? nama : 'Pengguna',
                    ),
                  ),
                ] else ...[
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppTypography.inkMuted,
                    size: 20,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
