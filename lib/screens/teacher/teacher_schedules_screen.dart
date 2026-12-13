import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../data/repositories/data_migration_service.dart';
import '../../widgets/common/class_level_filter.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class TeacherSchedulesScreen extends StatefulWidget {
  final String teacherUid;
  final String teacherName;
  final String activeClass;

  const TeacherSchedulesScreen({
    super.key,
    required this.teacherUid,
    required this.teacherName,
    required this.activeClass,
  });

  @override
  State<TeacherSchedulesScreen> createState() => _TeacherSchedulesScreenState();
}

class _TeacherSchedulesScreenState extends State<TeacherSchedulesScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);

  static const List<String> _dayFilters = <String>[
    'Semua',
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
  ];

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _schedulesStream;
  String _selectedDay = 'Semua';
  ClassLevelFilter _selectedLevel = ClassLevelFilter.all;

  @override
  void initState() {
    super.initState();
    _schedulesStream =
        FirebaseFirestore.instance.collection('schedules').snapshots();
  }

  String _todayIndonesianDay() {
    switch (DateTime.now().weekday) {
      case DateTime.monday:
        return 'Senin';
      case DateTime.tuesday:
        return 'Selasa';
      case DateTime.wednesday:
        return 'Rabu';
      case DateTime.thursday:
        return 'Kamis';
      case DateTime.friday:
        return 'Jumat';
      case DateTime.saturday:
        return 'Sabtu';
      case DateTime.sunday:
        return 'Minggu';
      default:
        return 'Senin';
    }
  }

  int _dayOrderIndex(String rawDay) {
    switch (rawDay.trim().toLowerCase()) {
      case 'senin':
        return 1;
      case 'selasa':
        return 2;
      case 'rabu':
        return 3;
      case 'kamis':
        return 4;
      case 'jumat':
      case "jum'at":
        return 5;
      default:
        return 99;
    }
  }

  int _parseStartMinutes(Map<String, dynamic> data) {
    final String raw = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            data['waktu'] ??
            '')
        .toString();
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (m == null) return 9999;
    final int? h = int.tryParse(m.group(1) ?? '');
    final int? min = int.tryParse(m.group(2) ?? '');
    if (h == null || min == null) return 9999;
    return (h * 60) + min;
  }

  String _formatTimeRangeWita(Map<String, dynamic> data) {
    final String start = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            '')
        .toString()
        .trim();
    final String end = (data['jamSelesai'] ??
            data['jam_selesai'] ??
            data['waktu_tutup'] ??
            data['waktu_selesai'] ??
            '')
        .toString()
        .trim();
    if (start.isNotEmpty && end.isNotEmpty) {
      return '$start - $end WITA';
    }
    final String rawWaktu = (data['waktu'] ?? '').toString().trim();
    if (rawWaktu.isEmpty) return '-';
    return rawWaktu.toUpperCase().contains('WITA')
        ? rawWaktu
        : '$rawWaktu WITA';
  }

  String _normalizeTeacherName(String raw) {
    return raw
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\.+$'), '')
        .toLowerCase();
  }

  String _formatClassDisplay(String rawKelas) {
    final String clean = rawKelas.trim();
    if (clean.isEmpty || clean == '-') return '-';
    return clean.toLowerCase().startsWith('kelas ') ? clean : 'Kelas $clean';
  }

  @override
  Widget build(BuildContext context) {
    final String todayName = _todayIndonesianDay();
    final String normTeacherName = _normalizeTeacherName(widget.teacherName);
    final String normActiveClass =
        ClassService.normalizeClassName(widget.activeClass);

    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Semua Jadwal Mengajar',
        subtitle: 'SMA Negeri 2 Tondano • Senin–Jumat',
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _schedulesStream,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: _navyDark),
              );
            }

            final List<Map<String, dynamic>> allTeacherSchedules =
                <Map<String, dynamic>>[];

            if (snapshot.hasData) {
              for (final doc in snapshot.data!.docs) {
                final Map<String, dynamic> data = doc.data();
                final String rawHari = (data['hari'] ?? '').toString().trim();
                if (rawHari.isEmpty ||
                    DataMigrationService.isWeekendDay(rawHari)) {
                  continue;
                }

                final String docGuruId = (data['guru_uid'] ??
                        data['guruId'] ??
                        data['guru_id'] ??
                        '')
                    .toString()
                    .trim();
                final String docGuruName = _normalizeTeacherName(
                  (data['guru_nama'] ??
                          data['guruName'] ??
                          data['nama_guru'] ??
                          data['guru'] ??
                          '')
                      .toString(),
                );

                final bool matchesTeacher =
                    (widget.teacherUid.isNotEmpty &&
                            docGuruId == widget.teacherUid) ||
                        (docGuruId.isEmpty &&
                            normTeacherName.isNotEmpty &&
                            docGuruName.isNotEmpty &&
                            docGuruName == normTeacherName);
                if (!matchesTeacher) continue;

                allTeacherSchedules.add(<String, dynamic>{
                  ...data,
                  '_docId': doc.id,
                });
              }
            }

            // Urutkan salinan mutable: Senin -> Jumat, lalu jamMulai paling awal
            allTeacherSchedules.sort((a, b) {
              final int dayCmp = _dayOrderIndex((a['hari'] ?? '').toString())
                  .compareTo(_dayOrderIndex((b['hari'] ?? '').toString()));
              if (dayCmp != 0) return dayCmp;
              return _parseStartMinutes(a).compareTo(_parseStartMinutes(b));
            });

            // Daftar kelas unik yang diampu guru dari seluruh jadwalnya
            final List<String> taughtClasses =
                ClassLevelFilterHelper.normalizeAndSort(
              allTeacherSchedules.map(
                (item) => (item['kelas'] ?? '').toString(),
              ),
            );
            final ClassLevelFilter effectiveLevel =
                _selectedLevel != ClassLevelFilter.all &&
                        ClassLevelFilterHelper.filterClasses(
                          taughtClasses,
                          _selectedLevel,
                        ).isNotEmpty
                    ? _selectedLevel
                    : ClassLevelFilter.all;

            final List<Map<String, dynamic>> levelFilteredSchedules =
                effectiveLevel == ClassLevelFilter.all
                    ? allTeacherSchedules
                    : allTeacherSchedules.where((item) {
                        final String rawKelas =
                            (item['kelas'] ?? '').toString().trim();
                        return ClassLevelFilterHelper.matchesLevel(
                          rawKelas,
                          effectiveLevel,
                        );
                      }).toList();

            // Hitung jumlah jadwal per hari berdasarkan tingkat aktif
            final Map<String, int> countByDay = <String, int>{
              'Semua': levelFilteredSchedules.length,
              'Senin': 0,
              'Selasa': 0,
              'Rabu': 0,
              'Kamis': 0,
              'Jumat': 0,
            };
            String normalizeDayKey(String raw) =>
                raw.trim().toLowerCase().replaceAll("'", '');

            for (final item in levelFilteredSchedules) {
              final String h = normalizeDayKey((item['hari'] ?? '').toString());
              for (final day in _dayFilters.skip(1)) {
                if (h == normalizeDayKey(day)) {
                  countByDay[day] = (countByDay[day] ?? 0) + 1;
                }
              }
            }

            final List<Map<String, dynamic>> filteredSchedules =
                _selectedDay == 'Semua'
                    ? levelFilteredSchedules
                    : levelFilteredSchedules.where((item) {
                        final String h =
                            normalizeDayKey((item['hari'] ?? '').toString());
                        return h == normalizeDayKey(_selectedDay);
                      }).toList();

            final double hPad = ResponsiveLayout.horizontalPadding(context);
            final bool isWide = !ResponsiveLayout.isMobile(context);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. HEADER RINGKAS + CHIP FILTER TINGKAT & HARI HORIZONTAL
                Container(
                  width: double.infinity,
                  color: Colors.white,
                  child: ResponsivePageContainer(
                    type: ResponsivePageWidth.wide,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Row(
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
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (effectiveLevel == ClassLevelFilter.all &&
                                          _selectedDay == 'Semua')
                                      ? 'Total ${allTeacherSchedules.length} Jadwal Mengajar'
                                      : '${filteredSchedules.length} Jadwal${_selectedDay != 'Semua' ? ' • $_selectedDay' : ''}${effectiveLevel != ClassLevelFilter.all ? ' • ${ClassLevelFilterHelper.labelFor(effectiveLevel)}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.primaryInfo(
                                    fontSize: 13.5,
                                    color: _navyDark,
                                  ),
                                ),
                                Text(
                                  'Ketuk salah satu jadwal untuk memilih kelas aktif di Beranda.',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.supporting(
                                    fontSize: 11.5,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (ClassLevelFilterHelper.availableLevels(taughtClasses)
                              .length >
                          1) ...[
                        const SizedBox(height: 11),
                        ClassLevelSegmentedFilter(
                          classes: taughtClasses,
                          selectedLevel: effectiveLevel,
                          onChanged: (ClassLevelFilter next) {
                            setState(() => _selectedLevel = next);
                          },
                        ),
                      ],
                      const SizedBox(height: 9),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _dayFilters.map((day) {
                            final bool isSelected = _selectedDay == day;
                            final int count = countByDay[day] ?? 0;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(
                                  count > 0 ? '$day ($count)' : day,
                                ),
                                selected: isSelected,
                                showCheckmark: false,
                                onSelected: (_) =>
                                    setState(() => _selectedDay = day),
                                selectedColor: _navyDark,
                                backgroundColor: _bgSoft,
                                labelStyle: AppTypography.subtitle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: isSelected ? Colors.white : _navyDark,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  side: BorderSide(
                                    color: isSelected
                                        ? _navyDark
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),

                // 2. DAFTAR JADWAL MENGAJAR
                Expanded(
                  child: ResponsivePageContainer(
                    type: ResponsivePageWidth.wide,
                    child: allTeacherSchedules.isEmpty
                        ? _buildEmptyState(
                            icon: Icons.event_busy_rounded,
                            title: 'Belum Ada Jadwal Mengajar',
                            subtitle:
                                'Jadwal mengajar Anda belum terdaftar pada sistem. Hubungi Administrator SMA Negeri 2 Tondano.',
                            showResetButton: false,
                          )
                        : filteredSchedules.isEmpty
                            ? _buildEmptyState(
                                icon: Icons.event_available_rounded,
                                title: _selectedDay == 'Semua'
                                    ? 'Tidak Ada Jadwal ${ClassLevelFilterHelper.labelFor(effectiveLevel)}'
                                    : 'Tidak Ada Jadwal Hari $_selectedDay',
                                subtitle: effectiveLevel == ClassLevelFilter.all
                                    ? 'Anda tidak memiliki sesi mengajar terjadwal pada hari $_selectedDay.'
                                    : 'Tidak ada jadwal untuk ${ClassLevelFilterHelper.labelFor(effectiveLevel)} pada filter yang dipilih.',
                                showResetButton: true,
                              )
                            : ResponsiveLayout.isDesktop(context)
                                ? SingleChildScrollView(
                                    padding: EdgeInsets.fromLTRB(
                                      hPad,
                                      18,
                                      hPad,
                                      32,
                                    ),
                                    child: DesktopDataTableCard(
                                      columns: const <DesktopTableColumn>[
                                        DesktopTableColumn(
                                          label: 'Hari',
                                          flex: 12,
                                        ),
                                        DesktopTableColumn(
                                          label: 'Waktu (WITA)',
                                          flex: 18,
                                        ),
                                        DesktopTableColumn(
                                          label: 'Mata Pelajaran',
                                          flex: 24,
                                        ),
                                        DesktopTableColumn(
                                          label: 'Kelas',
                                          flex: 14,
                                        ),
                                        DesktopTableColumn(
                                          label: 'Ruangan & Kategori',
                                          flex: 18,
                                        ),
                                        DesktopTableColumn(
                                          label: 'Status',
                                          flex: 12,
                                        ),
                                        DesktopTableColumn(
                                          label: 'Aksi',
                                          fixedWidth: 90,
                                          alignment: Alignment.centerRight,
                                        ),
                                      ],
                                      rows: filteredSchedules.map((item) {
                                        final String hari =
                                            (item['hari'] ?? '-')
                                                .toString()
                                                .trim();
                                        final String rawKelas =
                                            (item['kelas'] ?? '-')
                                                .toString()
                                                .trim();
                                        final String formattedKelas =
                                            _formatClassDisplay(rawKelas);
                                        final String mapel =
                                            (item['mataPelajaran'] ??
                                                    item['mapel'] ??
                                                    item['mata_pelajaran'] ??
                                                    'Mata Pelajaran')
                                                .toString()
                                                .trim();
                                        final String ruang = (item['ruangan'] ??
                                                item['ruang'] ??
                                                formattedKelas)
                                            .toString()
                                            .trim();
                                        final String kategoriJadwal =
                                            (item['kategori_jadwal'] ??
                                                    item['kategoriJadwal'] ??
                                                    '')
                                                .toString()
                                                .trim();
                                        final String badgeLabel =
                                            ScheduleFormatHelper
                                                .formatCategoryRoomBadge(
                                          kategoriJadwal: kategoriJadwal,
                                          ruangan: ruang,
                                          fallbackKelas: formattedKelas,
                                        );
                                        final String waktu =
                                            _formatTimeRangeWita(item);
                                        final bool isToday =
                                            hari.toLowerCase() ==
                                                todayName.toLowerCase();
                                        final bool isSelectedClass =
                                            normActiveClass.isNotEmpty &&
                                                ClassService.normalizeClassName(
                                                      rawKelas,
                                                    ) ==
                                                    normActiveClass;

                                        return DesktopTableRowData(
                                          onTap: () => Navigator.of(context)
                                              .pop(formattedKelas),
                                          cells: <Widget>[
                                            Text(
                                              hari,
                                              style: AppTypography.dataValue(
                                                fontSize: 13,
                                                color: isToday
                                                    ? _navyDark
                                                    : AppTypography.inkBody,
                                              ),
                                            ),
                                            Text(
                                              waktu,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.dataValue(
                                                fontSize: 12.5,
                                                color: AppTypography.inkBody,
                                              ),
                                            ),
                                            Text(
                                              mapel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.dataValue(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: AppTypography.inkHeading,
                                              ),
                                            ),
                                            Text(
                                              formattedKelas,
                                              style: AppTypography.subtitle(
                                                fontSize: 12.5,
                                                color: _brightBlue,
                                              ),
                                            ),
                                            Text(
                                              badgeLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.supporting(
                                                fontSize: 12.5,
                                                color:
                                                    AppTypography.inkSecondary,
                                              ),
                                            ),
                                            isSelectedClass
                                                ? const DesktopStatusDot(
                                                    label: 'Kelas Aktif',
                                                    color: Color(0xFF1E5AA8),
                                                    textColor:
                                                        Color(0xFF1E40AF),
                                                  )
                                                : isToday
                                                    ? DesktopStatusDot.active(
                                                        label: 'Hari Ini',
                                                      )
                                                    : DesktopStatusDot.inactive(
                                                        label: 'Terjadwal',
                                                      ),
                                            DesktopGhostAction(
                                              label: 'Pilih',
                                              onPressed: () =>
                                                  Navigator.of(context)
                                                      .pop(formattedKelas),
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
                                      14,
                                      hPad,
                                      24,
                                    ),
                                    child: ResponsiveCardGrid(
                                      mobileColumns: 1,
                                      tabletColumns: 2,
                                      desktopColumns: 2,
                                      spacing: 14,
                                      runSpacing: 12,
                                      children: filteredSchedules.map((item) {
                                        return _buildScheduleItemFromMap(
                                          item: item,
                                          todayName: todayName,
                                          normActiveClass: normActiveClass,
                                        );
                                      }).toList(),
                                    ),
                                  )
                                : ListView.separated(
                                    padding: EdgeInsets.fromLTRB(
                                      hPad,
                                      14,
                                      hPad,
                                      24,
                                    ),
                                    itemCount: filteredSchedules.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (context, index) {
                                      return _buildScheduleItemFromMap(
                                        item: filteredSchedules[index],
                                        todayName: todayName,
                                        normActiveClass: normActiveClass,
                                      );
                                    },
                                  ),
                  ),
                ),
              ],
            );
          },
        ),
    );
  }

  Widget _buildScheduleItemFromMap({
    required Map<String, dynamic> item,
    required String todayName,
    required String normActiveClass,
  }) {
    final String hari = (item['hari'] ?? '-').toString().trim();
    final String rawKelas = (item['kelas'] ?? '-').toString().trim();
    final String formattedKelas = _formatClassDisplay(rawKelas);
    final String mapel = (item['mataPelajaran'] ??
            item['mapel'] ??
            item['mata_pelajaran'] ??
            'Mata Pelajaran')
        .toString()
        .trim();
    final String ruang =
        (item['ruangan'] ?? item['ruang'] ?? formattedKelas).toString().trim();
    final String waktu = _formatTimeRangeWita(item);

    final bool isToday = hari.toLowerCase() == todayName.toLowerCase();
    final bool isSelectedClass = normActiveClass.isNotEmpty &&
        ClassService.normalizeClassName(rawKelas) == normActiveClass;

    final String guruNama = (item['guru_nama'] ??
            item['guruName'] ??
            item['nama_guru'] ??
            item['guru'] ??
            widget.teacherName)
        .toString()
        .trim();
    final String kategoriJadwal =
        (item['kategori_jadwal'] ?? item['kategoriJadwal'] ?? '')
            .toString()
            .trim();
    final ScheduleTeacherDisplay teacherInfo =
        ScheduleFormatHelper.formatTeacherInfo(guruNama);

    return _buildScheduleCard(
      hari: hari,
      mapel: mapel,
      teacherInfo: teacherInfo,
      kelasDisplay: formattedKelas,
      kategoriJadwal: kategoriJadwal,
      waktuWita: waktu,
      ruangan: ruang,
      isToday: isToday,
      isSelectedClass: isSelectedClass,
      onTap: () {
        Navigator.of(context).pop(formattedKelas);
      },
    );
  }

  Widget _buildScheduleCard({
    required String hari,
    required String mapel,
    required ScheduleTeacherDisplay teacherInfo,
    required String kelasDisplay,
    required String kategoriJadwal,
    required String waktuWita,
    required String ruangan,
    required bool isToday,
    required bool isSelectedClass,
    required VoidCallback onTap,
  }) {
    final String categoryLabel = ScheduleFormatHelper.resolveCategoryLabel(
      kategoriJadwal: kategoriJadwal,
      ruangan: ruangan,
    );
    final bool isMapil = categoryLabel == 'Mapel Pilihan';
    final String cleanRoomDisplay = ScheduleFormatHelper.formatCleanRoomName(
      ruangan,
      fallbackKelas: kelasDisplay,
    );
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelectedClass
                  ? _brightBlue
                  : isToday
                      ? _greenSuccess.withValues(alpha: 0.45)
                      : const Color(0xFFE2E8F0),
              width: isSelectedClass ? 1.6 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _navyDark.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 64,
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 4,
                ),
                decoration: BoxDecoration(
                  color: isToday ? _navyDark : const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 13,
                      color: isToday ? Colors.white70 : _brightBlue,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hari,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isToday ? Colors.white : _navyDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            mapel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                        if (isSelectedClass) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _brightBlue,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Text(
                              'Dipilih',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ] else if (isToday) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _greenSuccess,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Text(
                              'Hari Ini',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildInfoTag(
                          icon: Icons.class_outlined,
                          text: kelasDisplay,
                          color: _brightBlue,
                          bgColor: const Color(0xFFEAF2FF),
                        ),
                        _buildInfoTag(
                          icon: isMapil
                              ? Icons.auto_awesome_mosaic_outlined
                              : Icons.layers_outlined,
                          text: categoryLabel,
                          color: isMapil
                              ? const Color(0xFF4338CA)
                              : const Color(0xFF0F766E),
                          bgColor: isMapil
                              ? const Color(0xFFEEF2FF)
                              : const Color(0xFFECFDF5),
                        ),
                        _buildInfoTag(
                          icon: Icons.schedule_rounded,
                          text: waktuWita,
                          color: const Color(0xFF334155),
                          bgColor: const Color(0xFFF1F5F9),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      teacherInfo.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.supporting(
                        fontSize: 12,
                        fontWeight: teacherInfo.isLinked
                            ? FontWeight.w500
                            : FontWeight.w400,
                        color: teacherInfo.isLinked
                            ? AppTypography.inkSecondary
                            : AppTypography.inkMuted,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.meeting_room_outlined,
                          size: 13,
                          color: AppTypography.inkMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            cleanRoomDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: Color(0xFF94A3B8),
                        ),
                      ],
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

  Widget _buildInfoTag({
    required IconData icon,
    required String text,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: AppTypography.clockStatus(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool showResetButton,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: Color(0xFFEAF2FF),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 32, color: _navyDark),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: _navyDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  height: 1.4,
                ),
              ),
              if (showResetButton) ...[
                const SizedBox(height: 14),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _brightBlue,
                    side: const BorderSide(color: _brightBlue),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  onPressed: () => setState(() {
                    _selectedDay = 'Semua';
                    _selectedLevel = ClassLevelFilter.all;
                  }),
                  child: Text(
                    'Tampilkan Semua Jadwal',
                    style: AppTypography.button(
                      fontSize: 12,
                      color: _brightBlue,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
