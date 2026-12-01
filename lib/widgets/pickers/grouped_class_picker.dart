import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_typography.dart';
import '../common/class_level_filter.dart';

/// Nilai baku opsi "Semua Kelas" saat mode filter (`allowAllOption: true`).
const String kAllClassesOptionValue = 'Semua Kelas';

/// Grup kelas yang telah dikelompokkan secara dinamis berdasarkan tingkat.
class GroupedClassSection {
  final String title;
  final List<String> classes;

  const GroupedClassSection({
    required this.title,
    required this.classes,
  });
}

/// Helper murni untuk mengelompokkan daftar kelas Firestore secara dinamis
/// ke dalam `Tingkat X`, `Tingkat XI`, `Tingkat XII`, dan `Lainnya` (bila ada).
class GroupedClassHelper {
  GroupedClassHelper._();

  // Urutan XII -> XI -> X agar Kelas XI/XII tidak pernah salah masuk ke Tingkat X.
  static final RegExp _tingkatRegex = RegExp(
    r'^(?:kelas\s+)?(xii|xi|x)(?:$|[\-\s_])',
    caseSensitive: false,
  );
  static final RegExp _naturalTokenRegex = RegExp(r'(\d+|\D+)');

  static List<GroupedClassSection> groupClasses(List<String> rawClasses) {
    final List<String> tingkatX = <String>[];
    final List<String> tingkatXI = <String>[];
    final List<String> tingkatXII = <String>[];
    final List<String> lainnya = <String>[];
    final Set<String> seenLower = <String>{};

    for (final String raw in rawClasses) {
      final String clean = ClassLevelFilterHelper.normalizeLegacyClassName(raw);
      if (clean.isEmpty || clean == '-') continue;
      if (!seenLower.add(clean.toLowerCase())) continue;

      final RegExpMatch? match = _tingkatRegex.firstMatch(clean);
      final String? tingkat = match?.group(1)?.toUpperCase();
      switch (tingkat) {
        case 'X':
          tingkatX.add(clean);
          break;
        case 'XI':
          tingkatXI.add(clean);
          break;
        case 'XII':
          tingkatXII.add(clean);
          break;
        default:
          lainnya.add(clean);
          break;
      }
    }

    tingkatX.sort(compareNatural);
    tingkatXI.sort(compareNatural);
    tingkatXII.sort(compareNatural);
    lainnya.sort(compareNatural);

    return <GroupedClassSection>[
      if (tingkatX.isNotEmpty)
        GroupedClassSection(title: 'Tingkat X', classes: tingkatX),
      if (tingkatXI.isNotEmpty)
        GroupedClassSection(title: 'Tingkat XI', classes: tingkatXI),
      if (tingkatXII.isNotEmpty)
        GroupedClassSection(title: 'Tingkat XII', classes: tingkatXII),
      if (lainnya.isNotEmpty)
        GroupedClassSection(title: 'Lainnya', classes: lainnya),
    ];
  }

  /// Pembanding alfabetis alami (mis. `Kelas X-A < Kelas X-B`, `Kelas X-2 < Kelas X-10`).
  static int compareNatural(String a, String b) {
    final List<String> tokensA = _naturalTokenRegex
        .allMatches(a.trim().toLowerCase())
        .map((m) => m.group(0)!)
        .toList();
    final List<String> tokensB = _naturalTokenRegex
        .allMatches(b.trim().toLowerCase())
        .map((m) => m.group(0)!)
        .toList();

    final int minLen =
        tokensA.length < tokensB.length ? tokensA.length : tokensB.length;
    for (int i = 0; i < minLen; i++) {
      final String ta = tokensA[i];
      final String tb = tokensB[i];
      if (ta == tb) continue;

      final int? numA = int.tryParse(ta);
      final int? numB = int.tryParse(tb);
      if (numA != null && numB != null) {
        final int numCmp = numA.compareTo(numB);
        if (numCmp != 0) return numCmp;
      }
      final int textCmp = ta.compareTo(tb);
      if (textCmp != 0) return textCmp;
    }
    return tokensA.length.compareTo(tokensB.length);
  }
}

