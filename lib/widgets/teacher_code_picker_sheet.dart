import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/app_typography.dart';
import '../services/database/schedule_import_service.dart';

/// Membuka **Modal Bottom Sheet Pemilih Inisial Jadwal (`kode_guru`)** (Material 3)
/// dengan kotak pencarian tipis, opsi `Tidak ditautkan`, dan daftar flat list
/// 20 inisial resmi Excel beserta ringkasan mapel, jumlah sesi, dan status pemakaian 1-to-1.
///
/// Nilai kembalian:
/// - `null` bila pengguna menutup sheet tanpa memilih.
/// - `''` bila pengguna memilih `Tidak ditautkan`.
/// - Kode inisial (mis. `'DHK'`) bila pengguna memilih inisial yang tersedia.
Future<String?> showTeacherCodePickerSheet({
  required BuildContext context,
  required List<TeacherCodeSummary> summaries,
  required String selectedCode,
  String? currentUserUid,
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
      return _TeacherCodePickerModal(
        summaries: summaries,
        selectedCode: selectedCode.trim().toUpperCase(),
        currentUserUid: currentUserUid,
      );
    },
  );
}

class _TeacherCodePickerModal extends StatefulWidget {
  final List<TeacherCodeSummary> summaries;
  final String selectedCode;
  final String? currentUserUid;

  const _TeacherCodePickerModal({
    required this.summaries,
    required this.selectedCode,
    required this.currentUserUid,
  });

  @override
  State<_TeacherCodePickerModal> createState() =>
      _TeacherCodePickerModalState();
}

class _TeacherCodePickerModalState extends State<_TeacherCodePickerModal> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _selectedBg = Color(0xFFF0F5FF);
  static const Color _surfaceSoft = Color(0xFFF4F7FB);
  static const Color _dividerColor = Color(0xFFE8EEF5);

  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _selectAndClose(String value) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double keyboardBottom = MediaQuery.viewInsetsOf(context).bottom;
    final double maxSheetHeight =
        (screenHeight * 0.68).clamp(360.0, screenHeight * 0.85);

    final String q = _query.trim().toLowerCase();
    final bool showUnlinkedOption = q.isEmpty ||
        'tidak ditautkan'.contains(q) ||
        'belum ditautkan'.contains(q) ||
        'kosong'.contains(q);

    final List<TeacherCodeSummary> filtered = widget.summaries.where((item) {
      if (q.isEmpty) return true;
      if (item.code.toLowerCase().contains(q)) return true;
      if (item.subjects.any((s) => s.toLowerCase().contains(q))) return true;
      if (item.assignedTeacherName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();

    final int totalRows = (showUnlinkedOption ? 1 : 0) + filtered.length;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardBottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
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
                padding: const EdgeInsets.fromLTRB(20, 2, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Inisial Jadwal',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.headingStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: _navyPrimary,
                        ),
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
                    hintText: 'Cari inisial atau mapel...',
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

              // Daftar flat list
              Flexible(
                child: totalRows == 0
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 28,
                        ),
                        child: Text(
                          'Inisial atau mata pelajaran tidak ditemukan.',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyStyle(
                            fontSize: 13,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(top: 4, bottom: 16),
                        itemCount: totalRows,
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          thickness: 0.8,
                          color: _dividerColor,
                          indent: 16,
                          endIndent: 16,
                        ),
                        itemBuilder: (BuildContext context, int index) {
                          if (showUnlinkedOption && index == 0) {
                            return _buildUnlinkedRow();
                          }
                          final int dataIndex =
                              showUnlinkedOption ? index - 1 : index;
                          return _buildCodeRow(filtered[dataIndex]);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnlinkedRow() {
    final bool isSelected = widget.selectedCode.isEmpty;
    return Material(
      color: isSelected ? _selectedBg : Colors.transparent,
      child: InkWell(
        onTap: () => _selectAndClose(''),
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
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 30,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? _navyPrimary.withValues(alpha: 0.10)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.link_off_rounded,
                        size: 16,
                        color: isSelected
                            ? _navyPrimary
                            : AppTypography.inkMuted,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Tidak ditautkan',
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
  }

  Widget _buildCodeRow(TeacherCodeSummary item) {
    final bool isSelected = widget.selectedCode == item.code;
    final bool isTakenByOther = item.isAssignedToOther(widget.currentUserUid);
    final String subjectsText = item.subjects.isNotEmpty
        ? item.subjects.join(', ')
        : 'Belum ada sesi';

    return Material(
      color: isSelected ? _selectedBg : Colors.transparent,
      child: InkWell(
        onTap: isTakenByOther ? null : () => _selectAndClose(item.code),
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
              constraints: const BoxConstraints(minHeight: 54),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                child: Row(
                  children: [
                    // Badge inisial tegas
                    Container(
                      width: 52,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isTakenByOther
                            ? const Color(0xFFF1F5F9)
                            : (isSelected
                                ? _navyPrimary
                                : const Color(0xFFEFF6FF)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.code,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.headingStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isTakenByOther
                              ? AppTypography.inkHint
                              : (isSelected ? Colors.white : _navyPrimary),
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Mata pelajaran & status pemakaian
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            subjectsText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyStyle(
                              fontSize: 13.5,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isTakenByOther
                                  ? AppTypography.inkHint
                                  : (isSelected
                                      ? _navyPrimary
                                      : AppTypography.inkBody),
                              height: 1.28,
                            ),
                          ),
                          if (isTakenByOther) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Dipakai • ${item.assignedTeacherName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: AppTypography.inkHint,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Jumlah sesi (tabularFigures)
                    Text(
                      '${item.sessionCount} sesi',
                      style: AppTypography.tabularNumStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isTakenByOther || item.sessionCount == 0
                            ? AppTypography.inkHint
                            : _accentBlue,
                      ),
                    ),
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
  }
}
