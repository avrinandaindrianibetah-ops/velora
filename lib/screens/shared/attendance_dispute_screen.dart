import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/attendance_dispute_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Pengajuan & Verifikasi Koreksi / Sanggahan Kehadiran Siswa.
class AttendanceDisputeScreen extends StatefulWidget {
  final bool staffMode;
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String initialAttendanceDocId;
  final String initialSubject;
  final String initialTanggalKey;
  final String initialCurrentStatus;

  const AttendanceDisputeScreen({
    super.key,
    this.staffMode = false,
    this.studentUid = '',
    this.studentName = '',
    this.studentNisn = '',
    this.studentClass = '',
    this.initialAttendanceDocId = '',
    this.initialSubject = '',
    this.initialTanggalKey = '',
    this.initialCurrentStatus = 'Alpa',
  });

  @override
  State<AttendanceDisputeScreen> createState() =>
      _AttendanceDisputeScreenState();
}

class _AttendanceDisputeScreenState extends State<AttendanceDisputeScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  late final TextEditingController _subjectCtrl;
  late final TextEditingController _dateCtrl;
  final TextEditingController _reasonCtrl = TextEditingController();

  String _selectedAttendanceDocId = '';
  String _currentStatus = 'Alpa';
  String _requestedStatus = 'Hadir';
  String _staffStatusFilter = 'semua';
  bool _isSubmitting = false;
  String _resolvedActorName = 'Guru / Admin';
  late final Stream<List<AttendanceDisputeRecord>> _disputesStream;
  List<({String docId, String subject, String dateKey, String status})>
      _studentRecords =
      <({String docId, String subject, String dateKey, String status})>[];

  @override
  void initState() {
    super.initState();
    _selectedAttendanceDocId = widget.initialAttendanceDocId;
    _subjectCtrl = TextEditingController(text: widget.initialSubject);
    _dateCtrl = TextEditingController(
      text: widget.initialTanggalKey.isNotEmpty
          ? widget.initialTanggalKey
          : AcademicCalendarService.todayWitaDateKey(),
    );
    final String initSt = widget.initialCurrentStatus.trim();
    _currentStatus =
        (initSt == 'Alpa' || initSt == 'Terlambat') ? initSt : 'Alpa';
    final String uid = widget.studentUid.trim().isNotEmpty
        ? widget.studentUid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    _disputesStream = widget.staffMode
        ? AttendanceDisputeService.streamAllDisputes()
        : AttendanceDisputeService.streamForStudent(uid);
    _initScreenData();
  }

  Future<void> _initScreenData() async {
    final String name = await UserFieldHelper.fetchCurrentActorName();
    if (mounted) {
      setState(() => _resolvedActorName = name);
    }
    if (!widget.staffMode) {
      await _loadStudentAttendanceRecords();
    }
  }

  Future<void> _loadStudentAttendanceRecords() async {
    final String uid = widget.studentUid.trim().isNotEmpty
        ? widget.studentUid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    if (uid.isEmpty) return;
    try {
      final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('attendance_records')
          .where(
            Filter.or(
              Filter('uid', isEqualTo: uid),
              Filter('siswa_id', isEqualTo: uid),
              Filter('userId', isEqualTo: uid),
            ),
          )
          .get();
      final List<({String docId, String subject, String dateKey, String status})>
          items =
          <({String docId, String subject, String dateKey, String status})>[];
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        final Map<String, dynamic> d = doc.data();
        final String st = (d['status'] ?? 'Hadir').toString().trim();
        final String lower = st.toLowerCase();
        final bool flaggedLate = lower == 'terlambat' ||
            d['isLate'] == true ||
            d['is_late'] == true ||
            d['terlambat'] == true;
        // Prioritaskan catatan Alpa atau Terlambat yang dapat disanggah
        if (lower == 'alpa' || lower == 'alpha' || flaggedLate) {
          final String subj =
              (d['mataPelajaran'] ?? d['mata_pelajaran'] ?? 'Mata Pelajaran')
                  .toString()
                  .trim();
          final String dt =
              (d['tanggalKey'] ?? d['tanggal_key'] ?? '').toString().trim();
          items.add((
            docId: doc.id,
            subject: subj,
            dateKey: dt.isEmpty
                ? AcademicCalendarService.todayWitaDateKey()
                : dt,
            status: flaggedLate ? 'Terlambat' : 'Alpa',
          ));
        }
      }
      items.sort((a, b) => b.dateKey.compareTo(a.dateKey));
      if (!mounted) return;
      setState(() {
        _studentRecords = items;
        if (_selectedAttendanceDocId.isEmpty && items.isNotEmpty) {
          final first = items.first;
          _selectedAttendanceDocId = first.docId;
          if (_subjectCtrl.text.trim().isEmpty) _subjectCtrl.text = first.subject;
          _dateCtrl.text = first.dateKey;
          _currentStatus = first.status;
        }
      });
    } catch (_) {}
  }

  Future<void> _handleResolveDispute(
    AttendanceDisputeRecord dispute,
    bool approve,
  ) async {
    try {
      await AttendanceDisputeService.resolveDispute(
        dispute: dispute,
        approve: approve,
        reviewerName: _resolvedActorName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Koreksi disetujui & status absensi ${dispute.studentName} diperbarui menjadi ${dispute.requestedStatus}.'
                : 'Pengajuan koreksi ${dispute.studentName} ditolak.',
          ),
          backgroundColor:
              approve ? const Color(0xFF059669) : const Color(0xFFDC2626),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memproses koreksi: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _dateCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  String get _actorName => _resolvedActorName;

  Future<void> _submitDispute() async {
    final String? err = AttendanceDisputeService.validateDisputeInput(
      subject: _subjectCtrl.text,
      requestedStatus: _requestedStatus,
      reason: _reasonCtrl.text,
    );
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: const Color(0xFFB45309),
        ),
      );
      return;
    }

    final String uid = widget.studentUid.trim().isNotEmpty
        ? widget.studentUid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    if (uid.isEmpty) return;

    setState(() => _isSubmitting = true);
    try {
      await AttendanceDisputeService.submitDispute(
        attendanceDocId: _selectedAttendanceDocId,
        studentUid: uid,
        studentName: widget.studentName.isEmpty ? _actorName : widget.studentName,
        studentNisn: widget.studentNisn,
        studentClass: widget.studentClass,
        subject: _subjectCtrl.text.trim(),
        tanggalKey: _dateCtrl.text.trim(),
        currentStatus: _currentStatus,
        requestedStatus: _requestedStatus,
        reason: _reasonCtrl.text.trim(),
      );
      if (!mounted) return;
      _reasonCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pengajuan koreksi kehadiran berhasil dikirim ke Guru / Admin.',
          ),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim pengajuan: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _buildSubmitForm() {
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
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDBEAFE)),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.edit_calendar_outlined,
                  color: _navy,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Ajukan Koreksi Kehadiran',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_studentRecords.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              key: ValueKey<String>('dispute_rec_$_selectedAttendanceDocId'),
              initialValue: _studentRecords
                      .any((r) => r.docId == _selectedAttendanceDocId)
                  ? _selectedAttendanceDocId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pilih Catatan Kehadiran yang Disanggah',
                prefixIcon: Icon(Icons.history_rounded),
              ),
              items: _studentRecords
                  .map(
                    (r) => DropdownMenuItem<String>(
                      value: r.docId,
                      child: Text(
                        '${r.dateKey} • ${r.subject} (${r.status})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (String? docId) {
                if (docId == null) return;
                final picked =
                    _studentRecords.firstWhere((r) => r.docId == docId);
                setState(() {
                  _selectedAttendanceDocId = picked.docId;
                  _subjectCtrl.text = picked.subject;
                  _dateCtrl.text = picked.dateKey;
                  _currentStatus = picked.status;
                });
              },
            ),
            const SizedBox(height: 12),
          ],
          VeloraFormFieldRow(
            left: TextField(
              controller: _subjectCtrl,
              onChanged: (_) {
                if (_selectedAttendanceDocId.isNotEmpty) {
                  setState(() => _selectedAttendanceDocId = '');
                }
              },
              decoration: const InputDecoration(
                labelText: 'Mata Pelajaran / Sesi',
                hintText: 'Masukkan nama mata pelajaran',
                prefixIcon: Icon(Icons.menu_book_outlined),
              ),
            ),
            right: DropdownButtonFormField<String>(
              key: ValueKey<String>('dispute_current_$_currentStatus'),
              initialValue: _currentStatus,
              decoration: const InputDecoration(
                labelText: 'Status Tercatat Saat Ini',
                prefixIcon: Icon(Icons.info_outline_rounded),
              ),
              items: const <String>['Alpa', 'Terlambat']
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _currentStatus = v);
              },
            ),
          ),
          const SizedBox(height: 12),
          VeloraFormFieldRow(
            left: TextField(
              controller: _dateCtrl,
              onChanged: (_) {
                if (_selectedAttendanceDocId.isNotEmpty) {
                  setState(() => _selectedAttendanceDocId = '');
                }
              },
              decoration: const InputDecoration(
                labelText: 'Tanggal (YYYY-MM-DD)',
                prefixIcon: Icon(Icons.calendar_today_rounded),
              ),
            ),
            right: DropdownButtonFormField<String>(
              key: ValueKey<String>('dispute_req_$_requestedStatus'),
              initialValue: _requestedStatus,
              decoration: const InputDecoration(
                labelText: 'Status yang Diajukan',
                prefixIcon: Icon(Icons.check_circle_outline_rounded),
              ),
              items: AttendanceDisputeService.allowedRequestedStatuses
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _requestedStatus = v);
              },
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reasonCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Kronologi / Alasan Sanggahan',
              hintText: 'Tuliskan kronologi kehadiran Anda secara singkat dan jelas',
            ),
          ),
          VeloraFormActionFooter(
            primaryAction: FilledButton.icon(
              onPressed: _isSubmitting ? null : _submitDispute,
              style: FilledButton.styleFrom(
                backgroundColor: _navy,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: const Icon(Icons.send_rounded, size: 17),
              label: const Text('Kirim Pengajuan Koreksi'),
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
        title: widget.staffMode
            ? 'Verifikasi Koreksi Kehadiran'
            : 'Ajukan Koreksi Kehadiran',
        subtitle: widget.staffMode
            ? 'Tinjau sanggahan Alpa/Terlambat dan perbarui absensi siswa'
            : 'Laporkan kekeliruan status kehadiran ke Guru Mapel & Admin',
      ),
      body: StreamBuilder<List<AttendanceDisputeRecord>>(
        stream: _disputesStream,
        builder: (
          BuildContext context,
          AsyncSnapshot<List<AttendanceDisputeRecord>> snap,
        ) {
          final List<AttendanceDisputeRecord> allList =
              snap.data ?? const <AttendanceDisputeRecord>[];
          final int pendingCount =
              allList.where((d) => d.status == DisputeStatus.pending).length;
          final int approvedCount =
              allList.where((d) => d.status == DisputeStatus.approved).length;
          final int rejectedCount =
              allList.where((d) => d.status == DisputeStatus.rejected).length;
          final List<AttendanceDisputeRecord> list = widget.staffMode
              ? allList.where((d) {
                  if (_staffStatusFilter == 'menunggu') {
                    return d.status == DisputeStatus.pending;
                  }
                  if (_staffStatusFilter == 'disetujui') {
                    return d.status == DisputeStatus.approved;
                  }
                  if (_staffStatusFilter == 'ditolak') {
                    return d.status == DisputeStatus.rejected;
                  }
                  return true;
                }).toList()
              : allList;

          final Widget tableCard = LayoutBuilder(
            builder: (BuildContext ctx, BoxConstraints constraints) {
              final Widget table = DesktopDataTableCard(
                emptyTitle: 'Belum ada pengajuan koreksi kehadiran',
                emptySubtitle:
                    'Seluruh pengajuan sanggahan Alpa/Terlambat akan tampil di tabel ini.',
                emptyIcon: Icons.fact_check_outlined,
                columns: [
                  const DesktopTableColumn(
                    label: 'Siswa & Mata Pelajaran',
                    flex: 3,
                  ),
                  const DesktopTableColumn(label: 'Perubahan Status', flex: 2),
                  const DesktopTableColumn(label: 'Status Review', flex: 2),
                  if (widget.staffMode)
                    const DesktopTableColumn(
                      label: 'Aksi',
                      fixedWidth: 160,
                      alignment: Alignment.centerRight,
                    ),
                ],
                rows: list.map((d) {
                  final Color stColor = d.status == DisputeStatus.approved
                      ? const Color(0xFF10B981)
                      : (d.status == DisputeStatus.rejected
                          ? const Color(0xFFDC2626)
                          : const Color(0xFFD97706));
                  return DesktopTableRowData(
                    cells: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${d.studentName} (${d.studentClass}) • ${d.subject}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.cardTitle(
                              fontSize: 13.5,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          Text(
                            '${d.tanggalKey} • ${d.reason}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${d.currentStatus} → ${d.requestedStatus}',
                        style: AppTypography.dataValue(
                          fontSize: 13,
                          color: _navy,
                        ),
                      ),
                      DesktopStatusDot(label: d.status, color: stColor),
                      if (widget.staffMode)
                        if (d.status == DisputeStatus.pending)
                          Wrap(
                            spacing: 6,
                            alignment: WrapAlignment.end,
                            children: [
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: () => _handleResolveDispute(d, true),
                                child: const Text('Setujui'),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFFDC2626),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: () =>
                                    _handleResolveDispute(d, false),
                                child: const Text('Tolak'),
                              ),
                            ],
                          )
                        else
                          Text(
                            d.reviewerName.isEmpty ? '-' : d.reviewerName,
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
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
          );

          final Widget? staffFilterBar = widget.staffMode
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('Semua (${allList.length})'),
                        selected: _staffStatusFilter == 'semua',
                        onSelected: (_) =>
                            setState(() => _staffStatusFilter = 'semua'),
                      ),
                      ChoiceChip(
                        label: Text('Menunggu ($pendingCount)'),
                        selected: _staffStatusFilter == 'menunggu',
                        onSelected: (_) =>
                            setState(() => _staffStatusFilter = 'menunggu'),
                      ),
                      ChoiceChip(
                        label: Text('Disetujui ($approvedCount)'),
                        selected: _staffStatusFilter == 'disetujui',
                        onSelected: (_) =>
                            setState(() => _staffStatusFilter = 'disetujui'),
                      ),
                      ChoiceChip(
                        label: Text('Ditolak ($rejectedCount)'),
                        selected: _staffStatusFilter == 'ditolak',
                        onSelected: (_) =>
                            setState(() => _staffStatusFilter = 'ditolak'),
                      ),
                    ],
                  ),
                )
              : null;

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveLayout.horizontalPadding(context),
              vertical: 20,
            ),
            child: ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              child: widget.staffMode
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (staffFilterBar != null) staffFilterBar,
                        tableCard,
                      ],
                    )
                  : (isDesktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 420, child: _buildSubmitForm()),
                            const SizedBox(width: 22),
                            Expanded(child: tableCard),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildSubmitForm(),
                            const SizedBox(height: 16),
                            tableCard,
                          ],
                        )),
            ),
          );
        },
      ),
    );
  }
}