/// Membuka **Modal Bottom Sheet Tergrup (Material 3)** untuk memilih kelas
/// berdasarkan tingkat (`Tingkat X`, `Tingkat XI`, `Tingkat XII`, dan `Lainnya`).
///
/// Mengembalikan nama kelas terpilih (atau `allOptionLabel` saat `allowAllOption: true`),
/// atau `null` bila pengguna menutup sheet tanpa memilih.
Future<String?> showGroupedClassPicker({
  required BuildContext context,
  required List<String> classes,
  String? selectedClass,
  bool allowAllOption = false,
  String allOptionLabel = kAllClassesOptionValue,
  String title = 'Pilih Kelas',
  String subtitle = 'Dikelompokkan berdasarkan tingkat',
}) {
  final List<GroupedClassSection> sections =
      GroupedClassHelper.groupClasses(classes);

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
      return _GroupedClassPickerSheet(
        sections: sections,
        selectedClass: selectedClass,
        allowAllOption: allowAllOption,
        allOptionLabel: allOptionLabel,
        title: title,
        subtitle: subtitle,
      );
    },
  );
}

class _GroupedClassPickerSheet extends StatelessWidget {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _chipBg = Color(0xFFF4F7FB);
  static const Color _chipBorder = Color(0xFFDCE5F2);

  final List<GroupedClassSection> sections;
  final String? selectedClass;
  final bool allowAllOption;
  final String allOptionLabel;
  final String title;
  final String subtitle;

  const _GroupedClassPickerSheet({
    required this.sections,
    required this.selectedClass,
    required this.allowAllOption,
    required this.allOptionLabel,
    required this.title,
    required this.subtitle,
  });

  bool _isSameOption(String? a, String b) {
    final String normA =
        ClassLevelFilterHelper.normalizeLegacyClassName(a ?? '').toLowerCase();
    final String normB =
        ClassLevelFilterHelper.normalizeLegacyClassName(b).toLowerCase();
    return normA == normB;
  }

  void _selectAndClose(BuildContext context, String value) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final double maxSheetHeight = MediaQuery.sizeOf(context).height * 0.82;
    final bool isAllSelected = allowAllOption &&
        ((selectedClass == null || selectedClass!.trim().isEmpty) ||
            _isSameOption(selectedClass, allOptionLabel));

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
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

