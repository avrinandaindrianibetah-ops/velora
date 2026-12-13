import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_typography.dart';

/// Filter tingkat kelas standar SMA Negeri 2 Tondano (`Semua`, `X`, `XI`, `XII`).
enum ClassLevelFilter {
  all,
  x,
  xi,
  xii,
}

/// Helper terpusat untuk parsing, penyaringan, penghitungan, dan label ringkas tingkat kelas.
///
/// Mencocokkan awalan **`XII`** terlebih dahulu sebelum **`XI`** dan **`X`**
/// agar nama kelas seperti `Kelas XII-A` atau `XI-B` tidak pernah tertukar.
class ClassLevelFilterHelper {
  ClassLevelFilterHelper._();

  // Urutan wajib: xii -> xi -> x agar XII/XI tidak tertangkap sebagai X.
  static final RegExp _levelPrefixRegex = RegExp(
    r'^(?:kelas\s+)?(xii|xi|x)(?:$|[\-\s_])',
    caseSensitive: false,
  );
  static final RegExp _leadingKelasRegex = RegExp(
    r'^kelas\s+',
    caseSensitive: false,
  );
  static final RegExp _legacyClassXRegex = RegExp(
    r'^(?:kelas\s+)?x(?:[\-\s]*|[\-\s]+[abc])$',
    caseSensitive: false,
  );
  static final RegExp _naturalTokenRegex = RegExp(r'(\d+|\D+)');

