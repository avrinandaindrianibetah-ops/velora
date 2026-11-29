import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'admin_user_form_sheet.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  String _searchQuery = '';
  String _selectedRole = 'Semua';
  bool _onlyNonaktif = false;
  bool _isBulkDeleting = false;

  String _extractAccountStatusLower(Map<String, dynamic> data) {
    return (data['status_akun'] ?? data['status'] ?? 'Aktif')
        .toString()
        .toLowerCase()
        .trim();
  }

  Future<void> _confirmDeleteAllNonaktif(
    List<QueryDocumentSnapshot> nonaktifDocs,
  ) async {
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final List<QueryDocumentSnapshot> deletableDocs =
        nonaktifDocs.where((d) => d.id != currentUid).toList();
    if (deletableDocs.isEmpty || _isBulkDeleting) return;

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
              Icons.delete_sweep_rounded,
              color: Color(0xFFDC2626),
              size: 24,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Hapus Semua Nonaktif',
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
          'Hapus permanen ${deletableDocs.length} akun berstatus Nonaktif? Seluruh data akun dan perangkat tertaut akan dihapus dari sistem.',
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
              'Hapus Semua',
              style: TextStyle(fontWeight: FontWeight.bold),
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
        _onlyNonaktif = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF19B77A),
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
          backgroundColor: const Color(0xFFDC2626),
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

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FC),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => AdminUserFormSheet.showAddOptions(context),
        backgroundColor: const Color(0xFF1D6CE0),
        foregroundColor: Colors.white,
        elevation: 3,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
        label: const Text(
          'Tambah',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('users').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF0B2454)),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Terjadi kesalahan: ${snapshot.error}'),
            );
          }

          final allDocs = snapshot.data?.docs ?? [];
          final int countSiswa = allDocs.where((d) {
            final r = ((d.data() as Map)['role'] ?? '')
                .toString()
                .toLowerCase()
                .trim();
            return r == 'siswa';
          }).length;
          final int countGuru = allDocs.where((d) {
            final r = ((d.data() as Map)['role'] ?? '')
                .toString()
                .toLowerCase()
                .trim();
            return r == 'guru';
          }).length;
          final int countAdmin = allDocs.where((d) {
            final r = ((d.data() as Map)['role'] ?? '')
                .toString()
                .toLowerCase()
                .trim();
            return r == 'admin' || r == 'operator';
          }).length;
          final int countTotal = countSiswa + countGuru + countAdmin;

          final List<QueryDocumentSnapshot> nonaktifDocs = allDocs.where((d) {
            final data = d.data() as Map<String, dynamic>;
            return _extractAccountStatusLower(data) == 'nonaktif' &&
                d.id != currentAdminUid;
          }).toList();
          final int countNonaktif = nonaktifDocs.length;
          final bool activeOnlyNonaktif = _onlyNonaktif && countNonaktif > 0;

          // Filter berdasarkan role, status Nonaktif, & pencarian nama/NISN/NIP
          final filteredDocs = allDocs.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final rawRole =
                (data['role'] ?? '').toString().toLowerCase().trim();
            final role = rawRole == 'operator' ? 'admin' : rawRole;
            final nama =
                (data['nama_lengkap'] ?? '').toString().toLowerCase();
            final id = (data['nisn_nip'] ?? data['nis_nip'] ?? '')
                .toString()
                .toLowerCase();
            final String st = _extractAccountStatusLower(data);

            final matchesRole = _selectedRole == 'Semua' ||
                role == _selectedRole.toLowerCase();
            final matchesStatus = !activeOnlyNonaktif || st == 'nonaktif';
            final matchesQuery = _searchQuery.isEmpty ||
                nama.contains(_searchQuery.toLowerCase()) ||
                id.contains(_searchQuery.toLowerCase());

            return matchesRole && matchesStatus && matchesQuery;
          }).toList();

          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. KOLOM PENCARIAN
                TextField(
                  onChanged: (val) => setState(() => _searchQuery = val),
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF0B2454),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Cari nama, NISN, atau NIP...',
                    hintStyle: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF94A3B8),
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: Color(0xFF64748B),
                      size: 20,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // 2. BARIS FILTER CHIP (Semua, Siswa, Guru, Admin + Status Nonaktif)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ...['Semua', 'Siswa', 'Guru', 'Admin'].map((roleLabel) {
                        final bool isSelected =
                            !activeOnlyNonaktif && _selectedRole == roleLabel;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(roleLabel),
                            selected: isSelected,
                            showCheckmark: false,
                            onSelected: (_) => setState(() {
                              _selectedRole = roleLabel;
                              _onlyNonaktif = false;
                            }),
                            selectedColor: const Color(0xFF0B2454),
                            backgroundColor: Colors.white,
                            labelStyle: TextStyle(
                              color: isSelected
                                  ? Colors.white
                                  : const Color(0xFF0B2454),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(
                                color: isSelected
                                    ? const Color(0xFF0B2454)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                          ),
                        );
                      }),
                      if (countNonaktif > 0)
                        ChoiceChip(
                          label: Text('Nonaktif ($countNonaktif)'),
                          selected: activeOnlyNonaktif,
                          showCheckmark: false,
                          onSelected: (_) => setState(() {
                            _onlyNonaktif = !activeOnlyNonaktif;
                            if (_onlyNonaktif) {
                              _selectedRole = 'Semua';
                            }
                          }),
                          selectedColor: const Color(0xFFDC2626),
                          backgroundColor: const Color(0xFFFEF2F2),
                          labelStyle: TextStyle(
                            color: activeOnlyNonaktif
                                ? Colors.white
                                : const Color(0xFFDC2626),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: activeOnlyNonaktif
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFFFECACA),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 3. 4 KARTU RINGKASAN RAMPING INTERAKTIF (Total, Siswa, Guru, Admin)
                Row(
                  children: [
                    Expanded(
                      child: _buildPastelStatCard(
                        label: 'Total',
                        count: '$countTotal',
                        icon: Icons.groups_rounded,
                        iconColor: const Color(0xFF0B2454),
                        bgColor: const Color(0xFFE8EEF8),
                        isSelected:
                            !activeOnlyNonaktif && _selectedRole == 'Semua',
                        onTap: () => setState(() {
                          _selectedRole = 'Semua';
                          _onlyNonaktif = false;
                        }),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPastelStatCard(
                        label: 'Siswa',
                        count: '$countSiswa',
                        icon: Icons.school_rounded,
                        iconColor: const Color(0xFF1769D2),
                        bgColor: const Color(0xFFEAF2FF),
                        isSelected:
                            !activeOnlyNonaktif && _selectedRole == 'Siswa',
                        onTap: () => setState(() {
                          _selectedRole = 'Siswa';
                          _onlyNonaktif = false;
                        }),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildPastelStatCard(
                        label: 'Guru',
                        count: '$countGuru',
                        icon: Icons.co_present_rounded,
                        iconColor: const Color(0xFF19B77A),
                        bgColor: const Color(0xFFE1F7EE),
                        isSelected:
                            !activeOnlyNonaktif && _selectedRole == 'Guru',
                        onTap: () => setState(() {
                          _selectedRole = 'Guru';
                          _onlyNonaktif = false;
                        }),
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
                        isSelected:
                            !activeOnlyNonaktif && _selectedRole == 'Admin',
                        onTap: () => setState(() {
                          _selectedRole = 'Admin';
                          _onlyNonaktif = false;
                        }),
                      ),
                    ),
                  ],
                ),
                if (activeOnlyNonaktif) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.filter_list_rounded,
                          size: 15,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Menampilkan ${filteredDocs.length} akun Nonaktif',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // 3B. TOMBOL PINTAS "HAPUS SEMUA NONAKTIF" JIKA ADA AKUN NONAKTIF
                if (countNonaktif > 0) ...[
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
                          color: Color(0xFFDC2626),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$countNonaktif akun Nonaktif',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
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
                                    color: Color(0xFFDC2626),
                                  ),
                                )
                              : const Icon(
                                  Icons.delete_sweep_rounded,
                                  size: 15,
                                ),
                          label: const Text(
                            'Hapus Semua Nonaktif',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // 4. DAFTAR PENGGUNA REAL-TIME DARI FIRESTORE
                Expanded(
                  child: filteredDocs.isEmpty
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.people_outline_rounded,
                                size: 42,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Belum ada pengguna yang sesuai pencarian.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 88),
                          itemCount: filteredDocs.length,
                          itemBuilder: (context, index) {
                            final doc = filteredDocs[index];
                            final data = doc.data() as Map<String, dynamic>;
                            return _buildUserCard(
                              context,
                              doc.id,
                              data,
                              currentAdminUid: currentAdminUid,
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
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
              color: isSelected
                  ? iconColor
                  : iconColor.withValues(alpha: 0.16),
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
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0B2454),
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected
                      ? const Color(0xFF0B2454)
                      : const Color(0xFF475569),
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
    final String nama = (data['nama_lengkap'] ?? 'Tanpa Nama').toString();
    final String rawRole =
        (data['role'] ?? 'siswa').toString().toLowerCase().trim();
    final String role = rawRole == 'operator' ? 'admin' : rawRole;
    final String idNumber =
        (data['nisn_nip'] ?? data['nis_nip'] ?? '').toString().trim();
    final String mapel =
        (data['mapel'] ?? data['mata_pelajaran'] ?? '').toString().trim();
    final String rawStudentClass =
        (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
            .toString()
            .trim();
    final bool hasValidStudentClass = rawStudentClass.isNotEmpty &&
        rawStudentClass != '-' &&
        rawStudentClass.toLowerCase() != 'null';
    final String subInfo = role == 'guru'
        ? (mapel.isEmpty
            ? 'Guru Pengampu'
            : (mapel.toLowerCase().startsWith('guru') ? mapel : 'Guru $mapel'))
        : role == 'siswa'
            ? (hasValidStudentClass ? rawStudentClass : 'Kelas belum diatur')
            : 'Administrator Sistem';

    final String idPrefix = role == 'guru'
        ? 'NIP: '
        : role == 'siswa'
            ? 'NISN: '
            : 'ID: ';
    final bool hasValidId =
        idNumber.isNotEmpty && idNumber != '-' && idNumber.toLowerCase() != 'null';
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
        ? const Color(0xFF1769D2)
        : lowerStatus == 'nonaktif'
            ? const Color(0xFFDC2626)
            : const Color(0xFF19B77A);
    final bool showQuickDelete =
        (lowerStatus == 'nonaktif' || lowerStatus == 'lulus') &&
            docId != currentAdminUid;

    Color avatarBg = const Color(0xFFEAF2FF);
    Color avatarColor = const Color(0xFF1769D2);
    IconData avatarIcon = Icons.person_rounded;

    if (role == 'guru') {
      avatarBg = const Color(0xFFE1F7EE);
      avatarColor = const Color(0xFF19B77A);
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
                        nama,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0B2454),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      if (showIdLine)
                        Text(
                          '$idPrefix${hasValidId ? idNumber : '-'}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Text(
                        subInfo,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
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
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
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
                      color: Color(0xFFDC2626),
                      size: 20,
                    ),
                    onPressed: () => AdminUserFormSheet.confirmAndDeleteUser(
                      context,
                      docId: docId,
                      nama: nama,
                    ),
                  ),
                ] else ...[
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF64748B),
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