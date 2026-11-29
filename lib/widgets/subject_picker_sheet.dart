import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/app_typography.dart';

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
