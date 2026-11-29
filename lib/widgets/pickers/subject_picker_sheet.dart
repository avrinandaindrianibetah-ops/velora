import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/subject_item.dart';

// ==================== MODE SINGLE-SELECT (RIWAYAT & IZIN SISWA) ====================

/// Membuka **Modal Bottom Sheet Pemilih Mata Pelajaran (Material 3)**
/// yang ringkas (~60% tinggi layar, `maxWidth: 520`) dengan flat list ramping,
/// hairline divider, dan smart sorting untuk halaman Riwayat Kehadiran.
///
/// - [allOptionLabel]: label opsi paling atas (mis. `'Semua Mapel'` pada Riwayat
///   atau `'Seharian (Semua Mapel)'` pada Pengajuan Izin/Sakit).
/// - [subjects]: daftar mata pelajaran unik milik kelas siswa.
/// - [sessionCountsBySubject]: opsional peta `namaMapelLower -> jumlahSesi` khusus
///   untuk halaman Riwayat Kehadiran; bila diisi, mapel dengan `count > 0` otomatis
///   dinaikkan ke atas (sesi terbanyak lalu A–Z), diikuti mapel `0` sesi (A–Z).
Future<String?> showSubjectPickerSheet({
  required BuildContext context,
  required List<String> subjects,
  required String selectedSubject,
  required String allOptionLabel,
  String title = 'Pilih Mata Pelajaran',
  String? subtitle,
  Map<String, int>? sessionCountsBySubject,
  int? totalSessionCount,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    constraints: const BoxConstraints(maxWidth: 520),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (BuildContext sheetContext) {
      return _SubjectPickerModal(
        subjects: subjects,
        selectedSubject: selectedSubject,
        allOptionLabel: allOptionLabel,
        title: title,
        subtitle: subtitle,
        sessionCountsBySubject: sessionCountsBySubject,
        totalSessionCount: totalSessionCount,
      );
    },
  );
}

class _SubjectPickerModal extends StatelessWidget {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _selectedBg = Color(0xFFF0F5FF);
  static const Color _badgeBg = Color(0xFFEFF6FF);
  static const Color _dividerColor = Color(0xFFE8EEF5);
  static const Color _surfaceSoft = Color(0xFFF4F7FB);

  final List<String> subjects;
  final String selectedSubject;
  final String allOptionLabel;
  final String title;
  final String? subtitle;
  final Map<String, int>? sessionCountsBySubject;
  final int? totalSessionCount;

  const _SubjectPickerModal({
    required this.subjects,
    required this.selectedSubject,
    required this.allOptionLabel,
    required this.title,
    required this.subtitle,
    required this.sessionCountsBySubject,
    required this.totalSessionCount,
  });

  bool _isSame(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  void _selectAndPop(BuildContext context, String value) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(value);
  }