  /// Menormalisasi data historis lama Tingkat X (`Kelas X-A`, `Kelas X-B`, `Kelas X-C`,
  /// `X-A`, `X-B`, `X-C`, `X`) menjadi **`Kelas X`** agar dropdown maupun filter
  /// tidak pernah melempar *assertion error* (`DropdownButton value not in items`).
  static String normalizeLegacyClassName(String raw) {
    final String clean = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty || clean == '-') return clean;
    if (_legacyClassXRegex.hasMatch(clean)) {
      return 'Kelas X';
    }
    return clean;
  }

  /// Mengembalikan nilai terpilih yang aman untuk `DropdownButton` / `DropdownButtonFormField`:
  /// - Otomatis menormalisasi nilai lama (`Kelas X-A`/`X-B`/`X-C`) ke **`Kelas X`**.
  /// - Jika tetap tidak ditemukan dalam [availableItems], mengembalikan [fallback] (atau `null`)
  ///   sehingga dropdown tidak pernah mengalami *assertion error*.
  static String? safeDropdownValue(
    String? rawValue,
    Iterable<String> availableItems, {
    String? fallback,
  }) {
    final List<String> items = availableItems.toList();
    if (items.isEmpty) return fallback;
    final String clean = (rawValue ?? '').trim();
    if (clean.isEmpty) {
      if (fallback != null && items.contains(fallback)) return fallback;
      return null;
    }
    if (items.contains(clean)) return clean;

    final String normalized = normalizeLegacyClassName(clean);
    if (items.contains(normalized)) return normalized;

    final String normLower = normalized.toLowerCase();
    for (final String item in items) {
      if (item.trim().toLowerCase() == normLower) return item;
    }
    if (fallback != null && items.contains(fallback)) return fallback;
    return null;
  }

  /// Mengembalikan label pendek khusus tampilan UI tanpa awalan `"Kelas "`
  /// dan tanpa tanda `-` menggantung:
  /// - `"Kelas X"` / `"X"` / `"Kelas X-A"` -> `"X"`
  /// - `"Kelas XI-A"` -> `"XI-A"`
  /// - `"Kelas XII-C"` -> `"XII-C"`
  static String shortClassLabel(String raw) {
    final String clean = normalizeLegacyClassName(raw);
    if (clean.isEmpty || clean == '-') return '-';
    String shortened = clean.replaceFirst(_leadingKelasRegex, '').trim();
    shortened = shortened.replaceAll(RegExp(r'^[\-\s]+|[\-\s]+$'), '');
    return shortened.isNotEmpty ? shortened : clean;
  }

  /// Mengembalikan tingkat (`x`, `xi`, `xii`) dari nama kelas, atau `null` jika tidak cocok.
  /// Mengenali `"Kelas X"` dan `"X"` secara akurat sebagai tingkat `X`
  /// (mencocokkan `XII` lalu `XI` sebelum `X`).
  static ClassLevelFilter? parseLevel(String rawClassName) {
    final String clean = rawClassName.trim();
    if (clean.isEmpty || clean == '-') return null;
    final RegExpMatch? match = _levelPrefixRegex.firstMatch(clean);
    final String? token = match?.group(1)?.toUpperCase();
    switch (token) {
      case 'XII':
        return ClassLevelFilter.xii;
      case 'XI':
        return ClassLevelFilter.xi;
      case 'X':
        return ClassLevelFilter.x;
      default:
        return null;
    }
  }

  /// Alias eksplisit dari [parseLevel] untuk deteksi tingkat kelas (`X`, `XI`, `XII`).
  static ClassLevelFilter? parseClassLevel(String rawClassName) {
    return parseLevel(rawClassName);
  }

  /// Memeriksa apakah [rawClassName] termasuk dalam [filter].
  static bool matchesLevel(String rawClassName, ClassLevelFilter filter) {
    if (filter == ClassLevelFilter.all) return true;
    return parseLevel(rawClassName) == filter;
  }

  /// Menghapus duplikasi (case-insensitive), menormalisasi `Kelas X-A/B/C` -> `Kelas X`,
  /// dan mengurutkan kelas secara alami (`X -> XI -> XII`).
  static List<String> normalizeAndSort(Iterable<String> rawClasses) {
    final Map<String, String> byLower = <String, String>{};
    for (final String raw in rawClasses) {
      final String clean = normalizeLegacyClassName(raw);
      if (clean.isEmpty || clean == '-') continue;
      byLower.putIfAbsent(clean.toLowerCase(), () => clean);
    }
    final List<String> list = byLower.values.toList()..sort(compareClassNames);
    return list;
  }

  /// Menyaring daftar kelas sesuai [filter] (terurut rapi).
  static List<String> filterClasses(
    Iterable<String> rawClasses,
    ClassLevelFilter filter,
  ) {
    final List<String> sorted = normalizeAndSort(rawClasses);
    if (filter == ClassLevelFilter.all) return sorted;
    return sorted.where((c) => matchesLevel(c, filter)).toList();
  }

  /// Menghitung jumlah kelas unik per tingkat (`all`, `x`, `xi`, `xii`).
  static Map<ClassLevelFilter, int> countByLevel(Iterable<String> rawClasses) {
    final List<String> unique = normalizeAndSort(rawClasses);
    int xCount = 0;
    int xiCount = 0;
    int xiiCount = 0;
    for (final String cls in unique) {
      switch (parseLevel(cls)) {
        case ClassLevelFilter.x:
          xCount++;
          break;
        case ClassLevelFilter.xi:
          xiCount++;
          break;
        case ClassLevelFilter.xii:
          xiiCount++;
          break;
        case ClassLevelFilter.all:
        case null:
          break;
      }
    }
    return <ClassLevelFilter, int>{
      ClassLevelFilter.all: unique.length,
      ClassLevelFilter.x: xCount,
      ClassLevelFilter.xi: xiCount,
      ClassLevelFilter.xii: xiiCount,
    };
  }

  /// Mengembalikan daftar tingkat yang tersedia (selain `all`).
  static List<ClassLevelFilter> availableLevels(
    Iterable<String> rawClasses, {
    bool includeEmptyLevels = false,
  }) {
    const List<ClassLevelFilter> orderedLevels = <ClassLevelFilter>[
      ClassLevelFilter.x,
      ClassLevelFilter.xi,
      ClassLevelFilter.xii,
    ];
    if (includeEmptyLevels) return orderedLevels;
    final Map<ClassLevelFilter, int> counts = countByLevel(rawClasses);
    return orderedLevels
        .where((ClassLevelFilter lvl) => (counts[lvl] ?? 0) > 0)
        .toList();
  }

  /// Label penuh (`Semua`, `Kelas X`, `Kelas XI`, `Kelas XII`).
  static String labelFor(ClassLevelFilter filter) {
    switch (filter) {
      case ClassLevelFilter.all:
        return 'Semua';
      case ClassLevelFilter.x:
        return 'Kelas X';
      case ClassLevelFilter.xi:
        return 'Kelas XI';
      case ClassLevelFilter.xii:
        return 'Kelas XII';
    }
  }

  /// Label ringkas tanpa kata `"Kelas "` (`Semua`, `X`, `XI`, `XII`).
  static String compactLabelFor(ClassLevelFilter filter) {
    switch (filter) {
      case ClassLevelFilter.all:
        return 'Semua';
      case ClassLevelFilter.x:
        return 'X';
      case ClassLevelFilter.xi:
        return 'XI';
      case ClassLevelFilter.xii:
        return 'XII';
    }
  }

  static String sectionTitleFor(ClassLevelFilter filter) {
    switch (filter) {
      case ClassLevelFilter.all:
        return 'Semua Tingkat';
      case ClassLevelFilter.x:
        return 'Tingkat X';
      case ClassLevelFilter.xi:
        return 'Tingkat XI';
      case ClassLevelFilter.xii:
        return 'Tingkat XII';
    }
  }

  static int _levelSortOrder(ClassLevelFilter? lvl) {
    switch (lvl) {
      case ClassLevelFilter.x:
        return 1;
      case ClassLevelFilter.xi:
        return 2;
      case ClassLevelFilter.xii:
        return 3;
      case ClassLevelFilter.all:
      case null:
        return 4;
    }
  }

  static int compareClassNames(String a, String b) {
    final int lvlCmp =
        _levelSortOrder(parseLevel(a)).compareTo(_levelSortOrder(parseLevel(b)));
    if (lvlCmp != 0) return lvlCmp;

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
      final int strCmp = ta.compareTo(tb);
      if (strCmp != 0) return strCmp;
    }
    return tokensA.length.compareTo(tokensB.length);
  }
}

