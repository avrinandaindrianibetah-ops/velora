import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/class_service.dart';
import '../../services/data_migration_service.dart';
import '../../widgets/responsive_container.dart';
import 'admin_classes_screen.dart';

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
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  static const List<String> _daftarHari = <String>[
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
  ];

  static const List<String> _defaultSubjects = <String>[
    'Matematika Wajib',
    'Matematika Tingkat Lanjut',
    'Bahasa Indonesia',
    'Bahasa Inggris',
    'Fisika',
    'Kimia',
    'Biologi',
    'Informatika',
    'Sejarah',
    'Pendidikan Pancasila',
    'Ekonomi',
    'Geografi',
    'Sosiologi',
    'PJOK',
    'Seni Budaya',
    'Pendidikan Agama',
  ];

  String? _selectedKelas;
  late String _selectedHari;

  @override
  void initState() {
    super.initState();
    _selectedHari = _getTodayWeekdayOrMonday();
    ClassService.bootstrapFromActiveUsersIfEmpty();
    DataMigrationService.cleanupDummySchedulesOnce();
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

  String _formatRuangLabel(String rawRuang) {
    final String cleaned = rawRuang.trim();
    if (cleaned.isEmpty || cleaned == '-') return '-';
    return cleaned.replaceFirst(RegExp(r'^ruang\s+', caseSensitive: false), '');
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

      if (guruId.trim().isNotEmpty) {
        await ClassService.syncTeacherClassesFromSchedules(
          teacherUid: guruId,
          teacherName: guruName,
        );
      }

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

  void _openAddScheduleDialog({
    required String initialKelas,
    required List<String> availableClasses,
    required List<String> availableSubjects,
    required List<_TeacherOption> teachers,
  }) {
    if (availableClasses.isEmpty) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AddScheduleDialog(
        initialKelas: initialKelas,
        initialHari: _selectedHari,
        availableClasses: availableClasses,
        availableSubjects: availableSubjects,
        teachers: teachers,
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
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AddScheduleDialog(
        editingDocId: docId,
        initialData: initialData,
        initialKelas: initialKelas,
        initialHari: _selectedHari,
        availableClasses: availableClasses,
        availableSubjects: availableSubjects,
        teachers: teachers,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SchoolClass>>(
      stream: ClassService.streamClasses(),
      builder: (context, classesSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('users').snapshots(),
          builder: (context, usersSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream:
                  FirebaseFirestore.instance.collection('schedules').snapshots(),
              builder: (context, schedulesSnapshot) {
                final List<String> availableClasses =
                    (classesSnapshot.data ?? const <SchoolClass>[])
                        .map((c) => c.nama)
                        .toList();
                final List<String> availableSubjects =
                    List<String>.from(_defaultSubjects);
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
                      final String mapelStr = m.toString().trim();
                      _addUniqueCaseInsensitive(
                        availableSubjects,
                        mapelStr.toLowerCase() == 'matematika peminatan'
                            ? 'Matematika Tingkat Lanjut'
                            : mapelStr,
                      );
                    }
                  }
                  final String singleMapel =
                      (data['mapel'] ?? data['mata_pelajaran'] ?? '')
                          .toString()
                          .trim();
                  if (singleMapel.isNotEmpty && singleMapel != '-') {
                    _addUniqueCaseInsensitive(
                      availableSubjects,
                      singleMapel.toLowerCase() == 'matematika peminatan'
                          ? 'Matematika Tingkat Lanjut'
                          : singleMapel,
                    );
                  }

                  // Hanya muat Guru Pengampu berstatus 'Aktif'
                  if (role == 'guru' &&
                      status != 'nonaktif' &&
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
                        final String cleanM = m.toString().trim();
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
                  final String mapel = (data['mataPelajaran'] ??
                          data['mapel'] ??
                          data['mata_pelajaran'] ??
                          '')
                      .toString()
                      .trim();
                  if (mapel.isNotEmpty) {
                    _addUniqueCaseInsensitive(availableSubjects, mapel);
                  }
                }

                final bool hasClasses = availableClasses.isNotEmpty;
                final String activeKelas = !hasClasses
                    ? ''
                    : (_selectedKelas != null &&
                            availableClasses.contains(_selectedKelas))
                        ? _selectedKelas!
                        : availableClasses.first;

                final String normSelectedClass =
                    hasClasses ? _normalizeClassName(activeKelas) : '';
                final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                    filteredSchedules = !hasClasses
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

            filteredSchedules.sort((a, b) {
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
              final int cmp =
                  _parseStartMinutes(startA).compareTo(_parseStartMinutes(startB));
              if (cmp != 0) return cmp;
              final String mapelA =
                  (da['mapel'] ?? da['mata_pelajaran'] ?? '').toString();
              final String mapelB =
                  (db['mapel'] ?? db['mata_pelajaran'] ?? '').toString();
              return mapelA.toLowerCase().compareTo(mapelB.toLowerCase());
            });

            return Scaffold(
              backgroundColor: _bgSoft,
              appBar: AppBar(
                backgroundColor: _navyDark,
                elevation: 0,
                leading: IconButton(
                  tooltip: 'Kembali',
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                title: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kelola Jadwal Pelajaran',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'SMA Negeri 2 Tondano • Jadwal Kelas',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              floatingActionButton: hasClasses
                  ? FloatingActionButton.extended(
                      backgroundColor: _navyDark,
                      foregroundColor: Colors.white,
                      elevation: 3,
                      onPressed: () => _openAddScheduleDialog(
                        initialKelas: activeKelas,
                        availableClasses: availableClasses,
                        availableSubjects: availableSubjects,
                        teachers: teachers,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text(
                        'Tambah Jadwal',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : null,
              body: ResponsiveContainer(
                child: classesSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !hasClasses
                    ? const Center(
                        child: CircularProgressIndicator(color: _navyDark),
                      )
                    : !hasClasses
                        ? Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(24),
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
                                      size: 44,
                                      color: Colors.grey.shade400,
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'Belum ada data kelas. Tambahkan terlebih dahulu di menu Kelola Kelas.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: _navyDark,
                                        height: 1.45,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _navyDark,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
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
                        DropdownButtonFormField<String>(
                          key: ValueKey<String>(
                            'filter_kelas_${activeKelas}_${availableClasses.length}',
                          ),
                          initialValue: activeKelas,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Pilih Kelas',
                            labelStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
                            ),
                            prefixIcon: const Icon(
                              Icons.class_outlined,
                              size: 18,
                              color: _navyDark,
                            ),
                            filled: true,
                            fillColor: _bgSoft,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: _brightBlue,
                                width: 1.5,
                              ),
                            ),
                          ),
                          items: availableClasses
                              .map(
                                (kelas) => DropdownMenuItem<String>(
                                  value: kelas,
                                  child: Text(
                                    kelas,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: _navyDark,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _selectedKelas = value);
                            }
                          },
                        ),
                        const SizedBox(height: 12),

                        // Pill Hari (Senin - Jumat) proporsional tanpa terpotong tepi layar
                        Row(
                          children: List<Widget>.generate(
                            _daftarHari.length,
                            (index) {
                              final String hari = _daftarHari[index];
                              final bool isSelected = _selectedHari == hari;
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
                                      onTap: () =>
                                          setState(() => _selectedHari = hari),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 9,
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
                                        child: Center(
                                          child: FittedBox(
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

                  // 2. HEADER RINGKASAN HARI & JUMLAH MAPEL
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
                            '${filteredSchedules.length} Mapel',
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

                  // 3. DAFTAR JADWAL PELAJARAN REAL-TIME
                  Expanded(
                    child: schedulesSnapshot.connectionState ==
                            ConnectionState.waiting
                        ? const Center(
                            child: CircularProgressIndicator(color: _navyDark),
                          )
                        : filteredSchedules.isEmpty
                            ? SingleChildScrollView(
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
                                        Icons.calendar_today_outlined,
                                        size: 42,
                                        color: Colors.grey.shade400,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        "Belum ada jadwal untuk $activeKelas pada hari $_selectedHari. Tekan tombol '+ Tambah Jadwal' untuk menambahkan.",
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF475569),
                                          height: 1.45,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.builder(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 96),
                                itemCount: filteredSchedules.length,
                                itemBuilder: (context, index) {
                                  final doc = filteredSchedules[index];
                                  final Map<String, dynamic> data = doc.data();
                                  final String mapel = (data['mataPelajaran'] ??
                                          data['mapel'] ??
                                          data['mata_pelajaran'] ??
                                          'Mata Pelajaran')
                                      .toString()
                                      .trim();
                                  final String guru = (data['guruName'] ??
                                          data['nama_guru'] ??
                                          data['guru'] ??
                                          'Guru Pengampu')
                                      .toString()
                                      .trim();
                                  final String ruang = _formatRuangLabel(
                                    (data['ruangan'] ??
                                            data['ruang'] ??
                                            activeKelas)
                                        .toString(),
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
                                          color:
                                              _navyDark.withValues(alpha: 0.03),
                                          blurRadius: 8,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEAF2FF),
                                            borderRadius:
                                                BorderRadius.circular(14),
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
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: _bgSoft,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  waktu,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: _brightBlue,
                                                  ),
                                                ),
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
                                                'Guru: $guru',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF475569),
                                                ),
                                              ),
                                              Text(
                                                'Ruang: $ruang',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: Color(0xFF64748B),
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
                                              style: IconButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFFEAF2FF),
                                                foregroundColor: _brightBlue,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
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
                                              onPressed: () =>
                                                  _confirmDeleteSchedule(
                                                docId: doc.id,
                                                mapel: mapel,
                                                kelas: activeKelas,
                                                hari: _selectedHari,
                                                waktu: waktu,
                                                guruId: (data['guruId'] ??
                                                        data['guru_id'] ??
                                                        '')
                                                    .toString()
                                                    .trim(),
                                                guruName: guru,
                                              ),
                                              style: IconButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFFFFF5F5),
                                                foregroundColor: _dangerRed,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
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
      },
    );
  }
}

class _AddScheduleDialog extends StatefulWidget {
  final String? editingDocId;
  final Map<String, dynamic>? initialData;
  final String initialKelas;
  final String initialHari;
  final List<String> availableClasses;
  final List<String> availableSubjects;
  final List<_TeacherOption> teachers;

  const _AddScheduleDialog({
    this.editingDocId,
    this.initialData,
    required this.initialKelas,
    required this.initialHari,
    required this.availableClasses,
    required this.availableSubjects,
    required this.teachers,
  });

  @override
  State<_AddScheduleDialog> createState() => _AddScheduleDialogState();
}

class _AddScheduleDialogState extends State<_AddScheduleDialog> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);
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
  String? _selectedTeacherUid;
  String _lastAutoRoom = '';

  TimeOfDay _jamMulai = const TimeOfDay(hour: 7, minute: 30);
  TimeOfDay _jamSelesai = const TimeOfDay(hour: 9, minute: 0);

  bool _isSaving = false;
  String? _timeError;
  String? _bannerError;

  bool get _isEdit => widget.editingDocId != null;

  _TeacherOption? get _selectedTeacher {
    if (_selectedTeacherUid == null) return null;
    for (final t in widget.teachers) {
      if (t.uid == _selectedTeacherUid) return t;
    }
    return null;
  }

  String? _validateTeacherDegreeAndSubject(
    _TeacherOption teacher,
    String mapel,
  ) {
    final String lowerName = teacher.name.toLowerCase();
    final String lowerMapel = mapel.toLowerCase().trim();

    if (teacher.subjects.isNotEmpty) {
      final bool allowed = teacher.subjects
          .any((s) => s.toLowerCase().trim() == lowerMapel);
      if (!allowed) {
        return '${teacher.name} terdaftar sebagai pengampu ${teacher.subjects.join(', ')}, tidak sesuai untuk mata pelajaran $mapel.';
      }
    }

    if (lowerName.contains('s.kom')) {
      final bool isItSubject = lowerMapel.contains('informatika') ||
          lowerMapel.contains('komputer') ||
          lowerMapel.contains('tik');
      if (!isItSubject) {
        return 'Gelar ${teacher.name} (S.Kom.) khusus untuk mata pelajaran Informatika, tidak sesuai untuk $mapel.';
      }
    }
    if (lowerName.contains('s.or')) {
      final bool isPeSubject = lowerMapel.contains('pjok') ||
          lowerMapel.contains('olahraga') ||
          lowerMapel.contains('penjas');
      if (!isPeSubject) {
        return 'Gelar ${teacher.name} (S.Or.) khusus untuk mata pelajaran PJOK.';
      }
    }
    if (lowerName.contains('s.th') ||
        lowerName.contains('s.ag') ||
        lowerName.contains('s.pd.i')) {
      if (!lowerMapel.contains('agama')) {
        return 'Gelar ${teacher.name} khusus untuk mata pelajaran Pendidikan Agama.';
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final Map<String, dynamic>? init = widget.initialData;
    final String rawInitKelas =
        (init?['kelas'] ?? widget.initialKelas).toString().trim();
    final String rawInitHari =
        (init?['hari'] ?? widget.initialHari).toString().trim();

    _selectedKelas = widget.availableClasses.contains(rawInitKelas)
        ? rawInitKelas
        : (widget.availableClasses.contains(widget.initialKelas)
            ? widget.initialKelas
            : widget.availableClasses.first);
    _selectedHari = _daftarHari.contains(rawInitHari)
        ? rawInitHari
        : (_daftarHari.contains(widget.initialHari)
            ? widget.initialHari
            : _daftarHari.first);

    _lastAutoRoom = _defaultRoomFromClass(_selectedKelas);
    final String initRuang =
        (init?['ruangan'] ?? init?['ruang'] ?? '').toString().trim();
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
          (init['guruId'] ?? init['guru_id'] ?? '').toString().trim();
      final String initGuruName =
          (init['guruName'] ?? init['nama_guru'] ?? init['guru'] ?? '')
              .toString()
              .trim();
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
    return kelas
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim();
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

    final _TeacherOption? selectedTeacher = widget.teachers
        .where((t) => t.uid == _selectedTeacherUid)
        .cast<_TeacherOption?>()
        .firstWhere((_) => true, orElse: () => null);
    if (selectedTeacher == null) {
      setState(() {
        _bannerError = 'Pilih guru pengampu terlebih dahulu.';
      });
      return;
    }

    final String mapelCheck = (_selectedMapel ?? '').trim();
    final String? degreeError =
        _validateTeacherDegreeAndSubject(selectedTeacher, mapelCheck);
    if (degreeError != null) {
      setState(() {
        _bannerError = degreeError;
      });
      return;
    }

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
            (ex['guruId'] ?? ex['guru_id'] ?? '').toString().trim();
        final String exGuruName =
            (ex['guruName'] ?? ex['nama_guru'] ?? ex['guru'] ?? '')
                .toString()
                .trim();

        final bool sameClass =
            exNormClass.isNotEmpty && exNormClass == normNewClass;
        final bool sameTeacher =
            (exGuruId.isNotEmpty && exGuruId == selectedTeacher.uid) ||
                (exGuruName.isNotEmpty &&
                    exGuruName.toLowerCase() ==
                        selectedTeacher.name.toLowerCase());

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
          if (!mounted) return;
          setState(() {
            _isSaving = false;
            _bannerError =
                'Jadwal bentrok! $_selectedKelas sudah memiliki jadwal "$exMapel" pada hari $_selectedHari jam $exStartRaw - $exEndRaw WITA.';
          });
          return;
        }
      }

      final Map<String, dynamic> payload = <String, dynamic>{
        'kelas': _selectedKelas,
        'hari': _selectedHari,
        'mataPelajaran': mapel,
        'mapel': mapel,
        'mata_pelajaran': mapel,
        'guruId': selectedTeacher.uid,
        'guru_id': selectedTeacher.uid,
        'guruName': selectedTeacher.name,
        'nama_guru': selectedTeacher.name,
        'guru': selectedTeacher.name,
        'jamMulai': jamMulaiStr,
        'jamSelesai': jamSelesaiStr,
        'jam_mulai': jamMulaiStr,
        'jam_selesai': jamSelesaiStr,
        'waktu_mulai': jamMulaiStr,
        'waktu_tutup': jamSelesaiStr,
        'waktu': '$jamMulaiStr - $jamSelesaiStr WITA',
        'ruangan': ruangClean,
        'ruang': ruangClean,
        'updated_at': FieldValue.serverTimestamp(),
      };

      if (_isEdit) {
        await FirebaseFirestore.instance
            .collection('schedules')
            .doc(widget.editingDocId!)
            .set(payload, SetOptions(merge: true));
      } else {
        payload['created_at'] = FieldValue.serverTimestamp();
        await FirebaseFirestore.instance.collection('schedules').add(payload);
      }

      // Sinkronkan otomatis daftar `kelasMengajar` pada dokumen guru di `users`
      await ClassService.syncTeacherClassesFromSchedules(
        teacherUid: selectedTeacher.uid,
        teacherName: selectedTeacher.name,
      );
      if (_isEdit && widget.initialData != null) {
        final String prevGuruId = (widget.initialData!['guruId'] ??
                widget.initialData!['guru_id'] ??
                '')
            .toString()
            .trim();
        final String prevGuruName = (widget.initialData!['guruName'] ??
                widget.initialData!['nama_guru'] ??
                widget.initialData!['guru'] ??
                '')
            .toString()
            .trim();
        if (prevGuruId.isNotEmpty && prevGuruId != selectedTeacher.uid) {
          await ClassService.syncTeacherClassesFromSchedules(
            teacherUid: prevGuruId,
            teacherName: prevGuruName,
          );
        }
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
      Navigator.of(context).pop();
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

  @override
  Widget build(BuildContext context) {
    final bool hasTeachers = widget.teachers.isNotEmpty;

    return AlertDialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              color: _navyDark,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _isEdit ? 'Edit Jadwal Pelajaran' : 'Tambah Jadwal Pelajaran',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _navyDark,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 12),
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(height: 12),
                ],

                // 1. KELAS
                DropdownButtonFormField<String>(
                  initialValue: _selectedKelas,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    label: 'Kelas',
                    icon: Icons.class_outlined,
                  ),
                  items: widget.availableClasses
                      .map(
                        (kelas) => DropdownMenuItem<String>(
                          value: kelas,
                          child: Text(kelas, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty)
                          ? 'Pilih kelas terlebih dahulu'
                          : null,
                  onChanged: _isSaving
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() {
                            _selectedKelas = value;
                            final String nextAutoRoom =
                                _defaultRoomFromClass(value);
                            if (_ruangCtrl.text.trim().isEmpty ||
                                _ruangCtrl.text.trim() == _lastAutoRoom) {
                              _ruangCtrl.text = nextAutoRoom;
                            }
                            _lastAutoRoom = nextAutoRoom;
                            _bannerError = null;
                          });
                        },
                ),
                const SizedBox(height: 12),

                // 2. HARI
                DropdownButtonFormField<String>(
                  initialValue: _selectedHari,
                  isExpanded: true,
                  decoration: _inputDecoration(
                    label: 'Hari',
                    icon: Icons.today_outlined,
                  ),
                  items: _daftarHari
                      .map(
                        (hari) => DropdownMenuItem<String>(
                          value: hari,
                          child: Text(hari),
                        ),
                      )
                      .toList(),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty)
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
                ),
                const SizedBox(height: 12),

                // 3. GURU PENGAMPU (Otomatis mengisi & mengunci Mata Pelajaran sesuai bidang guru)
                if (hasTeachers)
                  DropdownButtonFormField<String>(
                    initialValue: _selectedTeacherUid,
                    isExpanded: true,
                    hint: const Text(
                      'Pilih guru pengampu',
                      style: TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
                    ),
                    decoration: _inputDecoration(
                      label: 'Guru Pengampu',
                      icon: Icons.co_present_outlined,
                    ),
                    items: widget.teachers
                        .map(
                          (guru) => DropdownMenuItem<String>(
                            value: guru.uid,
                            child: Text(
                              guru.mapelInfo.isNotEmpty
                                  ? '${guru.name} (${guru.mapelInfo})'
                                  : guru.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    validator: (value) =>
                        (value == null || value.trim().isEmpty)
                            ? 'Pilih guru pengampu terlebih dahulu'
                            : null,
                    onChanged: _isSaving
                        ? null
                        : (value) {
                            setState(() {
                              _selectedTeacherUid = value;
                              final _TeacherOption? picked = _selectedTeacher;
                              if (picked != null &&
                                  picked.subjects.isNotEmpty) {
                                _selectedMapel = picked.subjects.first;
                                if (picked.subjects.first
                                    .toLowerCase()
                                    .contains('informatika')) {
                                  _ruangCtrl.text = 'Lab Komputer';
                                }
                              }
                              _bannerError = null;
                            });
                          },
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFCD34D)),
                    ),
                    child: const Text(
                      'Belum ada akun Guru di sistem. Tambahkan akun Guru terlebih dahulu melalui menu Pengguna.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF78350F),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),

                // 4. MATA PELAJARAN (Otomatis terkunci/tersaring sesuai guru pengampu)
                Builder(
                  builder: (context) {
                    final _TeacherOption? activeTeacher = _selectedTeacher;
                    final List<String> allowedSubjects =
                        (activeTeacher != null &&
                                activeTeacher.subjects.isNotEmpty)
                            ? List<String>.from(activeTeacher.subjects)
                            : List<String>.from(widget.availableSubjects);
                    if (_selectedMapel != null &&
                        _selectedMapel!.isNotEmpty &&
                        !allowedSubjects.contains(_selectedMapel)) {
                      allowedSubjects.insert(0, _selectedMapel!);
                    }
                    final bool isSubjectLocked = activeTeacher != null &&
                        activeTeacher.subjects.length == 1;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          key: ValueKey<String>(
                            'mapel_${_selectedTeacherUid ?? 'none'}_${_selectedMapel ?? ''}',
                          ),
                          initialValue: allowedSubjects.contains(_selectedMapel)
                              ? _selectedMapel
                              : null,
                          isExpanded: true,
                          hint: const Text(
                            'Pilih mata pelajaran',
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          decoration: _inputDecoration(
                            label: 'Mata Pelajaran',
                            icon: Icons.menu_book_outlined,
                          ),
                          items: allowedSubjects
                              .map(
                                (mapel) => DropdownMenuItem<String>(
                                  value: mapel,
                                  child: Text(
                                    mapel,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          validator: (value) =>
                              (value == null || value.trim().isEmpty)
                                  ? 'Pilih mata pelajaran terlebih dahulu'
                                  : null,
                          onChanged: (_isSaving || isSubjectLocked)
                              ? null
                              : (value) {
                                  setState(() {
                                    _selectedMapel = value;
                                    _bannerError = null;
                                  });
                                },
                        ),
                        if (activeTeacher != null &&
                            activeTeacher.subjects.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 5, left: 6),
                            child: Text(
                              isSubjectLocked
                                  ? 'Otomatis mengikuti mata pelajaran guru pengampu.'
                                  : 'Menampilkan mata pelajaran yang diampu guru terpilih.',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),

                // 5. JAM MULAI & JAM SELESAI (Time Picker HH:mm)
                const Text(
                  'Jam Pelajaran (WITA)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: _navyDark,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _buildTimePickerBox(
                        label: 'Jam Mulai',
                        timeText: _formatHHmm(_jamMulai),
                        hasError: _timeError != null,
                        onTap: _isSaving
                            ? null
                            : () => _pickTime(isStart: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildTimePickerBox(
                        label: 'Jam Selesai',
                        timeText: _formatHHmm(_jamSelesai),
                        hasError: _timeError != null,
                        onTap: _isSaving
                            ? null
                            : () => _pickTime(isStart: false),
                      ),
                    ),
                  ],
                ),
                if (_timeError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5, left: 10),
                    child: Text(
                      _timeError!,
                      style: const TextStyle(
                        color: _dangerRed,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),

                // 6. RUANG KELAS (Otomatis mengikuti kelas, bisa diubah jika di Lab)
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
                    if (_bannerError != null) {
                      setState(() => _bannerError = null);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _navyDark,
            foregroundColor: Colors.white,
            minimumSize: const Size(124, 42),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: (_isSaving || !hasTeachers) ? null : _handleSave,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  _isEdit ? 'Simpan Perubahan' : 'Simpan Jadwal',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
        ),
      ],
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