  List<String> _buildOrderedOptions() {
    final Set<String> seen = <String>{allOptionLabel.trim().toLowerCase()};
    final List<String> uniqueSubjects = <String>[];
    for (final String mapel in subjects) {
      final String clean = mapel.trim();
      if (clean.isEmpty) continue;
      if (seen.add(clean.toLowerCase())) {
        uniqueSubjects.add(clean);
      }
    }

    if (sessionCountsBySubject != null) {
      int countOf(String subject) =>
          sessionCountsBySubject![subject.toLowerCase()] ?? 0;

      uniqueSubjects.sort((String a, String b) {
        final int countA = countOf(a);
        final int countB = countOf(b);
        final bool aHasData = countA > 0;
        final bool bHasData = countB > 0;
        if (aHasData != bHasData) {
          return aHasData ? -1 : 1;
        }
        if (countA != countB) {
          return countB.compareTo(countA);
        }
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    } else {
      uniqueSubjects.sort(
        (String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()),
      );
    }

    return <String>[allOptionLabel, ...uniqueSubjects];
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double maxHeight =
        (screenHeight * 0.60).clamp(320.0, screenHeight * 0.78);
    final bool showCounts = sessionCountsBySubject != null;
    final List<String> orderedOptions = _buildOrderedOptions();

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.headingStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: _navyPrimary,
                          ),
                        ),
                        if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyStyle(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: _surfaceSoft,
                      foregroundColor: _navyPrimary,
                      minimumSize: const Size(36, 36),
                      padding: const EdgeInsets.all(6),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 0.8, color: _dividerColor),

            // Daftar flat list ramping dengan hairline divider
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: 4, bottom: 16),
                itemCount: orderedOptions.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 1,
                  thickness: 0.8,
                  color: _dividerColor,
                  indent: 52,
                  endIndent: 16,
                ),
                itemBuilder: (BuildContext context, int index) {
                  final String option = orderedOptions[index];
                  final bool isAllOption = index == 0;
                  final bool isSelected = _isSame(selectedSubject, option);
                  final int? count = !showCounts
                      ? null
                      : isAllOption
                          ? (totalSessionCount ?? 0)
                          : (sessionCountsBySubject![option.toLowerCase()] ?? 0);
                  final bool isZeroSubject =
                      showCounts && !isAllOption && (count ?? 0) == 0;

                  return Material(
                    color: isSelected ? _selectedBg : Colors.transparent,
                    child: InkWell(
                      onTap: () => _selectAndPop(context, option),
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          if (isSelected)
                            Positioned(
                              left: 0,
                              top: 8,
                              bottom: 8,
                              child: Container(
                                width: 3.5,
                                decoration: const BoxDecoration(
                                  color: _navyPrimary,
                                  borderRadius: BorderRadius.horizontal(
                                    right: Radius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 50),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                12,
                                16,
                                12,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isAllOption
                                        ? Icons.grid_view_rounded
                                        : Icons.menu_book_outlined,
                                    size: 18,
                                    color: isSelected
                                        ? _navyPrimary
                                        : (isZeroSubject
                                            ? AppTypography.inkHint
                                            : AppTypography.inkMuted),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      option,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.bodyStyle(
                                        fontSize: 13.5,
                                        fontWeight: isSelected
                                            ? FontWeight.w600
                                            : (isZeroSubject
                                                ? FontWeight.w400
                                                : FontWeight.w500),
                                        color: isSelected
                                            ? _navyPrimary
                                            : (isZeroSubject
                                                ? AppTypography.inkSecondary
                                                : AppTypography.inkBody),
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                  if (count != null) ...[
                                    const SizedBox(width: 10),
                                    if (isAllOption || count > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _badgeBg,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          '$count sesi',
                                          style: AppTypography.tabularNumStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: _accentBlue,
                                          ),
                                        ),
                                      )
                                    else
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        child: Text(
                                          '—',
                                          style: AppTypography.tabularNumStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                            color: AppTypography.inkHint,
                                          ),
                                        ),
                                      ),
                                  ],
                                  if (isSelected) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 18,
                                      color: _navyPrimary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tombol field 1 baris seragam untuk membuka [showSubjectPickerSheet].
class SubjectSelectorField extends StatelessWidget {
  static const Color _navyPrimary = Color(0xFF0B1F4B);

  final List<String> subjects;
  final String selectedSubject;
  final String allOptionLabel;
  final ValueChanged<String>? onChanged;
  final String? modalSubtitle;
  final Map<String, int>? sessionCountsBySubject;
  final int? totalSessionCount;
  final bool enabled;
  final Color fillColor;
  final double borderRadius;
  final Color borderColor;
  final Color iconColor;

  const SubjectSelectorField({
    super.key,
    required this.subjects,
    required this.selectedSubject,
    required this.allOptionLabel,
    required this.onChanged,
    this.modalSubtitle,
    this.sessionCountsBySubject,
    this.totalSessionCount,
    this.enabled = true,
    this.fillColor = Colors.white,
    this.borderRadius = 14,
    this.borderColor = const Color(0xFFE2E8F0),
    this.iconColor = const Color(0xFF1769D2),
  });

  @override
  Widget build(BuildContext context) {
    final bool canInteract = enabled && onChanged != null;
    return Material(
      color: fillColor,
      borderRadius: BorderRadius.circular(borderRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(borderRadius),
        onTap: !canInteract
            ? null
            : () async {
                FocusScope.of(context).unfocus();
                final String? picked = await showSubjectPickerSheet(
                  context: context,
                  subjects: subjects,
                  selectedSubject: selectedSubject,
                  allOptionLabel: allOptionLabel,
                  subtitle: modalSubtitle,
                  sessionCountsBySubject: sessionCountsBySubject,
                  totalSessionCount: totalSessionCount,
                );
                if (picked != null) {
                  onChanged?.call(picked);
                }
              },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Icon(
                Icons.menu_book_outlined,
                size: 18,
                color: enabled ? iconColor : AppTypography.inkHint,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  selectedSubject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: enabled ? _navyPrimary : AppTypography.inkMuted,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: canInteract ? _navyPrimary : AppTypography.inkHint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== MODE MULTI-SELECT (TAMBAH & EDIT PENGGUNA ADMIN) ====================

/// Membuka **Modal Bottom Sheet Pemilih Multi Mata Pelajaran (Material 3)**
/// terkelompok menjadi seksi `WAJIB` dan `PILIHAN`, dilengkapi pencarian tipis,
/// tombol header `+ Baru`, flat list ber-checkbox + hairline divider, dan footer sticky.
///
/// Mengembalikan daftar nama mata pelajaran terpilih saat pengguna menekan `Terapkan`,
/// atau `null` bila modal ditutup tanpa menerapkan perubahan.
Future<List<String>?> showMultiSubjectPickerSheet({
  required BuildContext context,
  required List<SubjectItem> subjects,
  required Iterable<String> selectedSubjects,
  Future<SubjectItem?> Function(String nama, String kategori)? onAddNewSubject,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    constraints: const BoxConstraints(maxWidth: 520),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (BuildContext sheetContext) {
      return _MultiSubjectPickerModal(
        initialSubjects: subjects,
        initialSelected: selectedSubjects,
        onAddNewSubject: onAddNewSubject,
      );
    },
  );
}

class _MultiSubjectPickerModal extends StatefulWidget {
  final List<SubjectItem> initialSubjects;
  final Iterable<String> initialSelected;
  final Future<SubjectItem?> Function(String nama, String kategori)?
      onAddNewSubject;

  const _MultiSubjectPickerModal({
    required this.initialSubjects,
    required this.initialSelected,
    required this.onAddNewSubject,
  });

  @override
  State<_MultiSubjectPickerModal> createState() =>
      _MultiSubjectPickerModalState();
}

class _MultiSubjectPickerModalState extends State<_MultiSubjectPickerModal> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _selectedBg = Color(0xFFF0F5FF);
  static const Color _surfaceSoft = Color(0xFFF4F7FB);
  static const Color _dividerColor = Color(0xFFE8EEF5);

  final TextEditingController _searchCtrl = TextEditingController();
  late List<SubjectItem> _subjects;
  late Map<String, String> _selectedByLower;
  String _query = '';
  bool _isAddingSubject = false;

  @override
  void initState() {
    super.initState();
    _subjects = _dedupeSubjects(widget.initialSubjects);
    _selectedByLower = <String, String>{};
    for (final String s in widget.initialSelected) {
      final String clean = s.trim();
      if (clean.isEmpty) continue;
      final String lower = clean.toLowerCase();
      final int existingIdx =
          _subjects.indexWhere((item) => item.nama.toLowerCase() == lower);
      if (existingIdx != -1) {
        _selectedByLower[lower] = _subjects[existingIdx].nama;
      } else {
        _subjects.add(
          SubjectItem(id: '', nama: clean, kategori: 'Pilihan'),
        );
        _selectedByLower[lower] = clean;
      }
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<SubjectItem> _dedupeSubjects(List<SubjectItem> raw) {
    final Map<String, SubjectItem> map = <String, SubjectItem>{};
    for (final SubjectItem item in raw) {
      final String clean = item.nama.trim();
      if (clean.isEmpty) continue;
      map.putIfAbsent(clean.toLowerCase(), () => item);
    }
    return map.values.toList();
  }

  void _toggleSubject(String nama) {
    HapticFeedback.selectionClick();
    final String lower = nama.trim().toLowerCase();
    setState(() {
      if (_selectedByLower.containsKey(lower)) {
        _selectedByLower.remove(lower);
      } else {
        _selectedByLower[lower] = nama.trim();
      }
    });
  }

  Future<void> _openAddSubjectDialog() async {
    if (_isAddingSubject) return;
    final TextEditingController nameCtrl = TextEditingController();
    String selectedCategory = 'Pilihan';
    String? inlineError;

    final ({String nama, String kategori})? result =
        await showDialog<({String nama, String kategori})>(
      context: context,
      builder: (BuildContext dialogCtx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: Text(
                'Mata Pelajaran Baru',
                style: AppTypography.headingStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _navyPrimary,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    style: AppTypography.bodyStyle(
                      fontSize: 13.5,
                      color: AppTypography.inkBody,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Nama mata pelajaran',
                      hintStyle: AppTypography.bodyStyle(
                        fontSize: 13.5,
                        color: AppTypography.inkHint,
                      ),
                      errorText: inlineError,
                      filled: true,
                      fillColor: _surfaceSoft,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFDCE5F2)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFDCE5F2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _navyPrimary,
                          width: 1.5,
                        ),
                      ),
                    ),
                    onChanged: (_) {
                      if (inlineError != null) {
                        setDialogState(() => inlineError = null);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final String cat in const <String>[
                        'Wajib',
                        'Pilihan',
                      ]) ...[
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () =>
                                setDialogState(() => selectedCategory = cat),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selectedCategory == cat
                                    ? _selectedBg
                                    : _surfaceSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selectedCategory == cat
                                      ? _navyPrimary
                                      : const Color(0xFFDCE5F2),
                                  width: selectedCategory == cat ? 1.4 : 1.0,
                                ),
                              ),
                              child: Text(
                                cat,
                                style: AppTypography.headingStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: selectedCategory == cat
                                      ? _navyPrimary
                                      : AppTypography.inkMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (cat == 'Wajib') const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text(
                    'Batal',
                    style: AppTypography.headingStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTypography.inkMuted,
                    ),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _navyPrimary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    final String clean = nameCtrl.text.trim();
                    if (clean.length < 2) {
                      setDialogState(() {
                        inlineError = 'Nama minimal 2 karakter';
                      });
                      return;
                    }
                    Navigator.of(dialogCtx).pop((
                      nama: clean,
                      kategori: selectedCategory,
                    ));
                  },
                  child: Text(
                    'Simpan',
                    style: AppTypography.headingStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    if (result == null || !mounted) return;

    final String cleanLower = result.nama.toLowerCase();
    final int existingIndex =
        _subjects.indexWhere((s) => s.nama.toLowerCase() == cleanLower);
    if (existingIndex != -1) {
      setState(() {
        _selectedByLower[cleanLower] = _subjects[existingIndex].nama;
        _searchCtrl.clear();
        _query = '';
      });
      return;
    }

    setState(() => _isAddingSubject = true);
    SubjectItem created = SubjectItem(
      id: '',
      nama: result.nama,
      kategori: result.kategori,
    );

    if (widget.onAddNewSubject != null) {
      try {
        final SubjectItem? saved =
            await widget.onAddNewSubject!(result.nama, result.kategori);
        if (saved != null) created = saved;
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _isAddingSubject = false;
      _subjects.add(created);
      _selectedByLower[created.nama.toLowerCase()] = created.nama;
      _searchCtrl.clear();
      _query = '';
    });
  }

  void _applyAndClose() {
    HapticFeedback.selectionClick();
    final List<String> sorted = _selectedByLower.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    Navigator.of(context).pop(sorted);
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double keyboardBottom = MediaQuery.viewInsetsOf(context).bottom;
    final double maxSheetHeight =
        (screenHeight * 0.75).clamp(380.0, screenHeight * 0.88);

    final String q = _query.trim().toLowerCase();
    final List<SubjectItem> wajibList = <SubjectItem>[];
    final List<SubjectItem> pilihanList = <SubjectItem>[];

    for (final SubjectItem item in _subjects) {
      if (q.isNotEmpty && !item.nama.toLowerCase().contains(q)) continue;
      if (item.kategori.trim().toLowerCase() == 'wajib') {
        wajibList.add(item);
      } else {
        pilihanList.add(item);
      }
    }

    wajibList.sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));
    pilihanList
        .sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));

    final int selectedCount = _selectedByLower.length;
    final bool hasResults = wajibList.isNotEmpty || pilihanList.isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardBottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),

            // Header: Judul + Tombol `+ Baru` + Tutup
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mata Pelajaran',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.headingStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: _navyPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isAddingSubject ? null : _openAddSubjectDialog,
                    style: TextButton.styleFrom(
                      foregroundColor: _accentBlue,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      '+ Baru',
                      style: AppTypography.headingStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _accentBlue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: _surfaceSoft,
                      foregroundColor: _navyPrimary,
                      minimumSize: const Size(36, 36),
                      padding: const EdgeInsets.all(6),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),

            // Kotak cari tipis
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (String value) => setState(() => _query = value),
                style: AppTypography.bodyStyle(
                  fontSize: 13.5,
                  color: AppTypography.inkBody,
                  height: 1.3,
                ),
                decoration: InputDecoration(
                  hintText: 'Cari mata pelajaran...',
                  hintStyle: AppTypography.bodyStyle(
                    fontSize: 13.5,
                    color: AppTypography.inkHint,
                    height: 1.3,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: AppTypography.inkMuted,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Hapus pencarian',
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppTypography.inkMuted,
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: _surfaceSoft,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDCE5F2)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDCE5F2)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: _navyPrimary,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, thickness: 0.8, color: _dividerColor),

            // Flat list terkelompok (WAJIB & PILIHAN)
            Flexible(
              child: !hasResults
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 28,
                      ),
                      child: Text(
                        'Mata pelajaran tidak ditemukan.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyStyle(
                          fontSize: 13,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(top: 6, bottom: 12),
                      children: [
                        if (wajibList.isNotEmpty) ...[
                          _buildSectionHeader('WAJIB', wajibList.length),
                          ..._buildSectionRows(wajibList),
                        ],
                        if (pilihanList.isNotEmpty) ...[
                          if (wajibList.isNotEmpty) const SizedBox(height: 8),
                          _buildSectionHeader('PILIHAN', pilihanList.length),
                          ..._buildSectionRows(pilihanList),
                        ],
                      ],
                    ),
            ),

            // Footer Sticky (SafeArea)
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: _dividerColor, width: 1),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(
                    children: [
                      if (selectedCount > 0)
                        TextButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedByLower.clear());
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: AppTypography.inkMuted,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          child: Text(
                            'Reset',
                            style: AppTypography.headingStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ),
                      const Spacer(),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _navyPrimary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(124, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _applyAndClose,
                        child: Text(
                          selectedCount > 0
                              ? 'Terapkan ($selectedCount)'
                              : 'Terapkan',
                          style: AppTypography.tabularNumStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            useDisplayFont: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String label, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 6),
      child: Row(
        children: [
          Text(
            label,
            style: AppTypography.headingStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTypography.inkMuted,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: AppTypography.tabularNumStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTypography.inkHint,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSectionRows(List<SubjectItem> items) {
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < items.length; i++) {
      final SubjectItem item = items[i];
      final bool isSelected =
          _selectedByLower.containsKey(item.nama.toLowerCase());
      rows.add(
        Material(
          color: isSelected ? _selectedBg : Colors.transparent,
          child: InkWell(
            onTap: () => _toggleSubject(item.nama),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
                child: Row(
                  children: [
                    Checkbox(
                      value: isSelected,
                      onChanged: (_) => _toggleSubject(item.nama),
                      activeColor: _navyPrimary,
                      checkColor: Colors.white,
                      side: const BorderSide(
                        color: Color(0xFFCBD5E1),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(5),
                      ),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        item.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyStyle(
                          fontSize: 13.5,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: isSelected
                              ? _navyPrimary
                              : AppTypography.inkBody,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      if (i < items.length - 1) {
        rows.add(
          const Divider(
            height: 1,
            thickness: 0.8,
            color: _dividerColor,
            indent: 52,
            endIndent: 16,
          ),
        );
      }
    }
    return rows;
  }
}