/// *Recessed segmented control* bergaya iOS/Linear yang rata lebar dan tidak pernah
/// terpotong pada layar sempit (`360 dp`):
/// - Track: tinggi `32 px`, latar `#F1F5F9`, sudut `8 px`, padding `3 px`, tanpa border luar.
/// - Segmen aktif: latar putih `#FFFFFF`, sudut `6 px`, bayangan halus, teks `#0B1F4B` SemiBold.
/// - Segmen non-aktif: transparan tanpa border, teks `#64748B` Medium.
/// - Transisi halus `AnimatedContainer` (`180 ms`, `Curves.easeOutCubic`).
class ClassLevelSegmentedFilter extends StatelessWidget {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _trackBg = Color(0xFFF1F5F9);
  static const Color _inactiveText = Color(0xFF64748B);
  static const Color _mutedCountActive = Color(0xFF64748B);
  static const Color _mutedCountInactive = Color(0xFF94A3B8);

  final Iterable<String> classes;
  final ClassLevelFilter selectedLevel;
  final ValueChanged<ClassLevelFilter> onChanged;

  /// Jika `true`, selalu tampilkan 4 segmen (`Semua`, `X`, `XI`, `XII`) meskipun jumlahnya 0 (mode picker).
  /// Jika `false` (default), hanya tampilkan tingkat yang memiliki minimal 1 kelas.
  final bool showAllLevelsWhenEmpty;

  /// Menampilkan jumlah ringkas dengan warna redup pada segmen tingkat (`X (3)`, `XI (3)`, `XII (3)`).
  final bool showCounts;

  final bool enabled;
  final Map<ClassLevelFilter, int>? customCounts;
  final EdgeInsetsGeometry padding;

  const ClassLevelSegmentedFilter({
    super.key,
    required this.classes,
    required this.selectedLevel,
    required this.onChanged,
    this.showAllLevelsWhenEmpty = false,
    this.showCounts = true,
    this.enabled = true,
    this.customCounts,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final Map<ClassLevelFilter, int> counts =
        customCounts ?? ClassLevelFilterHelper.countByLevel(classes);

    final List<ClassLevelFilter> visibleLevels = <ClassLevelFilter>[
      ClassLevelFilter.all,
      ...ClassLevelFilterHelper.availableLevels(
        classes,
        includeEmptyLevels: showAllLevelsWhenEmpty,
      ),
    ];

    if (customCounts != null && !showAllLevelsWhenEmpty) {
      for (final ClassLevelFilter lvl in const <ClassLevelFilter>[
        ClassLevelFilter.x,
        ClassLevelFilter.xi,
        ClassLevelFilter.xii,
      ]) {
        if ((counts[lvl] ?? 0) > 0 && !visibleLevels.contains(lvl)) {
          visibleLevels.add(lvl);
        }
      }
      visibleLevels.sort((a, b) => a.index.compareTo(b.index));
    }

    final ClassLevelFilter effectiveSelected =
        visibleLevels.contains(selectedLevel)
            ? selectedLevel
            : ClassLevelFilter.all;

    return Padding(
      padding: padding,
      child: Container(
        height: 32,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: _trackBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: List<Widget>.generate(visibleLevels.length, (int index) {
            final ClassLevelFilter level = visibleLevels[index];
            final bool isSelected = effectiveSelected == level;
            final int count = counts[level] ?? 0;
            final String shortLabel =
                ClassLevelFilterHelper.compactLabelFor(level);
            final bool showLevelCount =
                showCounts && level != ClassLevelFilter.all;

            return Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: !enabled
                    ? null
                    : () {
                        if (effectiveSelected == level &&
                            selectedLevel == level) {
                          return;
                        }
                        HapticFeedback.selectionClick();
                        onChanged(level);
                      },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: isSelected
                        ? const <BoxShadow>[
                            BoxShadow(
                              color: Color(0x140F172A),
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          TextSpan(
                            text: shortLabel,
                            style: AppTypography.subtitle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: isSelected ? _navyPrimary : _inactiveText,
                              letterSpacing: 0.0,
                              height: 1.15,
                            ),
                          ),
                          if (showLevelCount)
                            TextSpan(
                              text: ' ($count)',
                              style: AppTypography.supporting(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: isSelected
                                    ? _mutedCountActive
                                    : _mutedCountInactive,
                                letterSpacing: 0.0,
                                height: 1.15,
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
