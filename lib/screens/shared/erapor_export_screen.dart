import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/erapor_recap_service.dart';
import '../../services/report_export_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Ekspor Rekap Kehadiran Format e-Rapor / Dapodik Semester (S / I / A Otomatis).
class EraporExportScreen extends StatefulWidget {
  final String? initialClass;

  const EraporExportScreen({super.key, this.initialClass});

  @override
  State<EraporExportScreen> createState() => _EraporExportScreenState();
}

class _EraporExportScreenState extends State<EraporExportScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  late String _selectedClass;
  late String _academicYear;
  String _semester = 'Ganjil';
  String _actorName = 'Wali Kelas / Admin';
  bool _isLoading = true;
  bool _isExporting = false;
  List<String> _classOptions = List<String>.from(ClassService.standardClassNames);
  List<EraporStudentRow> _rows = <EraporStudentRow>[];

  @override
  void initState() {
    super.initState();
    _academicYear = AcademicYearHelper.getCurrentAcademicYear();
    final int month = AcademicCalendarService.nowWita().month;
    _semester = (month >= 1 && month <= 6) ? 'Genap' : 'Ganjil';
    final String? norm = widget.initialClass != null
        ? ClassService.normalizeToStandardClassName(widget.initialClass!)
        : null;
    _selectedClass = norm ?? ClassService.standardClassNames.first;
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
    _loadDynamicClasses();
    _computeRecap();
  }

  Future<void> _loadDynamicClasses() async {
    try {
      final List<SchoolClass> fetched = await ClassService.fetchClassesOnce();
      final List<String> dynamicClasses = fetched
          .map((SchoolClass c) => c.nama.trim())
          .where((String n) => n.isNotEmpty)
          .toList();
      if (!mounted || dynamicClasses.isEmpty) return;
      setState(() {
        _classOptions = dynamicClasses;
        if (!_classOptions.contains(_selectedClass)) {
          _selectedClass = _classOptions.first;
        }
      });
    } catch (_) {}
  }

  Future<void> _computeRecap() async {
    setState(() => _isLoading = true);
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final results = await Future.wait<dynamic>([
        db.collection('users').where('role', isEqualTo: 'siswa').get(),
        db.collection('attendance_records').get(),
        db.collection('izin').get(),
        AcademicCalendarService.fetchEventsOnce(),
      ]);

      final QuerySnapshot<Map<String, dynamic>> studentSnap =
          results[0] as QuerySnapshot<Map<String, dynamic>>;
      final QuerySnapshot<Map<String, dynamic>> attSnap =
          results[1] as QuerySnapshot<Map<String, dynamic>>;
      final QuerySnapshot<Map<String, dynamic>> izinSnap =
          results[2] as QuerySnapshot<Map<String, dynamic>>;
      final List<AcademicCalendarEvent> calEvents =
          results[3] as List<AcademicCalendarEvent>;

      final List<({String uid, String nama, String nisn, String kelas})>
          students = studentSnap.docs
              .where((d) => UserFieldHelper.isActiveAccount(d.data()))
              .map((d) {
        final Map<String, dynamic> m = d.data();
        return (
          uid: d.id,
          nama: UserFieldHelper.extractDisplayName(m, fallback: 'Siswa'),
          nisn: UserFieldHelper.extractIdentifier(m),
          kelas: (m['kelas'] ?? '-').toString().trim(),
        );
      }).toList();

      final List<Map<String, dynamic>> approvedLeaves = <Map<String, dynamic>>[];
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in izinSnap.docs) {
        final Map<String, dynamic> d = doc.data();
        final String approvalStatus =
            (d['status'] ?? d['status_verifikasi'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
        if (approvalStatus != 'disetujui' && approvalStatus != 'approved') {
          continue;
        }
        final String jenis = (d['jenis'] ?? 'Izin').toString().trim();
        approvedLeaves.add(<String, dynamic>{
          ...d,
          'status': jenis.isEmpty ? 'Izin' : jenis,
          'status_pengajuan': 'Disetujui',
        });
      }

      final List<Map<String, dynamic>> combinedDocs = <Map<String, dynamic>>[
        ...attSnap.docs.map((d) => d.data()),
        ...approvedLeaves,
      ];

      final List<EraporStudentRow> computed =
          EraporRecapService.computeClassEraporRecap(
        targetClass: _selectedClass,
        students: students,
        attendanceDocs: combinedDocs,
        calendarEvents: calEvents,
        academicYear: _academicYear,
        semester: _semester,
      );

      if (!mounted) return;
      setState(() {
        _rows = computed;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menghitung rekap e-Rapor: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _exportExcel() async {
    if (_rows.isEmpty) return;
    setState(() => _isExporting = true);
    try {
      final Uint8List bytes = EraporRecapService.generateEraporExcelBytes(
        kelas: _selectedClass,
        academicYear: _academicYear,
        semester: _semester,
        rows: _rows,
      );
      if (!mounted) return;
      await ReportExportService.shareBinaryReport(
        context: context,
        fileName:
            'Rekap_eRapor_${ReportExportService.sanitizeFileSegment(_selectedClass)}_$_semester.xlsx',
        bytes: bytes,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        subject: 'Rekap Kehadiran e-Rapor $_selectedClass',
        text: 'Format S / I / A Semester siap salin ke e-Rapor & Dapodik.',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengekspor Excel e-Rapor: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_rows.isEmpty) return;
    setState(() => _isExporting = true);
    try {
      final Uint8List bytes = await ReportExportService.generateEraporPdfBytes(
        kelas: _selectedClass,
        academicYear: _academicYear,
        semester: _semester,
        rows: _rows,
        issuedBy: _actorName,
        registerStamp: true,
      );
      if (!mounted) return;
      await ReportExportService.shareBinaryReport(
        context: context,
        fileName:
            'Rekap_eRapor_${ReportExportService.sanitizeFileSegment(_selectedClass)}_$_semester.pdf',
        bytes: bytes,
        mimeType: 'application/pdf',
        subject: 'Rekap Kehadiran e-Rapor $_selectedClass (PDF Resmi)',
        text: 'Rekap S / I / A Semester lengkap dengan QR Verifikasi Keaslian.',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengekspor PDF e-Rapor: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final int sumSakit = _rows.fold<int>(0, (a, r) => a + r.sakitDays);
    final int sumIzin = _rows.fold<int>(0, (a, r) => a + r.izinDays);
    final int sumAlpa = _rows.fold<int>(0, (a, r) => a + r.alpaDays);

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: 'Rekap Kehadiran e-Rapor / Dapodik',
        subtitle: 'Format S / I / A unik per hari belajar (otomatis mengecualikan Hari Libur)',
        desktopActions: [
          OutlinedButton.icon(
            onPressed: _isExporting || _rows.isEmpty ? null : _exportExcel,
            icon: const Icon(Icons.table_view_rounded, size: 17),
            label: const Text('Unduh Excel (.xlsx)'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _isExporting || _rows.isEmpty ? null : _exportPdf,
            style: FilledButton.styleFrom(backgroundColor: _navy),
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
            label: const Text('Unduh PDF Ber-QR'),
          ),
        ],
        mobileActions: [
          IconButton(
            tooltip: 'Unduh Excel',
            onPressed: _isExporting || _rows.isEmpty ? null : _exportExcel,
            icon: const Icon(Icons.table_view_rounded, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Unduh PDF',
            onPressed: _isExporting || _rows.isEmpty ? null : _exportPdf,
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: 20,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.wide,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: isDesktop ? 230 : double.infinity,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey<String>('erapor_cls_$_selectedClass'),
                        initialValue: _classOptions.contains(_selectedClass)
                            ? _selectedClass
                            : _classOptions.first,
                        decoration: const InputDecoration(
                          labelText: 'Rombel / Kelas',
                          prefixIcon: Icon(Icons.class_outlined),
                        ),
                        items: _classOptions
                            .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _selectedClass = v);
                            _computeRecap();
                          }
                        },
                      ),
                    ),
                    SizedBox(
                      width: isDesktop ? 190 : double.infinity,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey<String>('erapor_yr_$_academicYear'),
                        initialValue: _academicYear,
                        decoration: const InputDecoration(
                          labelText: 'Tahun Ajaran',
                        ),
                        items: AcademicYearHelper.getAcademicYearOptions(
                          includeIfPresent: _academicYear,
                        )
                            .map((y) => DropdownMenuItem(value: y, child: Text(y)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null && v != _academicYear) {
                            setState(() => _academicYear = v);
                            _computeRecap();
                          }
                        },
                      ),
                    ),
                    SizedBox(
                      width: isDesktop ? 170 : double.infinity,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey<String>('erapor_sem_$_semester'),
                        initialValue: _semester,
                        decoration: const InputDecoration(labelText: 'Semester'),
                        items: const ['Ganjil', 'Genap']
                            .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null && v != _semester) {
                            setState(() => _semester = v);
                            _computeRecap();
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  SizedBox(
                    width: isDesktop ? 230 : double.infinity,
                    child: DesktopKpiCard(
                      label: 'Siswa di $_selectedClass',
                      value: '${_rows.length}',
                      icon: Icons.groups_rounded,
                      iconTone: Velora3DIconTone.primary,
                    ),
                  ),
                  SizedBox(
                    width: isDesktop ? 230 : double.infinity,
                    child: DesktopKpiCard(
                      label: 'Akumulasi Sakit (S)',
                      value: '$sumSakit',
                      icon: Icons.medical_services_outlined,
                      iconTone: Velora3DIconTone.info,
                    ),
                  ),
                  SizedBox(
                    width: isDesktop ? 230 : double.infinity,
                    child: DesktopKpiCard(
                      label: 'Akumulasi Izin (I)',
                      value: '$sumIzin',
                      icon: Icons.assignment_turned_in_outlined,
                      iconTone: Velora3DIconTone.warning,
                    ),
                  ),
                  SizedBox(
                    width: isDesktop ? 230 : double.infinity,
                    child: DesktopKpiCard(
                      label: 'Akumulasi Alpa (A)',
                      value: '$sumAlpa',
                      icon: Icons.cancel_outlined,
                      iconTone: sumAlpa > 0
                          ? Velora3DIconTone.danger
                          : Velora3DIconTone.success,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                LayoutBuilder(
                  builder: (BuildContext ctx, BoxConstraints constraints) {
                    final Widget table = DesktopDataTableCard(
                      emptyTitle: 'Belum ada siswa terdaftar di $_selectedClass',
                      columns: const [
                        DesktopTableColumn(label: 'Nama & NISN', flex: 3),
                        DesktopTableColumn(label: 'Hadir', fixedWidth: 68),
                        DesktopTableColumn(label: 'Sakit (S)', fixedWidth: 74),
                        DesktopTableColumn(label: 'Izin (I)', fixedWidth: 70),
                        DesktopTableColumn(label: 'Alpa (A)', fixedWidth: 74),
                        DesktopTableColumn(label: 'Persen', fixedWidth: 78),
                      ],
                      rows: _rows.map((r) {
                        return DesktopTableRowData(
                          cells: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  r.studentName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.cardTitle(
                                    fontSize: 13.5,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                Text(
                                  'NISN: ${r.nisn}',
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                            Text('${r.hadirDays}',
                                style: AppTypography.dataValue(fontSize: 13)),
                            Text('${r.sakitDays}',
                                style: AppTypography.dataValue(fontSize: 13)),
                            Text('${r.izinDays}',
                                style: AppTypography.dataValue(fontSize: 13)),
                            Text(
                              '${r.alpaDays}',
                              style: AppTypography.dataValue(
                                fontSize: 13,
                                color: r.alpaDays > 0
                                    ? const Color(0xFFDC2626)
                                    : AppTypography.inkBody,
                              ),
                            ),
                            Text(
                              '${r.attendancePercent.toStringAsFixed(1)}%',
                              style: AppTypography.dataValue(
                                fontSize: 13,
                                color: _navy,
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    );
                    if (constraints.maxWidth < 680) {
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(width: 680, child: table),
                      );
                    }
                    return table;
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
