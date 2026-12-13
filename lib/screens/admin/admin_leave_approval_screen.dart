import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class AdminLeaveApprovalScreen extends StatefulWidget {
  const AdminLeaveApprovalScreen({super.key});

  @override
  State<AdminLeaveApprovalScreen> createState() =>
      _AdminLeaveApprovalScreenState();
}

class _AdminLeaveApprovalScreenState extends State<AdminLeaveApprovalScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _amberWaiting = Color(0xFFD97706);
  static const Color _greenApproved = Color(0xFF10B981);
  static const Color _redRejected = Color(0xFFEF4444);

  String _selectedFilter = 'Semua';

  String _normalizeStatus(Map<String, dynamic> data) {
    final String raw = (data['status_pengajuan'] ??
            data['statusVerifikasi'] ??
            data['status_verifikasi'] ??
            'Menunggu')
        .toString()
        .trim()
        .toLowerCase();
    if (raw == 'disetujui' || raw == 'approved' || raw == 'diterima') {
      return 'Disetujui';
    }
    if (raw == 'ditolak' || raw == 'rejected') {
      return 'Ditolak';
    }
    return 'Menunggu';
  }

  DateTime _extractCreatedAt(Map<String, dynamic> data) {
    final dynamic ts = data['createdAt'] ?? data['created_at'];
    if (ts is Timestamp) return ts.toDate();
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _formatDateTime(dynamic rawTs) {
    if (rawTs == null) return 'Baru saja';
    DateTime dt;
    if (rawTs is Timestamp) {
      dt = rawTs.toDate();
    } else if (rawTs is DateTime) {
      dt = rawTs;
    } else {
      return '-';
    }
    
    final DateTime wita = dt.toUtc().add(const Duration(hours: 8));
    const List<String> months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    final String day = wita.day.toString().padLeft(2, '0');
    final String month = months[wita.month - 1];
    final String hour = wita.hour.toString().padLeft(2, '0');
    final String minute = wita.minute.toString().padLeft(2, '0');
    return '$day $month ${wita.year} • $hour:$minute WITA';
  }

  Future<void> _openApprovalPage({
    required String docId,
    required Map<String, dynamic> data,
  }) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _AdminLeaveApprovalDetailPage(
          docId: docId,
          data: data,
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String value,
    required String label,
    required int count,
  }) {
    final bool isSelected = _selectedFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: isSelected,
        showCheckmark: false,
        onSelected: (_) => setState(() => _selectedFilter = value),
        selectedColor: _navyDark,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : _navyDark,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isSelected ? _navyDark : const Color(0xFFE2E8F0),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Persetujuan Izin & Sakit',
        subtitle: 'Verifikasi pengajuan ketidakhadiran siswa & orang tua',
      ),
      body: ResponsivePageContainer(
        type: ResponsivePageWidth.wide,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('izin')
              .orderBy('createdAt', descending: true)
              .limit(200)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  'Gagal memuat data.\n${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: _navyDark),
              );
            }

            final List<QueryDocumentSnapshot<Map<String, dynamic>>> allDocs =
                snapshot.data!.docs;
            
            int cMenunggu = 0;
            int cDisetujui = 0;
            int cDitolak = 0;

            final List<QueryDocumentSnapshot<Map<String, dynamic>>> filtered =
                allDocs.where((doc) {
              final String st = _normalizeStatus(doc.data());
              if (st == 'Menunggu') cMenunggu++;
              if (st == 'Disetujui') cDisetujui++;
              if (st == 'Ditolak') cDitolak++;
              return _selectedFilter == 'Semua' || st == _selectedFilter;
            }).toList();

            filtered.sort((a, b) {
              final DateTime dtA = _extractCreatedAt(a.data());
              final DateTime dtB = _extractCreatedAt(b.data());
              return dtB.compareTo(dtA);
            });

            final double hPad = ResponsiveLayout.horizontalPadding(context);
            final bool isWide = !ResponsiveLayout.isMobile(context);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 8),
                  child: Row(
                    children: [
                      _buildFilterChip(
                          value: 'Semua',
                          label: 'Semua',
                          count: allDocs.length),
                      _buildFilterChip(
                          value: 'Menunggu',
                          label: 'Menunggu',
                          count: cMenunggu),
                      _buildFilterChip(
                          value: 'Disetujui',
                          label: 'Disetujui',
                          count: cDisetujui),
                      _buildFilterChip(
                          value: 'Ditolak',
                          label: 'Ditolak',
                          count: cDitolak),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            _selectedFilter == 'Semua'
                                ? 'Belum ada pengajuan izin atau sakit.'
                                : 'Tidak ada pengajuan berstatus $_selectedFilter.',
                            style: AppTypography.supporting(
                              fontSize: 13.5,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        )
                      : ResponsiveLayout.isDesktop(context)
                          ? SingleChildScrollView(
                              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 32),
                              child: DesktopDataTableCard(
                                columns: const <DesktopTableColumn>[
                                  DesktopTableColumn(label: 'Siswa', flex: 24),
                                  DesktopTableColumn(
                                    label: 'Kelas & Jenis',
                                    flex: 18,
                                  ),
                                  DesktopTableColumn(
                                    label: 'Mata Pelajaran',
                                    flex: 20,
                                  ),
                                  DesktopTableColumn(
                                    label: 'Waktu Pengajuan',
                                    flex: 18,
                                  ),
                                  DesktopTableColumn(label: 'Status', flex: 12),
                                  DesktopTableColumn(
                                    label: 'Aksi',
                                    fixedWidth: 96,
                                    alignment: Alignment.centerRight,
                                  ),
                                ],
                                rows: filtered.map((doc) {
                                  final Map<String, dynamic> data = doc.data();
                                  final String status = _normalizeStatus(data);
                                  final String jenis = (data['jenis'] ??
                                          data['status'] ??
                                          'Izin')
                                      .toString();
                                  final String nama = (data['nama_lengkap'] ??
                                          data['nama'] ??
                                          'Siswa')
                                      .toString();
                                  final String kelas =
                                      (data['kelas'] ?? '-').toString();
                                  final String waktu = _formatDateTime(
                                    data['createdAt'] ?? data['created_at'],
                                  );
                                  final String mapel = (data['mataPelajaran'] ??
                                          data['mapel'] ??
                                          'Seharian')
                                      .toString();
                                  final DesktopStatusDot statusDot =
                                      status == 'Disetujui'
                                          ? DesktopStatusDot.active(
                                              label: 'Disetujui',
                                            )
                                          : status == 'Ditolak'
                                              ? DesktopStatusDot.attendance(
                                                  'Ditolak',
                                                )
                                              : const DesktopStatusDot(
                                                  label: 'Menunggu',
                                                  color: Color(0xFFD97706),
                                                  textColor: Color(0xFF92400E),
                                                );

                                  return DesktopTableRowData(
                                    onTap: () => _openApprovalPage(
                                      docId: doc.id,
                                      data: data,
                                    ),
                                    cells: <Widget>[
                                      Text(
                                        nama,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.dataValue(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppTypography.inkHeading,
                                        ),
                                      ),
                                      Text(
                                        '$kelas • $jenis',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.supporting(
                                          fontSize: 12.5,
                                          color: AppTypography.inkSecondary,
                                        ),
                                      ),
                                      Text(
                                        mapel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.supporting(
                                          fontSize: 12.5,
                                          color: AppTypography.inkSecondary,
                                        ),
                                      ),
                                      Text(
                                        waktu,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.supporting(
                                          fontSize: 12,
                                          color: AppTypography.inkMuted,
                                        ),
                                      ),
                                      statusDot,
                                      DesktopGhostAction(
                                        label: status == 'Menunggu'
                                            ? 'Tinjau'
                                            : 'Detail',
                                        onPressed: () => _openApprovalPage(
                                          docId: doc.id,
                                          data: data,
                                        ),
                                      ),
                                    ],
                                  );
                                }).toList(),
                              ),
                            )
                          : isWide
                          ? SingleChildScrollView(
                              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 32),
                              child: ResponsiveCardGrid(
                                mobileColumns: 1,
                                tabletColumns: 2,
                                desktopColumns: 2,
                                spacing: 14,
                                runSpacing: 12,
                                children: filtered
                                    .map((doc) => _buildLeaveCard(doc))
                                    .toList(),
                              ),
                            )
                          : ListView.separated(
                              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 32),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) =>
                                  _buildLeaveCard(filtered[index]),
                            ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildLeaveCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data();
    final String status = _normalizeStatus(data);
    final String jenis =
        (data['jenis'] ?? data['status'] ?? 'Izin').toString();
    final String nama =
        (data['nama_lengkap'] ?? data['nama'] ?? 'Siswa').toString();
    final String kelas = (data['kelas'] ?? '-').toString();
    final String waktu =
        _formatDateTime(data['createdAt'] ?? data['created_at']);
    final String mapel =
        (data['mataPelajaran'] ?? data['mapel'] ?? 'Seharian').toString();

    Color statusColor = _amberWaiting;
    if (status == 'Disetujui') {
      statusColor = _greenApproved;
    } else if (status == 'Ditolak') {
      statusColor = _redRejected;
    }

    return VeloraHoverCard(
      padding: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openApprovalPage(
        docId: doc.id,
        data: data,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.22),
                  ),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: AppTypography.groupLabel(
                    fontSize: 10.5,
                    color: statusColor,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Text(
                waktu,
                style: AppTypography.caption(
                  fontSize: 11.5,
                  color: AppTypography.inkHint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            nama,
            style: AppTypography.cardTitle(
              fontSize: 15,
              color: _navyDark,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '$kelas • Pengajuan $jenis',
            style: AppTypography.supporting(
              fontSize: 13,
              color: AppTypography.inkSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.menu_book_outlined,
                size: 14,
                color: AppTypography.inkHint,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  mapel,
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AdminLeaveApprovalDetailPage extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> data;

  const _AdminLeaveApprovalDetailPage({
    required this.docId,
    required this.data,
  });

  @override
  State<_AdminLeaveApprovalDetailPage> createState() =>
      _AdminLeaveApprovalDetailPageState();
}

class _AdminLeaveApprovalDetailPageState
    extends State<_AdminLeaveApprovalDetailPage> {
  bool _isProcessing = false;

  Uint8List? _tryDecodeBase64(String? b64) {
    if (b64 == null || b64.isEmpty) return null;
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  Future<void> _updateStatus(String newStatus) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final String actorName = await UserFieldHelper.fetchCurrentActorName();
      final WriteBatch batch = db.batch();
      final String uid =
          (widget.data['siswa_id'] ?? widget.data['userId'] ?? widget.data['uid'] ?? '')
              .toString()
              .trim();
      final String studentName =
          UserFieldHelper.extractDisplayName(widget.data, fallback: 'Siswa');
      final String kelas = (widget.data['kelas'] ?? '').toString().trim();
      final String jenis =
          (widget.data['jenis'] ?? widget.data['status'] ?? 'Izin')
              .toString()
              .trim();
      final String leaveDateKey =
          (widget.data['tanggalKey'] ?? widget.data['tanggal_key'] ?? '')
              .toString()
              .trim();

      // 1. Update dokumen izin
      final DocumentReference<Map<String, dynamic>> izinRef =
          db.collection('izin').doc(widget.docId);
      batch.set(
        izinRef,
        <String, dynamic>{
          'status_pengajuan': newStatus,
          'statusVerifikasi': newStatus,
          'status_verifikasi': newStatus,
          'reviewedBy': actorName,
          'reviewedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      // 2. Sinkronkan attendance_records: bila Ditolak jangan biarkan berstatus Izin/Sakit sah
      final DocumentReference<Map<String, dynamic>> attRef =
          db.collection('attendance_records').doc('izin_${widget.docId}');
      if (newStatus == 'Ditolak') {
        batch.delete(attRef);
      } else {
        batch.set(
          attRef,
          <String, dynamic>{
            if (uid.isNotEmpty) ...<String, dynamic>{
              'uid': uid,
              'userId': uid,
              'siswa_id': uid,
            },
            'nama': studentName,
            'nama_lengkap': studentName,
            if (kelas.isNotEmpty) 'kelas': kelas,
            'status': jenis,
            'mataPelajaran': (widget.data['mataPelajaran'] ??
                    widget.data['mata_pelajaran'] ??
                    'Seharian (Semua Mapel)')
                .toString(),
            'pengajuan_harian': widget.data['pengajuan_harian'] == true,
            'pengajuan_izin': true,
            if (leaveDateKey.isNotEmpty) 'tanggalKey': leaveDateKey,
            'izin_doc_id': widget.docId,
            'status_pengajuan': newStatus,
            'statusVerifikasi': newStatus,
            'status_verifikasi': newStatus,
            'reviewedBy': actorName,
            'reviewedAt': FieldValue.serverTimestamp(),
            'waktu_absen': widget.data['waktu_absen'] ??
                widget.data['createdAt'] ??
                FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }

      await batch.commit();

      // 3. Sinkronkan hanya sesi pada tanggal yang cocok (hindari memindai & menimpa sesi tanggal lama)
      if (uid.isNotEmpty && leaveDateKey.isNotEmpty) {
        final QuerySnapshot<Map<String, dynamic>> sessionsSnap = await db
            .collection('sessions')
            .where('tanggalKey', isEqualTo: leaveDateKey)
            .get();
        for (final QueryDocumentSnapshot<Map<String, dynamic>> sDoc
            in sessionsSnap.docs) {
          final DocumentReference<Map<String, dynamic>> presensiRef =
              sDoc.reference.collection('presensi').doc(uid);
          final DocumentSnapshot<Map<String, dynamic>> pSnap =
              await presensiRef.get();
          final Map<String, dynamic>? pData = pSnap.data();
          if (pSnap.exists && pData?['pengajuan_izin'] == true) {
            if (newStatus == 'Ditolak') {
              await presensiRef.delete();
            } else {
              await presensiRef.set(
                <String, dynamic>{
                  'status_pengajuan': newStatus,
                  'statusVerifikasi': newStatus,
                  'status_verifikasi': newStatus,
                },
                SetOptions(merge: true),
              );
            }
          }
        }
      }

      // 4. Catat log audit & kirim notifikasi kanonik (+ push FCM) balik ke Siswa dan Orang Tua
      await db.collection('audit_logs').add(<String, dynamic>{
        'action': '$newStatus pengajuan $jenis $studentName',
        'actor_name': actorName,
        'category': 'Verifikasi Izin',
        'badge': newStatus,
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (uid.isNotEmpty) {
        await NotificationService.sendDirectUserNotification(
          targetUserId: uid,
          targetRole: 'siswa',
          type: 'leave_verification',
          title: 'Pengajuan $jenis $newStatus',
          body:
              'Pengajuan $jenis tanggal ${leaveDateKey.isEmpty ? 'hari ini' : leaveDateKey} telah $newStatus oleh $actorName.',
          extraData: <String, String>{
            'leaveId': widget.docId,
            'status': newStatus,
          },
        );
      }
      final String parentUid =
          (widget.data['parent_uid'] ?? '').toString().trim();
      if (parentUid.isNotEmpty || uid.isNotEmpty) {
        await NotificationService.sendDirectUserNotification(
          targetUserId: parentUid,
          targetRole: 'ortu',
          targetStudentId: uid,
          type: 'leave_verification',
          title: 'Pengajuan $jenis Anak $newStatus',
          body:
              'Pengajuan $jenis untuk $studentName telah $newStatus oleh $actorName.',
          extraData: <String, String>{
            'leaveId': widget.docId,
            'status': newStatus,
          },
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pengajuan berhasil $newStatus.'),
            backgroundColor:
                newStatus == 'Disetujui' ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> data = widget.data;
    final String jenis = (data['jenis'] ?? data['status'] ?? 'Izin').toString();
    final String nama = (data['nama_lengkap'] ?? data['nama'] ?? 'Siswa').toString();
    final String kelas = (data['kelas'] ?? '-').toString();
    final String nisn = (data['nisn'] ?? data['nis_nip'] ?? '-').toString();
    final String alasan = (data['alasan'] ?? data['keterangan'] ?? '-').toString();
    final String rawStatus = (data['status_verifikasi'] ??
            data['status_pengajuan'] ??
            data['statusVerifikasi'] ??
            'Menunggu')
        .toString()
        .trim()
        .toLowerCase();
    final String status =
        (rawStatus == 'disetujui' || rawStatus == 'approved')
            ? 'Disetujui'
            : (rawStatus == 'ditolak' || rawStatus == 'rejected')
                ? 'Ditolak'
                : 'Menunggu';
    final String kelasDisplay = kelas.toLowerCase().startsWith('kelas ')
        ? kelas
        : 'Kelas $kelas';
    
    final String b64 = (data['lampiran_base64'] ?? data['foto_base64'] ?? '').toString();
    final Uint8List? imageBytes = _tryDecodeBase64(b64);

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final Widget infoCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 26 : 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            nama,
            style: AppTypography.pageTitle(
              fontSize: isDesktop ? 22 : 20,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$kelasDisplay • NISN $nisn',
            style: AppTypography.supporting(
              fontSize: 13.5,
              color: AppTypography.inkMuted,
            ),
          ),
          const SizedBox(height: 20),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 16),
          _buildDetailRow('Jenis', jenis),
          _buildDetailRow('Status', status),
          _buildDetailRow('Alasan', alasan),
          if (status == 'Menunggu') ...[
            const SizedBox(height: 24),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed:
                        _isProcessing ? null : () => _updateStatus('Ditolak'),
                    child: const Text('Tolak'),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed:
                        _isProcessing ? null : () => _updateStatus('Disetujui'),
                    child: _isProcessing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Setujui'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    final Widget attachmentCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 24 : 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('LAMPIRAN SURAT', style: AppTypography.groupLabel()),
          const SizedBox(height: 12),
          if (imageBytes != null)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  imageBytes,
                  fit: BoxFit.contain,
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Center(
                child: Text(
                  'Tidak ada lampiran surat.',
                  style: AppTypography.supporting(
                    fontSize: 13,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const VeloraAdaptivePageHeader(
        title: 'Detail Pengajuan Izin & Sakit',
        subtitle: 'SMA Negeri 2 Tondano',
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: isDesktop ? 24 : 16,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(flex: 6, child: infoCard),
                    const SizedBox(width: 24),
                    Expanded(flex: 6, child: attachmentCard),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    infoCard,
                    const SizedBox(height: 16),
                    attachmentCard,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: AppTypography.supporting(
                color: AppTypography.inkMuted,
                fontSize: 13.5,
              ),
            ),
          ),
          Text(
            ':  ',
            style: AppTypography.supporting(color: AppTypography.inkHint),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.dataValue(
                fontSize: 13.5,
                color: AppTypography.inkHeading,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
