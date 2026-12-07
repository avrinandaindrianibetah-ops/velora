import 'package:cloud_firestore/cloud_firestore.dart';

/// Kategori agenda pada Kalender Akademik SMA Negeri 2 Tondano.
enum AcademicEventCategory {
  holiday,
  exam,
  schoolActivity,
  reportCard,
}

extension AcademicEventCategoryX on AcademicEventCategory {
  String get key {
    switch (this) {
      case AcademicEventCategory.holiday:
        return 'libur';
      case AcademicEventCategory.exam:
        return 'ujian';
      case AcademicEventCategory.schoolActivity:
        return 'kegiatan';
      case AcademicEventCategory.reportCard:
        return 'rapor';
    }
  }

  String get label {
    switch (this) {
      case AcademicEventCategory.holiday:
        return 'Hari Libur';
      case AcademicEventCategory.exam:
        return 'Ujian / Evaluasi';
      case AcademicEventCategory.schoolActivity:
        return 'Kegiatan Sekolah';
      case AcademicEventCategory.reportCard:
        return 'Pembagian Rapor';
    }
  }

  static AcademicEventCategory fromKey(String? raw) {
    final String k = (raw ?? '').trim().toLowerCase();
    switch (k) {
      case 'libur':
      case 'holiday':
        return AcademicEventCategory.holiday;
      case 'ujian':
      case 'exam':
        return AcademicEventCategory.exam;
      case 'rapor':
      case 'report':
      case 'report_card':
        return AcademicEventCategory.reportCard;
      default:
        return AcademicEventCategory.schoolActivity;
    }
  }
}

/// Model satu entri Kalender Akademik / Hari Libur Sekolah.
class AcademicCalendarEvent {
  final String id;
  final String title;
  final AcademicEventCategory category;
  final bool isHoliday;
  final String startDateKey; // YYYY-MM-DD (WITA)
  final String endDateKey; // YYYY-MM-DD (WITA)
  final String notes;
  final String createdBy;
  final DateTime? updatedAt;

  const AcademicCalendarEvent({
    required this.id,
    required this.title,
    required this.category,
    required this.isHoliday,
    required this.startDateKey,
    required this.endDateKey,
    this.notes = '',
    this.createdBy = '',
    this.updatedAt,
  });

  bool coversDateKey(String dateKey) {
    final String clean = dateKey.trim();
    if (clean.isEmpty) return false;
    final String effectiveEnd =
        endDateKey.trim().isEmpty ? startDateKey.trim() : endDateKey.trim();
    return clean.compareTo(startDateKey.trim()) >= 0 &&
        clean.compareTo(effectiveEnd) <= 0;
  }

  factory AcademicCalendarEvent.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    final String start = (d['start_date'] ?? d['startDateKey'] ?? '').toString().trim();
    final String end = (d['end_date'] ?? d['endDateKey'] ?? start).toString().trim();
    final AcademicEventCategory cat =
        AcademicEventCategoryX.fromKey(d['category']?.toString());
    final bool holidayFlag = d['is_holiday'] == true ||
        d['isHoliday'] == true ||
        cat == AcademicEventCategory.holiday;
    final dynamic rawUpdated = d['updated_at'] ?? d['created_at'];
    DateTime? parsedUpdated;
    if (rawUpdated is Timestamp) {
      parsedUpdated = rawUpdated.toDate();
    }
    return AcademicCalendarEvent(
      id: doc.id,
      title: (d['title'] ?? 'Agenda Sekolah').toString().trim(),
      category: cat,
      isHoliday: holidayFlag,
      startDateKey: start,
      endDateKey: end.isEmpty ? start : end,
      notes: (d['notes'] ?? '').toString().trim(),
      createdBy: (d['created_by'] ?? '').toString().trim(),
      updatedAt: parsedUpdated,
    );
  }

  Map<String, dynamic> toFirestore({bool includeTimestamp = true}) {
    final String effectiveEnd =
        endDateKey.trim().isEmpty ? startDateKey.trim() : endDateKey.trim();
    return <String, dynamic>{
      'title': title.trim(),
      'category': category.key,
      'is_holiday': isHoliday || category == AcademicEventCategory.holiday,
      'start_date': startDateKey.trim(),
      'end_date': effectiveEnd,
      'notes': notes.trim(),
      'created_by': createdBy.trim(),
      if (includeTimestamp) 'updated_at': FieldValue.serverTimestamp(),
    };
  }
}

/// Layanan terpusat Kalender Akademik & Hari Libur SMA Negeri 2 Tondano.
class AcademicCalendarService {
  AcademicCalendarService._();

  static const String collectionName = 'academic_calendar';