            // Header Modal
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.sectionTitle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: _navyPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.supporting(
                            fontSize: 12.5,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: _chipBg,
                      foregroundColor: _navyPrimary,
                      minimumSize: const Size(36, 36),
                      padding: const EdgeInsets.all(6),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE8EEF6)),

            // Konten Daftar Grup Tingkat (scrollable bila banyak rombel)
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Opsi Opsional "Semua Kelas" untuk mode filter
                    if (allowAllOption) ...[
                      Material(
                        color: isAllSelected ? _navyPrimary : _chipBg,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _selectAndClose(context, allOptionLabel),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isAllSelected
                                    ? _navyPrimary
                                    : _chipBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  isAllSelected
                                      ? Icons.check_rounded
                                      : Icons.grid_view_rounded,
                                  size: 16,
                                  color: isAllSelected
                                      ? Colors.white
                                      : _accentBlue,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    allOptionLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: isAllSelected
                                          ? FontWeight.bold
                                          : FontWeight.w600,
                                      color: isAllSelected
                                          ? Colors.white
                                          : _navyPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    if (sections.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: _chipBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _chipBorder),
                        ),
                        child: const Text(
                          'Belum ada data kelas tersedia.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      )
                    else
                      for (int i = 0; i < sections.length; i++) ...[
                        _buildSectionBlock(context, sections[i]),
                        if (i < sections.length - 1) const SizedBox(height: 18),
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionBlock(
    BuildContext context,
    GroupedClassSection section,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Grup: Judul Tingkat di kiri, Badge Jumlah Rombel di kanan
        Row(
          children: [
            Expanded(
              child: Text(
                section.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.primaryInfo(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: _navyPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${section.classes.length} Rombel',
                style: AppTypography.clockStatus(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _accentBlue,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Grid 3 kolom adaptif agar Kelas X-A, X-B, X-C sejajar rapi dalam 1 baris
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            const double spacing = 8;
            final int columns = constraints.maxWidth < 260 ? 2 : 3;
            final double tileWidth =
                (constraints.maxWidth - (spacing * (columns - 1))) / columns;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: section.classes.map((String className) {
                final bool isSelected = _isSameOption(selectedClass, className);
                return SizedBox(
                  width: tileWidth,
                  child: Material(
                    color: isSelected ? _navyPrimary : _chipBg,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _selectAndClose(context, className),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? _navyPrimary : _chipBorder,
                            width: isSelected ? 1.4 : 1.0,
                          ),
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (isSelected) ...[
                                  const Icon(
                                    Icons.check_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  className,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? Colors.white
                                        : _navyPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

/// Field pemicu 1 baris bergaya VELORA (outlined modern dengan label melayang/atas,
/// ikon kelas di kiri, nilai terpilih tebal, dan chevron di kanan) yang membuka
/// [showGroupedClassPicker] saat diketuk. Mendukung [validator] untuk penggunaan
/// di dalam [Form] maupun mandiri sebagai filter halaman.
class GroupedClassSelectorField extends StatelessWidget {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _softBg = Color(0xFFF3F6FC);
  static const Color _dangerRed = Color(0xFFDC2626);

  final List<String> classes;
  final String? selectedClass;
  final ValueChanged<String>? onChanged;
  final String labelText;
  final String hintText;
  final bool allowAllOption;
  final String allOptionLabel;
  final String modalTitle;
  final String modalSubtitle;
  final bool enabled;
  final String? Function(String?)? validator;
  final Color fillColor;
  final double borderRadius;
  final EdgeInsetsGeometry contentPadding;

  const GroupedClassSelectorField({
    super.key,
    required this.classes,
    required this.selectedClass,
    required this.onChanged,
    this.labelText = 'Pilih Kelas',
    this.hintText = 'Pilih kelas',
    this.allowAllOption = false,
    this.allOptionLabel = kAllClassesOptionValue,
    this.modalTitle = 'Pilih Kelas',
    this.modalSubtitle = 'Dikelompokkan berdasarkan tingkat',
    this.enabled = true,
    this.validator,
    this.fillColor = _softBg,
    this.borderRadius = 12,
    this.contentPadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 12,
    ),
  });

  @override
  Widget build(BuildContext context) {
    final String? normalizedInitial = selectedClass == null
        ? null
        : (allowAllOption &&
                selectedClass!.trim().toLowerCase() ==
                    allOptionLabel.trim().toLowerCase()
            ? selectedClass
            : ClassLevelFilterHelper.normalizeLegacyClassName(selectedClass!));

    return _GroupedClassFormField(
      initialValue: normalizedInitial,
      validator: validator,
      enabled: enabled,
      builder: (FormFieldState<String> field) {
        final String currentVal = (field.value ?? '').trim();
        final bool hasValue = currentVal.isNotEmpty;
        final bool canInteract =
            enabled && onChanged != null && (classes.isNotEmpty || allowAllOption);
        final bool hasError = field.hasError;

        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(borderRadius),
            onTap: !canInteract
                ? null
                : () async {
                    FocusScope.of(context).unfocus();
                    final String? picked = await showGroupedClassPicker(
                      context: context,
                      classes: classes,
                      selectedClass: hasValue ? currentVal : null,
                      allowAllOption: allowAllOption,
                      allOptionLabel: allOptionLabel,
                      title: modalTitle,
                      subtitle: modalSubtitle,
                    );
                    if (picked != null) {
                      field.didChange(picked);
                      onChanged?.call(picked);
                    }
                  },
            child: InputDecorator(
              isEmpty: !hasValue,
              decoration: InputDecoration(
                labelText: labelText,
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF475569),
                ),
                floatingLabelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: hasError ? _dangerRed : _navyPrimary,
                ),
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixIcon: Icon(
                  Icons.class_outlined,
                  size: 18,
                  color: enabled ? _navyPrimary : const Color(0xFF94A3B8),
                ),
                suffixIcon: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 22,
                  color: canInteract ? _navyPrimary : const Color(0xFF94A3B8),
                ),
                filled: true,
                fillColor: fillColor,
                isDense: true,
                errorText: field.errorText,
                errorMaxLines: 2,
                errorStyle: const TextStyle(
                  color: _dangerRed,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
                contentPadding: contentPadding,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(borderRadius),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(borderRadius),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(borderRadius),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(borderRadius),
                  borderSide: const BorderSide(color: _dangerRed, width: 1.4),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(borderRadius),
                  borderSide: const BorderSide(color: _dangerRed, width: 1.8),
                ),
              ),
              child: Text(
                hasValue ? currentVal : hintText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: hasValue ? FontWeight.bold : FontWeight.w500,
                  color: hasValue
                      ? (enabled ? _navyPrimary : const Color(0xFF64748B))
                      : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GroupedClassFormField extends FormField<String> {
  const _GroupedClassFormField({
    required super.builder,
    super.initialValue,
    super.validator,
    super.enabled = true,
  });

  @override
  FormFieldState<String> createState() => _GroupedClassFormFieldState();
}

class _GroupedClassFormFieldState extends FormFieldState<String> {
  @override
  void didUpdateWidget(covariant _GroupedClassFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue &&
        widget.initialValue != value) {
      setValue(widget.initialValue);
    }
  }
}

/// Membuka **Modal Bottom Sheet Multi-Pilih Kelas Tergrup (Material 3)**
/// menggunakan pengelompokan dinamis `GroupedClassHelper.groupClasses` (`Tingkat X`,
/// `Tingkat XI`, `Tingkat XII`, dan `Lainnya` bila ada), grid 3 kolom sama lebar,
/// tombol `Pilih semua` / `Hapus` per tingkat, serta footer sticky `Reset` & `Terapkan`.
///
/// Mengembalikan daftar nama kelas terpilih saat pengguna menekan `Terapkan`,
/// atau `null` bila modal ditutup tanpa menerapkan perubahan.
Future<List<String>?> showMultiGroupedClassPicker({
  required BuildContext context,
  required List<String> classes,
  required Iterable<String> selectedClasses,
  String title = 'Kelas Mengajar',
  String subtitle = 'Dikelompokkan berdasarkan tingkat',
}) {
  final List<String> normalizedSelected = selectedClasses
      .map(ClassLevelFilterHelper.normalizeLegacyClassName)
      .where((c) => c.isNotEmpty && c != '-')
      .toSet()
      .toList();
  final List<String> mergedClasses = <String>[
    ...classes,
    ...normalizedSelected,
  ];
  final List<GroupedClassSection> sections =
      GroupedClassHelper.groupClasses(mergedClasses);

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
      return _MultiGroupedClassPickerSheet(
        sections: sections,
        initialSelected: normalizedSelected,
        title: title,
        subtitle: subtitle,
      );
    },
  );
}

class _MultiGroupedClassPickerSheet extends StatefulWidget {
  final List<GroupedClassSection> sections;
  final Iterable<String> initialSelected;
  final String title;
  final String subtitle;

  const _MultiGroupedClassPickerSheet({
    required this.sections,
    required this.initialSelected,
    required this.title,
    required this.subtitle,
  });

  @override
  State<_MultiGroupedClassPickerSheet> createState() =>
      _MultiGroupedClassPickerSheetState();
}

class _MultiGroupedClassPickerSheetState
    extends State<_MultiGroupedClassPickerSheet> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _chipBg = Color(0xFFF4F7FB);
  static const Color _chipBorder = Color(0xFFDCE5F2);
  static const Color _dividerColor = Color(0xFFE8EEF5);

  late Map<String, String> _selectedByLower;
  ClassLevelFilter _activeLevel = ClassLevelFilter.all;

  List<String> get _allClasses => <String>[
        for (final GroupedClassSection sec in widget.sections) ...sec.classes,
      ];

  List<String> get _visibleClasses =>
      ClassLevelFilterHelper.filterClasses(_allClasses, _activeLevel);

  List<GroupedClassSection> get _visibleSections {
    if (_activeLevel == ClassLevelFilter.all) return widget.sections;
    final List<String> filtered = _visibleClasses;
    if (filtered.isEmpty) return const <GroupedClassSection>[];
    return <GroupedClassSection>[
      GroupedClassSection(
        title: ClassLevelFilterHelper.sectionTitleFor(_activeLevel),
        classes: filtered,
      ),
    ];
  }

  void _selectAllVisible(List<String> targetClasses) {
    if (targetClasses.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      for (final String cls in targetClasses) {
        _selectedByLower[cls.trim().toLowerCase()] = cls;
      }
    });
  }

  void _clearVisible(List<String> targetClasses) {
    if (targetClasses.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      for (final String cls in targetClasses) {
        _selectedByLower.remove(cls.trim().toLowerCase());
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final Map<String, String> canonicalByLower = <String, String>{};
    for (final GroupedClassSection sec in widget.sections) {
      for (final String cls in sec.classes) {
        canonicalByLower[cls.trim().toLowerCase()] = cls;
      }
    }

    _selectedByLower = <String, String>{};
    for (final String raw in widget.initialSelected) {
      final String clean = raw.trim();
      if (clean.isEmpty) continue;
      final String lower = clean.toLowerCase();
      _selectedByLower[lower] = canonicalByLower[lower] ?? clean;
    }
  }

  void _toggleClass(String className) {
    HapticFeedback.selectionClick();
    final String lower = className.trim().toLowerCase();
    setState(() {
      if (_selectedByLower.containsKey(lower)) {
        _selectedByLower.remove(lower);
      } else {
        _selectedByLower[lower] = className;
      }
    });
  }

  void _toggleSection(GroupedClassSection section, bool allSelected) {
    HapticFeedback.selectionClick();
    setState(() {
      if (allSelected) {
        for (final String cls in section.classes) {
          _selectedByLower.remove(cls.trim().toLowerCase());
        }
      } else {
        for (final String cls in section.classes) {
          _selectedByLower[cls.trim().toLowerCase()] = cls;
        }
      }
    });
  }

  void _applyAndClose() {
    HapticFeedback.selectionClick();
    final List<String> ordered = <String>[];
    final Set<String> added = <String>{};
    for (final GroupedClassSection sec in widget.sections) {
      for (final String cls in sec.classes) {
        final String lower = cls.trim().toLowerCase();
        if (_selectedByLower.containsKey(lower) && added.add(lower)) {
          ordered.add(cls);
        }
      }
    }
    for (final MapEntry<String, String> entry in _selectedByLower.entries) {
      if (added.add(entry.key)) {
        ordered.add(entry.value);
      }
    }
    Navigator.of(context).pop(ordered);
  }

  @override
  Widget build(BuildContext context) {
    final double maxSheetHeight = MediaQuery.sizeOf(context).height * 0.80;
    final int selectedCount = _selectedByLower.length;
    final List<String> allClasses = _allClasses;
    final List<String> visibleClasses = _visibleClasses;
    final List<GroupedClassSection> visibleSections = _visibleSections;
    final int selectedInFilterCount = visibleClasses
        .where((c) => _selectedByLower.containsKey(c.trim().toLowerCase()))
        .length;
    final bool allVisibleSelected = visibleClasses.isNotEmpty &&
        selectedInFilterCount == visibleClasses.length;
    final bool hasAnyVisibleSelected = selectedInFilterCount > 0;

    return ConstrainedBox(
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

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.sectionTitle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: _navyPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: AppTypography.inkMuted,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: _chipBg,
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

          // Filter Tingkat Kelas (`ClassLevelSegmentedFilter`) + Aksi Cepat (`Pilih Semua` / `Reset`)
          if (allClasses.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: ClassLevelSegmentedFilter(
                classes: allClasses,
                selectedLevel: _activeLevel,
                showAllLevelsWhenEmpty: true,
                onChanged: (ClassLevelFilter next) {
                  setState(() => _activeLevel = next);
                },
              ),
            ),
            if (visibleClasses.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 14, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${ClassLevelFilterHelper.sectionTitleFor(_activeLevel)} • $selectedInFilterCount/${visibleClasses.length} dipilih',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.clockStatus(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    ),
                    if (!allVisibleSelected)
                      TextButton(
                        onPressed: () => _selectAllVisible(visibleClasses),
                        style: TextButton.styleFrom(
                          foregroundColor: _accentBlue,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Pilih Semua',
                          style: AppTypography.button(
                            fontSize: 12,
                            color: _accentBlue,
                          ),
                        ),
                      ),
                    if (hasAnyVisibleSelected)
                      TextButton(
                        onPressed: () => _clearVisible(visibleClasses),
                        style: TextButton.styleFrom(
                          foregroundColor: AppTypography.inkMuted,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Reset',
                          style: AppTypography.button(
                            fontSize: 12,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],

          // Daftar grup tingkat (grid 3 kolom sama lebar)
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: visibleSections.isEmpty
                  ? Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: _chipBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _chipBorder),
                      ),
                      child: Text(
                        allClasses.isEmpty
                            ? 'Belum ada data kelas tersedia.'
                            : 'Belum ada kelas pada ${ClassLevelFilterHelper.labelFor(_activeLevel)}.',
                        textAlign: TextAlign.center,
                        style: AppTypography.supporting(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < visibleSections.length; i++) ...[
                          _buildMultiSectionBlock(
                            visibleSections[i],
                            showSectionHeader:
                                _activeLevel == ClassLevelFilter.all,
                          ),
                          if (i < visibleSections.length - 1)
                            const SizedBox(height: 18),
                        ],
                      ],
                    ),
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
    );
  }

  Widget _buildMultiSectionBlock(
    GroupedClassSection section, {
    bool showSectionHeader = true,
  }) {
    final bool allSelected = section.classes.isNotEmpty &&
        section.classes
            .every((c) => _selectedByLower.containsKey(c.trim().toLowerCase()));

    final List<Widget> gridRows = <Widget>[];
    for (int start = 0; start < section.classes.length; start += 3) {
      final List<Widget> cells = <Widget>[];
      for (int col = 0; col < 3; col++) {
        final int idx = start + col;
        if (col > 0) cells.add(const SizedBox(width: 8));
        if (idx < section.classes.length) {
          cells.add(Expanded(child: _buildClassGridTile(section.classes[idx])));
        } else {
          cells.add(const Expanded(child: SizedBox.shrink()));
        }
      }
      gridRows.add(Row(children: cells));
      if (start + 3 < section.classes.length) {
        gridRows.add(const SizedBox(height: 8));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showSectionHeader) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  section.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.primaryInfo(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _navyPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _toggleSection(section, allSelected),
                style: TextButton.styleFrom(
                  foregroundColor:
                      allSelected ? AppTypography.inkMuted : _accentBlue,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  allSelected ? 'Hapus' : 'Pilih semua',
                  style: AppTypography.button(
                    fontSize: 12,
                    color: allSelected ? AppTypography.inkMuted : _accentBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        ...gridRows,
      ],
    );
  }

  Widget _buildClassGridTile(String className) {
    final bool isSelected =
        _selectedByLower.containsKey(className.trim().toLowerCase());
    return Material(
      color: isSelected ? _navyPrimary : _chipBg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _toggleClass(className),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? _navyPrimary : _chipBorder,
              width: isSelected ? 1.4 : 1.0,
            ),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSelected) ...[
                    const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    className,
                    maxLines: 1,
                    style: AppTypography.bodyStyle(
                      fontSize: 12.5,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w600,
                      color: isSelected ? Colors.white : _navyPrimary,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
