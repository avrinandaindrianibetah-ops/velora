import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/school_parent_message_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Ruang Pesan Resmi Terarsip antara Wali Kelas/Sekolah dan Orang Tua (tanpa ekspos nomor pribadi).
class SchoolParentInboxScreen extends StatefulWidget {
  final String senderRole; // 'guru' | 'admin' | 'ortu'
  final String senderName;
  final String initialStudentUid;
  final String initialStudentName;
  final String initialStudentClass;

  const SchoolParentInboxScreen({
    super.key,
    required this.senderRole,
    required this.senderName,
    this.initialStudentUid = '',
    this.initialStudentName = '',
    this.initialStudentClass = '',
  });

  @override
  State<SchoolParentInboxScreen> createState() =>
      _SchoolParentInboxScreenState();
}

class _SchoolParentInboxScreenState extends State<SchoolParentInboxScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _msgCtrl = TextEditingController();
  late String _studentUid;
  late String _studentName;
  late String _studentClass;
  bool _isSending = false;
  List<({String uid, String nama, String kelas})> _students =
      <({String uid, String nama, String kelas})>[];

  bool get _isStaff => const <String>{
        'admin',
        'operator',
        'guru',
        'kepsek',
        'wakasek',
      }.contains(widget.senderRole.trim().toLowerCase());

  @override
  void initState() {
    super.initState();
    _studentUid = widget.initialStudentUid;
    _studentName = widget.initialStudentName;
    _studentClass = widget.initialStudentClass;
    if (_isStaff) {
      _loadStudents();
    }
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStudents() async {
    try {
      final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('users')
          .where('role', isEqualTo: 'siswa')
          .get();
      final List<({String uid, String nama, String kelas})> list = snap.docs
          .where((d) => UserFieldHelper.isActiveAccount(d.data()))
          .map((d) {
            final Map<String, dynamic> m = d.data();
            return (
              uid: d.id,
              nama: UserFieldHelper.extractDisplayName(m, fallback: 'Siswa'),
              kelas: (m['kelas'] ?? '-').toString().trim(),
            );
          })
          .toList()
        ..sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));
      if (!mounted) return;
      setState(() {
        _students = list;
        if (_studentUid.isEmpty && list.isNotEmpty) {
          _studentUid = list.first.uid;
          _studentName = list.first.nama;
          _studentClass = list.first.kelas;
        }
      });
    } catch (_) {}
  }

  Future<void> _send() async {
    final String body = _msgCtrl.text.trim();
    if (body.isEmpty || _studentUid.isEmpty) return;
    final String myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    setState(() => _isSending = true);
    try {
      await SchoolParentMessageService.sendMessage(
        studentUid: _studentUid,
        studentName: _studentName,
        studentClass: _studentClass,
        parentUid: _isStaff ? '' : myUid,
        senderUid: myUid,
        senderName: widget.senderName,
        senderRole: widget.senderRole,
        body: body,
      );
      if (!mounted) return;
      _msgCtrl.clear();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim pesan: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String myUid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: 'Pesan Resmi Sekolah & Orang Tua',
        subtitle: _studentName.isNotEmpty
            ? 'Koordinasi pembinaan $_studentName ($_studentClass)'
            : 'Komunikasi terarsip tanpa membagikan nomor telepon pribadi',
      ),
      body: ResponsivePageContainer(
        type: ResponsivePageWidth.form,
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: 16,
        ),
        child: Column(
          children: [
            if (_isStaff && _students.isNotEmpty) ...[
              StreamBuilder<
                  List<
                      ({
                        String studentUid,
                        String studentName,
                        String kelas,
                        String lastSenderRole,
                        String preview
                      })>>(
                stream: SchoolParentMessageService.streamActiveThreads(),
                builder: (context, threadSnap) {
                  final threads = threadSnap.data ?? const [];
                  if (threads.isEmpty) return const SizedBox.shrink();
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PERCAKAPAN AKTIF (${threads.length})',
                          style: AppTypography.groupLabel(
                            fontSize: 10.5,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: threads.take(8).map((t) {
                            final bool selected = t.studentUid == _studentUid;
                            final bool fromParent = t.lastSenderRole == 'ortu';
                            return ChoiceChip(
                              selected: selected,
                              label: Text(
                                '${t.studentName} (${t.kelas})${fromParent ? ' • Baru' : ''}',
                                style: AppTypography.supporting(
                                  fontSize: 12,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: selected
                                      ? _navy
                                      : AppTypography.inkBody,
                                ),
                              ),
                              onSelected: (_) {
                                setState(() {
                                  _studentUid = t.studentUid;
                                  _studentName = t.studentName;
                                  _studentClass = t.kelas;
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: DropdownButtonFormField<String>(
                  key: ValueKey<String>('inbox_student_$_studentUid'),
                  initialValue: _students.any((s) => s.uid == _studentUid)
                      ? _studentUid
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Pilih Peserta Didik (Orang Tua Terkait)',
                    prefixIcon: Icon(Icons.family_restroom_rounded),
                  ),
                  items: _students
                      .map(
                        (s) => DropdownMenuItem<String>(
                          value: s.uid,
                          child: Text('${s.nama} (${s.kelas})'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final st = _students.firstWhere((e) => e.uid == v);
                    setState(() {
                      _studentUid = st.uid;
                      _studentName = st.nama;
                      _studentClass = st.kelas;
                    });
                  },
                ),
              ),
            ],
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: StreamBuilder<List<SchoolParentMessage>>(
                  stream: SchoolParentMessageService.streamConversation(
                    _studentUid,
                  ),
                  builder: (
                    BuildContext context,
                    AsyncSnapshot<List<SchoolParentMessage>> snap,
                  ) {
                    if (snap.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Gagal memuat percakapan. Pastikan akun sudah tertaut ke siswa atau muat ulang halaman.',
                            textAlign: TextAlign.center,
                            style: AppTypography.supporting(
                              color: const Color(0xFFDC2626),
                            ),
                          ),
                        ),
                      );
                    }
                    final List<SchoolParentMessage> msgs =
                        snap.data ?? const <SchoolParentMessage>[];
                    if (msgs.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Velora3DIconBadge(
                                icon: Icons.forum_outlined,
                                tone: Velora3DIconTone.info,
                                size: Velora3DIconSize.large,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Belum ada percakapan resmi',
                                style: AppTypography.cardTitle(color: _navy),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Mulai komunikasi koordinasi perkembangan kehadiran & belajar siswa di bawah ini.',
                                textAlign: TextAlign.center,
                                style: AppTypography.supporting(
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: msgs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (BuildContext ctx, int idx) {
                        final SchoolParentMessage m = msgs[idx];
                        final bool isMine = m.senderUid == myUid;
                        return Align(
                          alignment: isMine
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isMine
                                    ? _navy
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${m.senderName} (${m.isFromParent ? 'Orang Tua' : 'Sekolah'})',
                                    style: AppTypography.supporting(
                                      fontSize: 11,
                                      color: isMine
                                          ? Colors.white70
                                          : AppTypography.inkMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    m.body,
                                    style: AppTypography.body(
                                      fontSize: 13.5,
                                      color: isMine
                                          ? Colors.white
                                          : AppTypography.inkBody,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    m.timestampLabel,
                                    style: AppTypography.supporting(
                                      fontSize: 10.5,
                                      color: isMine
                                          ? Colors.white60
                                          : AppTypography.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    decoration: const InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      hintText: 'Tulis pesan resmi untuk koordinasi siswa...',
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _isSending ? null : _send,
                  style: FilledButton.styleFrom(
                    backgroundColor: _navy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 15,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.send_rounded, size: 17),
                  label: const Text('Kirim'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
