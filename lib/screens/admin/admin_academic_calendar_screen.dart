import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/academic_calendar_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Manajemen Kalender Akademik & Hari Libur SMA Negeri 2 Tondano (Admin).
class AdminAcademicCalendarScreen extends StatefulWidget {
  const AdminAcademicCalendarScreen({super.key});

  @override
  State<AdminAcademicCalendarScreen> createState() =>
      _AdminAcademicCalendarScreenState();
}

class _AdminAcademicCalendarScreenState
    extends State<AdminAcademicCalendarScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  String? _editingId;
  AcademicEventCategory _category = AcademicEventCategory.holiday;
  bool _isHoliday = true;
  DateTime _startDate = AcademicCalendarService.nowWita();
  DateTime _endDate = AcademicCalendarService.nowWita();
  String _selectedFilter = 'semua';
  bool _isSaving = false;
  bool _isSeeding = false;
  String _actorName = 'Administrator';

  @override
  void initState() {
    super.initState();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _resetForm() {
    setState(() {
      _editingId = null;
      _titleController.clear();
      _notesController.clear();
      _category = AcademicEventCategory.holiday;
      _isHoliday = true;
      _startDate = AcademicCalendarService.nowWita();
      _endDate = AcademicCalendarService.nowWita();
    });
  }

  void _populateForEdit(AcademicCalendarEvent event) {
    final DateTime parsedStart =
        DateTime.tryParse(event.startDateKey) ?? AcademicCalendarService.nowWita();
    final DateTime parsedEnd =
        DateTime.tryParse(event.endDateKey) ?? parsedStart;
    setState(() {
      _editingId = event.id;
      _titleController.text = event.title;
      _notesController.text = event.notes;
      _category = event.category;
      _isHoliday = event.isHoliday;
      _startDate = parsedStart;
      _endDate = parsedEnd.isBefore(parsedStart) ? parsedStart : parsedEnd;
    });
  }

  Future<void> _pickDate({required bool isStart}) async {
    final DateTime initial = isStart ? _startDate : _endDate;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(picked)) _endDate = picked;
      } else {
        _endDate = picked.isBefore(_startDate) ? _startDate : picked;
      }
    });
  }

  Future<void> _saveEvent() async {
    final String title = _titleController.text.trim();
    if (title.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama agenda / hari libur minimal 3 karakter.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final AcademicCalendarEvent payload = AcademicCalendarEvent(
        id: _editingId ?? '',
        title: title,
        category: _category,
        isHoliday: _isHoliday || _category == AcademicEventCategory.holiday,
        startDateKey: AcademicCalendarService.formatWitaDateKey(
          _startDate,
          alreadyWita: true,
        ),
        endDateKey: AcademicCalendarService.formatWitaDateKey(
          _endDate,
          alreadyWita: true,
        ),
        notes: _notesController.text.trim(),
        createdBy: _actorName,
      );
      await AcademicCalendarService.saveEvent(payload);
      if (!mounted) return;
      _resetForm();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Agenda Kalender Akademik berhasil disimpan.'),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan agenda: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _seedDefaults() async {
    final String activeYear = AcademicYearHelper.getCurrentAcademicYear();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Isi Kalender Standar Sekolah?'),
        content: Text(
          'Menambahkan daftar hari libur nasional dan agenda akademik standar untuk Tahun Ajaran $activeYear ke kalender sekolah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _navy),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, Sinkronkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSeeding = true);
    try {
      final int count = await AcademicCalendarService.seedDefaultSchoolCalendar(
        actorName: _actorName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count agenda resmi & hari libur TA $activeYear berhasil disinkronkan.',
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengisi kalender standar: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSeeding = false);
    }
  }

  Future<void> _deleteEvent(AcademicCalendarEvent event) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Hapus Agenda Kalender'),
        content: Text(
          'Hapus "${event.title}" (${AcademicCalendarService.formatReadableDateRange(event.startDateKey, event.endDateKey)})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AcademicCalendarService.deleteEvent(event.id);
      if (!mounted) return;
      if (_editingId == event.id) _resetForm();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Agenda kalender berhasil dihapus.'),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menghapus agenda: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Color _categoryColor(AcademicEventCategory cat) {
    switch (cat) {
      case AcademicEventCategory.holiday:
        return const Color(0xFFDC2626);
      case AcademicEventCategory.exam:
        return const Color(0xFFD97706);
      case AcademicEventCategory.reportCard:
        return const Color(0xFF059669);
      case AcademicEventCategory.schoolActivity:
        return const Color(0xFF1D4ED8);
    }
  }

  Widget _buildFormCard() {
    final String startStr = AcademicCalendarService.formatWitaDateKey(
      _startDate,
      alreadyWita: true,
    );
    final String endStr = AcademicCalendarService.formatWitaDateKey(
      _endDate,
      alreadyWita: true,
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Velora3DIconBadge(
                icon: Icons.event_note_rounded,
                tone: Velora3DIconTone.primary,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _editingId == null
                          ? 'Tambah Agenda / Hari Libur'
                          : 'Perbarui Agenda Kalender',
                      style: AppTypography.cardTitle(
                        fontSize: 15.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    Text(
                      'Berlaku otomatis pada Beranda Admin, Guru, Siswa & Orang Tua',
                      style: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Nama Agenda / Hari Libur',
              hintText: 'Masukkan nama hari libur atau agenda akademik',
              prefixIcon: Icon(Icons.title_rounded),
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<AcademicEventCategory>(
            key: ValueKey<String>('cal_cat_${_editingId ?? 'new'}_${_category.name}'),
            initialValue: _category,
            decoration: const InputDecoration(
              labelText: 'Kategori Agenda',
              prefixIcon: Icon(Icons.category_outlined),
            ),
            items: AcademicEventCategory.values
                .map(
                  (c) => DropdownMenuItem<AcademicEventCategory>(
                    value: c,
                    child: Text(c.label),
                  ),
                )
                .toList(),
            onChanged: (AcademicEventCategory? val) {
              if (val == null) return;
              setState(() {
                _category = val;
                if (val == AcademicEventCategory.holiday) _isHoliday = true;
              });
            },
          ),
          const SizedBox(height: 14),
          VeloraFormFieldRow(
            left: OutlinedButton.icon(
              onPressed: () => _pickDate(isStart: true),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: const Icon(Icons.calendar_today_rounded, size: 17),
              label: Text('Mulai: $startStr'),
            ),
            right: OutlinedButton.icon(
              onPressed: () => _pickDate(isStart: false),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: const Icon(Icons.event_available_rounded, size: 17),
              label: Text('Selesai: $endStr'),
            ),
          ),
          const SizedBox(height: 10),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _isHoliday || _category == AcademicEventCategory.holiday,
            activeTrackColor: _navy,
            title: Text(
              'Tandai sebagai Hari Libur (Tidak Ada KBM)',
              style: AppTypography.subtitle(
                fontSize: 13.5,
                color: AppTypography.inkBody,
              ),
            ),
            subtitle: Text(
              'Menampilkan peringatan saat Guru membuka sesi presensi pada tanggal ini.',
              style: AppTypography.supporting(
                fontSize: 12,
                color: AppTypography.inkMuted,
              ),
            ),
            onChanged: _category == AcademicEventCategory.holiday
                ? null
                : (bool v) => setState(() => _isHoliday = v),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _notesController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Keterangan Tambahan (Opsional)',
              hintText: 'Detail jadwal upacara, surat edaran, atau catatan KBM',
            ),
          ),
          VeloraFormActionFooter(
            onCancel: _editingId != null ? _resetForm : null,
            cancelLabel: 'Batal Edit',
            primaryAction: FilledButton.icon(
              onPressed: _isSaving ? null : _saveEvent,
              style: FilledButton.styleFrom(
                backgroundColor: _navy,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded, size: 18),
              label: Text(
                _editingId == null ? 'Simpan Agenda' : 'Perbarui Agenda',
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: 'Kalender Akademik & Hari Libur',
        subtitle: 'Pengaturan hari libur resmi, ujian, dan agenda SMA Negeri 2 Tondano',
        desktopActions: [
          OutlinedButton.icon(
            onPressed: _isSeeding ? null : _seedDefaults,
            style: OutlinedButton.styleFrom(
              foregroundColor: _navy,
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: _isSeeding
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_fix_high_rounded, size: 17),
            label: Text(
              'Isi Kalender Standar ${AcademicYearHelper.getCurrentAcademicYear()}',
            ),
          ),
        ],
        mobileActions: [
          IconButton(
            tooltip:
                'Isi Kalender Standar ${AcademicYearHelper.getCurrentAcademicYear()}',
            onPressed: _isSeeding ? null : _seedDefaults,
            icon: const Icon(Icons.auto_fix_high_rounded, color: Colors.white),
          ),
        ],
      ),
      body: StreamBuilder<List<AcademicCalendarEvent>>(
        stream: AcademicCalendarService.streamEvents(),
        builder: (
          BuildContext context,
          AsyncSnapshot<List<AcademicCalendarEvent>> snap,
        ) {
          final List<AcademicCalendarEvent> allEvents =
              snap.data ?? const <AcademicCalendarEvent>[];
          final int holidayCount = allEvents.where((e) => e.isHoliday).length;
          final int examCount = allEvents
              .where((e) => e.category == AcademicEventCategory.exam)
              .length;
          final int activityCount = allEvents
              .where((e) => e.category == AcademicEventCategory.schoolActivity)
              .length;
          final AcademicCalendarEvent? todayEvent =
              AcademicCalendarService.findEventForDate(
            AcademicCalendarService.nowWita(),
            allEvents,
            alreadyWita: true,
          );

          final String q = _searchController.text.trim().toLowerCase();
          final List<AcademicCalendarEvent> filtered = allEvents.where((e) {
            if (_selectedFilter == 'libur' && !e.isHoliday) return false;
            if (_selectedFilter == 'ujian' &&
                e.category != AcademicEventCategory.exam) {
              return false;
            }
            if (_selectedFilter == 'kegiatan' &&
                e.category != AcademicEventCategory.schoolActivity) {
              return false;
            }
            if (q.isNotEmpty) {
              return e.title.toLowerCase().contains(q) ||
                  e.notes.toLowerCase().contains(q) ||
                  e.startDateKey.contains(q) ||
                  e.endDateKey.contains(q) ||
                  e.category.label.toLowerCase().contains(q);
            }
            return true;
          }).toList();

          final Widget listSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isDesktop)
                DesktopFilterToolbar(
                  options: [
                    DesktopFilterOption(
                      value: 'semua',
                      label: 'Semua',
                      count: allEvents.length,
                    ),
                    DesktopFilterOption(
                      value: 'libur',
                      label: 'Hari Libur',
                      count: holidayCount,
                    ),
                    DesktopFilterOption(
                      value: 'ujian',
                      label: 'Ujian',
                      count: examCount,
                    ),
                    DesktopFilterOption(
                      value: 'kegiatan',
                      label: 'Kegiatan',
                      count: activityCount,
                    ),
                  ],
                  selectedValue: _selectedFilter,
                  onSelected: (v) => setState(() => _selectedFilter = v),
                  searchController: _searchController,
                  searchHint: 'Cari agenda atau tanggal...',
                  onSearchChanged: (_) => setState(() {}),
                  onClearSearch: () {
                    _searchController.clear();
                    setState(() {});
                  },
                )
              else ...[
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Cari agenda atau tanggal...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (String val, String lbl, int cnt) in <(String, String, int)>[
                        ('semua', 'Semua', allEvents.length),
                        ('libur', 'Hari Libur', holidayCount),
                        ('ujian', 'Ujian', examCount),
                        ('kegiatan', 'Kegiatan', activityCount),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text('$lbl ($cnt)'),
                            selected: _selectedFilter == val,
                            showCheckmark: false,
                            onSelected: (_) =>
                                setState(() => _selectedFilter = val),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (isDesktop)
                DesktopDataTableCard(
                  emptyTitle: 'Belum ada agenda pada kalender akademik',
                  emptySubtitle:
                      'Tambahkan agenda melalui formulir di samping atau sinkronkan kalender standar.',
                  emptyIcon: Icons.calendar_month_rounded,
                  columns: const [
                    DesktopTableColumn(label: 'Agenda & Keterangan', flex: 3),
                    DesktopTableColumn(label: 'Tanggal', flex: 2),
                    DesktopTableColumn(label: 'Status', flex: 2),
                    DesktopTableColumn(
                      label: 'Aksi',
                      fixedWidth: 112,
                      alignment: Alignment.centerRight,
                    ),
                  ],
                  rows: filtered.map((e) {
                    return DesktopTableRowData(
                      cells: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              e.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.cardTitle(
                                fontSize: 13.5,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                            if (e.notes.isNotEmpty)
                              Text(
                                e.notes,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.supporting(
                                  fontSize: 12,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                          ],
                        ),
                        Text(
                          AcademicCalendarService.formatReadableDateRange(
                            e.startDateKey,
                            e.endDateKey,
                          ),
                          style: AppTypography.heroMetric(
                            fontSize: 13,
                            color: AppTypography.inkBody,
                          ),
                        ),
                        DesktopStatusDot(
                          label: e.isHoliday ? 'Libur (Non-KBM)' : e.category.label,
                          color: _categoryColor(e.category),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit',
                              onPressed: () => _populateForEdit(e),
                              icon: const Icon(
                                Icons.edit_outlined,
                                size: 18,
                                color: _navy,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Hapus',
                              onPressed: () => _deleteEvent(e),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: Color(0xFFDC2626),
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  }).toList(),
                )
              else ...[
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Text(
                      'Belum ada agenda akademik. Gunakan tombol isi kalender standar di kanan atas atau tambahkan di atas.',
                      textAlign: TextAlign.center,
                      style: AppTypography.supporting(
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  )
                else
                  ...filtered.map(
                    (e) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                DesktopStatusDot(
                                  label: e.isHoliday
                                      ? 'Libur (Non-KBM)'
                                      : e.category.label,
                                  color: _categoryColor(e.category),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  e.title,
                                  style: AppTypography.cardTitle(
                                    fontSize: 14,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AcademicCalendarService
                                      .formatReadableDateRange(
                                    e.startDateKey,
                                    e.endDateKey,
                                  ),
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => _populateForEdit(e),
                            icon: const Icon(Icons.edit_outlined, size: 19),
                          ),
                          IconButton(
                            onPressed: () => _deleteEvent(e),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                              color: Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          );

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveLayout.horizontalPadding(context),
              vertical: 20,
            ),
            child: ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // KPI Ringkas
                  Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      SizedBox(
                        width: isDesktop ? 280 : double.infinity,
                        child: DesktopKpiCard(
                          label: 'Total Agenda Terdaftar',
                          value: '${allEvents.length}',
                          icon: Icons.calendar_month_rounded,
                          iconTone: Velora3DIconTone.primary,
                          subtitle:
                              'Tahun Ajaran ${AcademicYearHelper.getCurrentAcademicYear()}',
                        ),
                      ),
                      SizedBox(
                        width: isDesktop ? 280 : double.infinity,
                        child: DesktopKpiCard(
                          label: 'Hari Libur Resmi',
                          value: '$holidayCount',
                          icon: Icons.event_busy_rounded,
                          iconTone: Velora3DIconTone.danger,
                          subtitle: 'Pengecualian rekap KBM',
                        ),
                      ),
                      SizedBox(
                        width: isDesktop ? 340 : double.infinity,
                        child: DesktopKpiCard(
                          label: 'Status Hari Ini',
                          value: todayEvent == null
                              ? 'Hari Efektif'
                              : (todayEvent.isHoliday ? 'Libur' : 'Agenda'),
                          icon: todayEvent?.isHoliday == true
                              ? Icons.beach_access_rounded
                              : Icons.school_rounded,
                          iconTone: todayEvent?.isHoliday == true
                              ? Velora3DIconTone.warning
                              : Velora3DIconTone.success,
                          subtitle: todayEvent?.title ?? 'KBM berjalan normal',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (isDesktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 420, child: _buildFormCard()),
                        const SizedBox(width: 22),
                        Expanded(child: listSection),
                      ],
                    )
                  else ...[
                    _buildFormCard(),
                    const SizedBox(height: 18),
                    listSection,
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
