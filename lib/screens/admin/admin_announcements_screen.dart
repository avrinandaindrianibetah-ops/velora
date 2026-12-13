import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class AdminAnnouncementsScreen extends StatefulWidget {
  const AdminAnnouncementsScreen({super.key});

  @override
  State<AdminAnnouncementsScreen> createState() =>
      _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<AdminAnnouncementsScreen> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _bgSoft = Color(0xFFF8FAFC);

  Future<void> _deleteAnnouncement(String docId) async {
    final bool confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Hapus Pengumuman?'),
            content: const Text(
                'Pengumuman yang dihapus tidak akan lagi muncul di dasbor pengguna.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child:
                    const Text('Hapus', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        ) ??
        false;

    if (confirm) {
      await FirebaseFirestore.instance
          .collection('announcements')
          .doc(docId)
          .delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengumuman berhasil dihapus.')),
        );
      }
    }
  }

  void _openCreateScreen() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => const _CreateAnnouncementScreen(),
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: 'Papan Pengumuman',
        subtitle: 'SMA Negeri 2 Tondano',
        desktopActions: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _navyDark,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _openCreateScreen,
            icon: const Icon(Icons.campaign_outlined, size: 17),
            label: const Text('Buat Siaran'),
          ),
        ],
        mobileActions: const <Widget>[],
      ),
      floatingActionButton: ResponsiveLayout.isMobile(context)
          ? FloatingActionButton.extended(
              onPressed: _openCreateScreen,
              backgroundColor: _navyDark,
              icon: const Icon(Icons.campaign, color: Colors.white),
              label: const Text(
                'Buat Siaran',
                style: TextStyle(color: Colors.white),
              ),
            )
          : null,
      body: ResponsivePageContainer(
        type: ResponsivePageWidth.wide,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('announcements')
              .orderBy('createdAt', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Gagal memuat: ${snapshot.error}'));
            }
            if (!snapshot.hasData) {
              return const Center(
                  child: CircularProgressIndicator(color: _navyDark));
            }

            final docs = snapshot.data!.docs;
            if (docs.isEmpty) {
              return const Center(
                child: Text('Belum ada pengumuman.'),
              );
            }

            final double hPad = ResponsiveLayout.horizontalPadding(context);
            final bool isWide = !ResponsiveLayout.isMobile(context);

            if (isWide) {
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 96),
                child: ResponsiveCardGrid(
                  mobileColumns: 1,
                  tabletColumns: 2,
                  desktopColumns: 2,
                  spacing: 14,
                  runSpacing: 12,
                  children: docs
                      .map((doc) => _buildAnnouncementCard(doc))
                      .toList(),
                ),
              );
            }

            return ListView.separated(
              padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 96),
              itemCount: docs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) =>
                  _buildAnnouncementCard(docs[index]),
            );
          },
        ),
      ),
    );
  }

  Widget _buildAnnouncementCard(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final title = data['title'] ?? 'Tanpa Judul';
    final message = data['message'] ?? '';
    final targetRole = data['target_role'] ?? 'semua';
    final createdAt = _formatDateTime(data['createdAt']);

    Color targetColor = const Color(0xFF1D4ED8);
    String targetLabel = 'Semua';
    if (targetRole == 'siswa') {
      targetColor = const Color(0xFF059669);
      targetLabel = 'Siswa';
    } else if (targetRole == 'guru') {
      targetColor = const Color(0xFFB45309);
      targetLabel = 'Guru';
    } else if (targetRole == 'ortu') {
      targetColor = const Color(0xFF7C3AED);
      targetLabel = 'Orang Tua';
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: targetColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: targetColor.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Text(
                    targetLabel.toUpperCase(),
                    style: AppTypography.groupLabel(
                      fontSize: 10.5,
                      color: targetColor,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                Text(
                  createdAt,
                  style: AppTypography.caption(
                    fontSize: 11.5,
                    color: AppTypography.inkHint,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: AppTypography.cardTitle(
                fontSize: 15,
                color: _navyDark,
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6.0),
          child: Text(
            message,
            style: AppTypography.body(
              fontSize: 13.5,
              color: AppTypography.inkSecondary,
            ),
          ),
        ),
        trailing: IconButton(
          tooltip: 'Hapus pengumuman',
          icon: const Icon(
            Icons.delete_outline_rounded,
            color: Color(0xFFDC2626),
            size: 20,
          ),
          onPressed: () => _deleteAnnouncement(doc.id),
        ),
      ),
    );
  }
}

class _CreateAnnouncementScreen extends StatefulWidget {
  const _CreateAnnouncementScreen();

  @override
  State<_CreateAnnouncementScreen> createState() =>
      _CreateAnnouncementScreenState();
}

class _CreateAnnouncementScreenState extends State<_CreateAnnouncementScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  
  final _titleCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  String _selectedTarget = 'semua';
  bool _isSubmitting = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty || _messageCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul dan isi pengumuman wajib diisi.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final String title = _titleCtrl.text.trim();
      final String message = _messageCtrl.text.trim();
      await FirebaseFirestore.instance.collection('announcements').add({
        'title': title,
        'message': message,
        'target_role': _selectedTarget,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await NotificationService.sendAnnouncementNotification(
        title: title,
        message: message,
        targetRole: _selectedTarget,
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengumuman berhasil disiarkan.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengirim pengumuman: $e')),
        );
      }
    }
  }

  Widget _buildSubmitButton({bool compact = false}) {
    return SizedBox(
      height: compact ? 40 : 48,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: _navyDark,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 10 : 12),
          ),
        ),
        onPressed: _isSubmitting ? null : _submit,
        icon: _isSubmitting
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.campaign_outlined, size: 18),
        label: Text(
          _isSubmitting ? 'Menyiarkan...' : 'Siarkan Pengumuman',
          style: AppTypography.button(
            fontSize: compact ? 13.5 : 14.5,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final String targetDisplay = switch (_selectedTarget) {
      'siswa' => 'Siswa',
      'guru' => 'Guru',
      'ortu' => 'Orang Tua',
      _ => 'Semua Pengguna',
    };

    final Widget composerCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 26 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Target Penerima',
            style: AppTypography.cardTitle(
              fontSize: 14.5,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'semua', label: Text('Semua')),
              ButtonSegment(value: 'siswa', label: Text('Siswa')),
              ButtonSegment(value: 'guru', label: Text('Guru')),
              ButtonSegment(value: 'ortu', label: Text('Orang Tua')),
            ],
            selected: {_selectedTarget},
            onSelectionChanged: (val) {
              setState(() => _selectedTarget = val.first);
            },
          ),
          const SizedBox(height: 20),
          Text(
            'Judul Pengumuman',
            style: AppTypography.cardTitle(
              fontSize: 14.5,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _titleCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Masukkan judul pengumuman sekolah',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Isi Pesan',
            style: AppTypography.cardTitle(
              fontSize: 14.5,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _messageCtrl,
            maxLines: 6,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Tuliskan detail pengumuman secara ringkas dan jelas...',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
              ),
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
          if (isDesktop)
            VeloraFormActionFooter(
              helperNote:
                  'Siaran langsung tampil di papan pengumuman dasbor $targetDisplay.',
              onCancel: _isSubmitting ? null : () => Navigator.of(context).pop(),
              primaryAction: _buildSubmitButton(),
            ),
        ],
      ),
    );

    final Widget previewCard = Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('PRATINJAU SIARAN', style: AppTypography.groupLabel()),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBAE6FD)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(
                  Icons.campaign_rounded,
                  color: Color(0xFF0284C7),
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _titleCtrl.text.trim().isNotEmpty
                            ? _titleCtrl.text.trim()
                            : 'Judul Pengumuman',
                        style: AppTypography.cardTitle(
                          fontSize: 14.5,
                          color: const Color(0xFF075985),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _messageCtrl.text.trim().isNotEmpty
                            ? _messageCtrl.text.trim()
                            : 'Pratinjau isi pengumuman yang akan tampil di dasbor penerima.',
                        style: AppTypography.body(
                          fontSize: 13,
                          color: const Color(0xFF0369A1),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Target penerima: $targetDisplay',
            style: AppTypography.supporting(
              fontSize: 12,
              color: AppTypography.inkMuted,
            ),
          ),
        ],
      ),
    );

    return PopScope(
      canPop: !_isSubmitting,
      child: Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: VeloraAdaptivePageHeader(
        title: 'Buat Siaran Baru',
        subtitle: 'Papan Pengumuman • SMA Negeri 2 Tondano',
        backEnabled: !_isSubmitting,
        onBack: () => Navigator.of(context).maybePop(),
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
                    Expanded(flex: 7, child: composerCard),
                    const SizedBox(width: 24),
                    Expanded(flex: 5, child: previewCard),
                  ],
                )
              : composerCard,
        ),
      ),
      bottomNavigationBar: isDesktop
          ? null
          : VeloraFormBottomBar(
              child: SizedBox(
                width: double.infinity,
                child: _buildSubmitButton(),
              ),
            ),
      ),
    );
  }
}