  /// Format tanggal menjadi `YYYY-MM-DD` pada zona waktu WITA (UTC+8).
  static String formatWitaDateKey(DateTime dt, {bool alreadyWita = false}) {
    final DateTime wita =
        alreadyWita ? dt : dt.toUtc().add(const Duration(hours: 8));
    final String y = wita.year.toString().padLeft(4, '0');
    final String m = wita.month.toString().padLeft(2, '0');
    final String d = wita.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime nowWita() => DateTime.now().toUtc().add(const Duration(hours: 8));

  static String todayWitaDateKey() => formatWitaDateKey(nowWita(), alreadyWita: true);

  static String formatReadableDateRange(String startKey, String endKey) {
    final String s = _formatSingleReadable(startKey);
    final String cleanEnd = endKey.trim().isEmpty ? startKey.trim() : endKey.trim();
    if (cleanEnd == startKey.trim()) return s;
    return '$s – ${_formatSingleReadable(cleanEnd)}';
  }

  static String _formatSingleReadable(String key) {
    final List<String> parts = key.trim().split('-');
    if (parts.length != 3) return key;
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final int? month = int.tryParse(parts[1]);
    final int? day = int.tryParse(parts[2]);
    if (month == null || day == null || month < 1 || month > 12) return key;
    return '$day ${months[month - 1]} ${parts[0]}';
  }

  /// Menemukan agenda yang berlaku pada tanggal tertentu (memprioritaskan hari libur).
  static AcademicCalendarEvent? findEventForDate(
    DateTime date,
    List<AcademicCalendarEvent> events, {
    bool alreadyWita = false,
  }) {
    final String key = formatWitaDateKey(date, alreadyWita: alreadyWita);
    AcademicCalendarEvent? fallback;
    for (final AcademicCalendarEvent event in events) {
      if (!event.coversDateKey(key)) continue;
      if (event.isHoliday) return event;
      fallback ??= event;
    }
    return fallback;
  }

  /// Mengecek apakah suatu tanggal merupakan hari libur resmi / cuti sekolah.
  static bool isHolidayDate(
    DateTime date,
    List<AcademicCalendarEvent> events, {
    bool alreadyWita = false,
  }) {
    final AcademicCalendarEvent? event =
        findEventForDate(date, events, alreadyWita: alreadyWita);
    return event != null && event.isHoliday;
  }

  /// Menghitung jumlah hari belajar efektif (Senin–Sabtu) dalam rentang tanggal,
  /// mengecualikan hari Minggu dan seluruh Hari Libur pada kalender akademik.
  static int countWorkingDaysExcludingHolidays({
    required DateTime start,
    required DateTime end,
    required List<AcademicCalendarEvent> events,
    bool includeSaturday = false,
  }) {
    DateTime cursor = DateTime(start.year, start.month, start.day);
    final DateTime endDay = DateTime(end.year, end.month, end.day);
    if (endDay.isBefore(cursor)) return 0;

    int count = 0;
    while (!cursor.isAfter(endDay)) {
      final bool isWeekend = cursor.weekday == DateTime.sunday ||
          (!includeSaturday && cursor.weekday == DateTime.saturday);
      final String key = formatWitaDateKey(cursor, alreadyWita: true);
      final bool isCalHoliday = events.any((e) => e.isHoliday && e.coversDateKey(key));
      if (!isWeekend && !isCalHoliday) {
        count++;
      }
      cursor = cursor.add(const Duration(days: 1));
    }
    return count;
  }

  static Stream<List<AcademicCalendarEvent>> streamEvents() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
      final List<AcademicCalendarEvent> items = snap.docs
          .map(AcademicCalendarEvent.fromDoc)
          .toList()
        ..sort((a, b) => a.startDateKey.compareTo(b.startDateKey));
      return items;
    });
  }

  static Future<List<AcademicCalendarEvent>> fetchEventsOnce() async {
    final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
        .instance
        .collection(collectionName)
        .get()
        .timeout(const Duration(seconds: 6));
    final List<AcademicCalendarEvent> items = snap.docs
        .map(AcademicCalendarEvent.fromDoc)
        .toList()
      ..sort((a, b) => a.startDateKey.compareTo(b.startDateKey));
    return items;
  }

  static Future<void> saveEvent(AcademicCalendarEvent event) async {
    final CollectionReference<Map<String, dynamic>> col =
        FirebaseFirestore.instance.collection(collectionName);
    if (event.id.trim().isEmpty) {
      await col.add(<String, dynamic>{
        ...event.toFirestore(),
        'created_at': FieldValue.serverTimestamp(),
      });
    } else {
      await col.doc(event.id.trim()).set(
            event.toFirestore(),
            SetOptions(merge: true),
          );
    }
  }

  static Future<void> deleteEvent(String id) async {
    if (id.trim().isEmpty) return;
    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(id.trim())
        .delete();
  }

  /// Mengisi agenda dan hari libur nasional standar Tahun Ajaran 2026/2027 secara idempoten.
  static Future<int> seedDefaultSchoolCalendar({
    required String actorName,
  }) async {
    final List<AcademicCalendarEvent> presets = <AcademicCalendarEvent>[
      AcademicCalendarEvent(
        id: 'preset_2026_hut_ri',
        title: 'Hari Kemerdekaan Republik Indonesia ke-81',
        category: AcademicEventCategory.holiday,
        isHoliday: true,
        startDateKey: '2026-08-17',
        endDateKey: '2026-08-17',
        notes: 'Libur Nasional & Upacara Bendera di SMA Negeri 2 Tondano',
        createdBy: actorName,
      ),
      AcademicCalendarEvent(
        id: 'preset_2026_pts_ganjil',
        title: 'Penilaian Tengah Semester (PTS) Ganjil',
        category: AcademicEventCategory.exam,
        isHoliday: false,
        startDateKey: '2026-09-21',
        endDateKey: '2026-09-26',
        notes: 'Pelaksanaan asesmen tengah semester seluruh rombel X, XI, XII',
        createdBy: actorName,
      ),
      AcademicCalendarEvent(
        id: 'preset_2026_hari_guru',
        title: 'Hari Guru Nasional',
        category: AcademicEventCategory.schoolActivity,
        isHoliday: false,
        startDateKey: '2026-11-25',
        endDateKey: '2026-11-25',
        notes: 'Upacara peringatan dan apresiasi pendidik SMA Negeri 2 Tondano',
        createdBy: actorName,
      ),
      AcademicCalendarEvent(
        id: 'preset_2026_pas_ganjil',
        title: 'Penilaian Akhir Semester (PAS) Ganjil',
        category: AcademicEventCategory.exam,
        isHoliday: false,
        startDateKey: '2026-12-07',
        endDateKey: '2026-12-12',
        notes: 'Ujian akhir semester ganjil Tahun Ajaran 2026/2027',
        createdBy: actorName,
      ),
      AcademicCalendarEvent(
        id: 'preset_2026_rapor_ganjil',
        title: 'Pembagian Rapor Semester Ganjil',
        category: AcademicEventCategory.reportCard,
        isHoliday: false,
        startDateKey: '2026-12-19',
        endDateKey: '2026-12-19',
        notes: 'Penyerahan hasil belajar kepada Orang Tua / Wali Murid',
        createdBy: actorName,
      ),
      AcademicCalendarEvent(
        id: 'preset_2026_natal',
        title: 'Hari Raya Natal & Libur Semester Ganjil',
        category: AcademicEventCategory.holiday,
        isHoliday: true,
        startDateKey: '2026-12-21',
        endDateKey: '2027-01-03',
        notes: 'Libur resmi Natal, Tahun Baru, dan jeda antar semester',
        createdBy: actorName,
      ),
      AcademicCalendarEvent(
        id: 'preset_2027_paskah',
        title: 'Wafat Isa Almasih (Jumat Agung)',
        category: AcademicEventCategory.holiday,
        isHoliday: true,
        startDateKey: '2027-03-26',
        endDateKey: '2027-03-26',
        notes: 'Hari Libur Nasional',
        createdBy: actorName,
      ),
      AcademicCalendarEvent(
        id: 'preset_2027_hardiknas',
        title: 'Hari Pendidikan Nasional',
        category: AcademicEventCategory.schoolActivity,
        isHoliday: false,
        startDateKey: '2027-05-02',
        endDateKey: '2027-05-02',
        notes: 'Kegiatan upacara dan literasi sekolah',
        createdBy: actorName,
      ),
      AcademicCalendarEvent(
        id: 'preset_2027_pat_genap',
        title: 'Penilaian Akhir Tahun (PAT) / Kenaikan Kelas',
        category: AcademicEventCategory.exam,
        isHoliday: false,
        startDateKey: '2027-06-07',
        endDateKey: '2027-06-12',
        notes: 'Evaluasi akhir tahun ajaran untuk seluruh peserta didik',
        createdBy: actorName,
      ),
    ];

    final FirebaseFirestore db = FirebaseFirestore.instance;
    final WriteBatch batch = db.batch();
    for (final AcademicCalendarEvent preset in presets) {
      batch.set(
        db.collection(collectionName).doc(preset.id),
        <String, dynamic>{
          ...preset.toFirestore(),
          'created_at': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    }
    await batch.commit();
    return presets.length;
  }
}
