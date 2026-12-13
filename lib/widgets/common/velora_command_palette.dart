import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/user_field_helper.dart';
import 'velora_3d_icon.dart';

/// Satu item perintah / navigasi cepat pada Command Palette (`Ctrl+K`).
class VeloraCommandItem {
  final String title;
  final String subtitle;
  final String category;
  final IconData icon;
  final Velora3DIconTone tone;
  final VoidCallback onSelect;

  const VeloraCommandItem({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    this.tone = Velora3DIconTone.primary,
    required this.onSelect,
  });
}

/// Hasil direktori pengguna sekolah yang ditemukan dari pencarian cepat.
class VeloraDirectoryUserResult {
  final String uid;
  final String nama;
  final String role;
  final String kelas;
  final String identifier;
  final String email;
  final String status;

  const VeloraDirectoryUserResult({
    required this.uid,
    required this.nama,
    required this.role,
    required this.kelas,
    required this.identifier,
    required this.email,
    required this.status,
  });

  String get roleLabel {
    switch (role) {
      case 'siswa':
        return 'Siswa';
      case 'guru':
        return 'Guru';
      case 'admin':
        return 'Admin';
      case 'operator':
        return 'Operator';
      case 'kepsek':
        return 'Kepala Sekolah';
      case 'wakasek':
        return 'Wakil Kepala Sekolah';
      case 'ortu':
        return 'Orang Tua';
      default:
        return role.isEmpty ? 'Pengguna' : role.toUpperCase();
    }
  }

  String get meta {
    if (role == 'siswa') {
      final List<String> parts = <String>[];
      if (kelas.isNotEmpty) {
        parts.add(
          kelas.toLowerCase().startsWith('kelas ') ? kelas : 'Kelas $kelas',
        );
      }
      if (identifier.isNotEmpty) parts.add('NISN $identifier');
      return parts.isEmpty ? 'Peserta Didik' : parts.join(' • ');
    }
    if (identifier.isNotEmpty) {
      return '$roleLabel • NIP $identifier';
    }
    return email.isNotEmpty ? '$roleLabel • $email' : roleLabel;
  }
}

/// Menampilkan dialog Pencarian Cepat Global (`Ctrl+K` / `Cmd+K`) VELORA.
Future<void> showVeloraCommandPalette({
  required BuildContext context,
  required List<VeloraCommandItem> items,
  bool includeFirestoreUsers = false,
  ValueChanged<VeloraDirectoryUserResult>? onUserSelected,
}) async {
  await showDialog<void>(
    context: context,
    barrierColor: const Color(0xFF0F172A).withValues(alpha: 0.42),
    builder: (BuildContext ctx) => _VeloraCommandPaletteDialog(
      items: items,
      includeFirestoreUsers: includeFirestoreUsers,
      onUserSelected: onUserSelected,
    ),
  );
}

sealed class _PaletteRowEntry {
  const _PaletteRowEntry();
}

class _PaletteActionEntry extends _PaletteRowEntry {
  final VeloraCommandItem item;
  const _PaletteActionEntry(this.item);
}

class _PaletteUserEntry extends _PaletteRowEntry {
  final VeloraDirectoryUserResult user;
  const _PaletteUserEntry(this.user);
}

class _PaletteSection {
  final String title;
  final List<(_PaletteRowEntry entry, int flatIndex)> rows;

  const _PaletteSection({
    required this.title,
    required this.rows,
  });
}

class _VeloraCommandPaletteDialog extends StatefulWidget {
  final List<VeloraCommandItem> items;
  final bool includeFirestoreUsers;
  final ValueChanged<VeloraDirectoryUserResult>? onUserSelected;

  const _VeloraCommandPaletteDialog({
    required this.items,
    required this.includeFirestoreUsers,
    this.onUserSelected,
  });

  @override
  State<_VeloraCommandPaletteDialog> createState() =>
      _VeloraCommandPaletteDialogState();
}

class _VeloraCommandPaletteDialogState
    extends State<_VeloraCommandPaletteDialog> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1D4ED8);
  static const Color _borderColor = Color(0xFFE2E8F0);

  final TextEditingController _queryCtrl = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  List<VeloraDirectoryUserResult> _remoteUsers = <VeloraDirectoryUserResult>[];
  bool _loadedUsers = false;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocusNode.requestFocus();
    });
    if (widget.includeFirestoreUsers) {
      _loadDirectorySnippet();
    }
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDirectorySnippet() async {
    try {
      final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('users')
          .limit(400)
          .get()
          .timeout(const Duration(seconds: 5));
      final List<VeloraDirectoryUserResult> list = snap.docs
          .map((QueryDocumentSnapshot<Map<String, dynamic>> doc) {
            final Map<String, dynamic> d = doc.data();
            final String nama =
                UserFieldHelper.extractDisplayName(d, fallback: '');
            final String role = (d['role'] ?? '').toString().trim().toLowerCase();
            final String kelas = (d['kelas'] ?? '').toString().trim();
            final String idNum =
                UserFieldHelper.extractIdentifier(d, fallback: '');
            final String email = (d['email'] ?? '').toString().trim();
            final String status = (d['status_akademik'] ??
                    d['status_akun'] ??
                    d['status'] ??
                    'Aktif')
                .toString()
                .trim();
            return VeloraDirectoryUserResult(
              uid: doc.id,
              nama: nama,
              role: role,
              kelas: kelas,
              identifier: idNum,
              email: email,
              status: status,
            );
          })
          .where((VeloraDirectoryUserResult u) => u.nama.isNotEmpty)
          .toList()
        ..sort(
          (a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()),
        );
      if (!mounted) return;
      setState(() {
        _remoteUsers = list;
        _loadedUsers = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loadedUsers = true);
    }
  }

  void _executeEntry(_PaletteRowEntry entry) {
    final NavigatorState navigator = Navigator.of(context);
    switch (entry) {
      case _PaletteActionEntry(:final item):
        navigator.pop();
        item.onSelect();
      case _PaletteUserEntry(:final user):
        navigator.pop();
        if (widget.onUserSelected != null) {
          widget.onUserSelected!(user);
        } else {
          _showDefaultUserSummaryDialog(navigator.context, user);
        }
    }
  }

  void _showDefaultUserSummaryDialog(
    BuildContext parentContext,
    VeloraDirectoryUserResult user,
  ) {
    showDialog<void>(
      context: parentContext,
      builder: (BuildContext ctx) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          title: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDBEAFE)),
                ),
                alignment: Alignment.center,
                child: Text(
                  user.nama.isNotEmpty ? user.nama[0].toUpperCase() : 'U',
                  style: AppTypography.cardTitle(
                    fontSize: 16,
                    color: _navyPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      user.nama,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardTitle(
                        fontSize: 15,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.roleLabel,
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
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Divider(height: 20, color: _borderColor),
              if (user.kelas.isNotEmpty)
                _buildUserInfoRow('Kelas', user.kelas),
              if (user.identifier.isNotEmpty)
                _buildUserInfoRow(
                  user.role == 'siswa' ? 'NISN' : 'NIP / ID',
                  user.identifier,
                ),
              if (user.email.isNotEmpty)
                _buildUserInfoRow('Email', user.email),
              _buildUserInfoRow('Status', user.status),
            ],
          ),
          actions: <Widget>[
            if (user.identifier.isNotEmpty || user.email.isNotEmpty)
              TextButton.icon(
                onPressed: () {
                  final String copyVal = user.identifier.isNotEmpty
                      ? user.identifier
                      : user.email;
                  Clipboard.setData(ClipboardData(text: copyVal));
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    SnackBar(
                      content: Text('Disalin ke papan klip: $copyVal'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(
                  user.identifier.isNotEmpty ? 'Salin NISN/NIP' : 'Salin Email',
                ),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _navyPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildUserInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: AppTypography.supporting(
                fontSize: 12.5,
                color: AppTypography.inkMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.dataValue(
                fontSize: 13,
                color: AppTypography.inkHeading,
              ),
            ),
          ),
        ],
      ),
    );
  }

  ({List<_PaletteSection> sections, List<_PaletteRowEntry> flatEntries})
      _buildGroupedResults(String query) {
    final List<VeloraCommandItem> matchedActions = widget.items.where((item) {
      if (query.isEmpty) return true;
      return item.title.toLowerCase().contains(query) ||
          item.subtitle.toLowerCase().contains(query) ||
          item.category.toLowerCase().contains(query);
    }).toList();

    final List<VeloraDirectoryUserResult> matchedUsers =
        query.length >= 2 && _loadedUsers
            ? _remoteUsers
                .where(
                  (VeloraDirectoryUserResult u) =>
                      u.nama.toLowerCase().contains(query) ||
                      u.kelas.toLowerCase().contains(query) ||
                      u.identifier.toLowerCase().contains(query) ||
                      u.email.toLowerCase().contains(query) ||
                      u.roleLabel.toLowerCase().contains(query),
                )
                .take(10)
                .toList()
            : const <VeloraDirectoryUserResult>[];

    final List<_PaletteSection> sections = <_PaletteSection>[];
    final List<_PaletteRowEntry> flatEntries = <_PaletteRowEntry>[];

    // Kelompokkan menu berdasarkan kategori agar tersusun rapi (bukan tumpukan 1 daftar panjang)
    final Map<String, List<VeloraCommandItem>> grouped =
        <String, List<VeloraCommandItem>>{};
    for (final VeloraCommandItem item in matchedActions) {
      final String cat =
          item.category.trim().isEmpty ? 'Menu Lainnya' : item.category.trim();
      grouped.putIfAbsent(cat, () => <VeloraCommandItem>[]).add(item);
    }

    for (final MapEntry<String, List<VeloraCommandItem>> entry
        in grouped.entries) {
      final List<(_PaletteRowEntry, int)> sectionRows =
          <(_PaletteRowEntry, int)>[];
      for (final VeloraCommandItem item in entry.value) {
        final _PaletteActionEntry row = _PaletteActionEntry(item);
        sectionRows.add((row, flatEntries.length));
        flatEntries.add(row);
      }
      sections.add(_PaletteSection(title: entry.key, rows: sectionRows));
    }

    if (matchedUsers.isNotEmpty) {
      final List<(_PaletteRowEntry, int)> userRows =
          <(_PaletteRowEntry, int)>[];
      for (final VeloraDirectoryUserResult user in matchedUsers) {
        final _PaletteUserEntry row = _PaletteUserEntry(user);
        userRows.add((row, flatEntries.length));
        flatEntries.add(row);
      }
      sections.add(
        _PaletteSection(
          title: 'Direktori Pengguna Sekolah',
          rows: userRows,
        ),
      );
    }

    return (sections: sections, flatEntries: flatEntries);
  }

  void _moveSelection(int delta, int total) {
    if (total <= 0) return;
    setState(() {
      _selectedIndex = (_selectedIndex + delta) % total;
      if (_selectedIndex < 0) _selectedIndex += total;
    });
    if (_scrollController.hasClients) {
      final double target = (_selectedIndex * 54.0 - 120.0).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final String q = _queryCtrl.text.trim().toLowerCase();
    final ({
      List<_PaletteSection> sections,
      List<_PaletteRowEntry> flatEntries,
    }) result = _buildGroupedResults(q);
    final int totalCount = result.flatEntries.length;
    final int activeIdx =
        totalCount == 0 ? -1 : _selectedIndex.clamp(0, totalCount - 1);

    final Size viewport = MediaQuery.sizeOf(context);
    final bool isCompact = viewport.width < 640;
    final double topOffset = isCompact ? 24 : 64;
    final double maxDialogHeight = (viewport.height - topOffset - 40).clamp(
      280.0,
      560.0,
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.fromLTRB(
        isCompact ? 12 : 24,
        topOffset,
        isCompact ? 12 : 24,
        24,
      ),
      alignment: Alignment.topCenter,
      child: Focus(
        onKeyEvent: (FocusNode node, KeyEvent event) {
          if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            _moveSelection(1, totalCount);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
            _moveSelection(-1, totalCount);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            Navigator.of(context).pop();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 620,
            maxHeight: maxDialogHeight,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.16),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: _borderColor),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // Bar Input Pencarian
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.search_rounded,
                          color: _navyPrimary,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _queryCtrl,
                            focusNode: _inputFocusNode,
                            textInputAction: TextInputAction.search,
                            style: AppTypography.body(
                              fontSize: 14.5,
                              color: AppTypography.inkHeading,
                            ),
                            onChanged: (_) => setState(() {
                              _selectedIndex = 0;
                            }),
                            onSubmitted: (_) {
                              if (activeIdx >= 0 &&
                                  activeIdx < result.flatEntries.length) {
                                _executeEntry(result.flatEntries[activeIdx]);
                              }
                            },
                            decoration: InputDecoration(
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 4,
                              ),
                              hintText: widget.includeFirestoreUsers
                                  ? 'Cari menu, fitur, siswa, guru, NISN, atau kelas...'
                                  : 'Cari menu atau fitur...',
                              hintStyle: AppTypography.supporting(
                                fontSize: 14,
                                color: AppTypography.inkHint,
                              ),
                            ),
                          ),
                        ),
                        if (_queryCtrl.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Bersihkan pencarian',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppTypography.inkMuted,
                            ),
                            onPressed: () {
                              _queryCtrl.clear();
                              setState(() => _selectedIndex = 0);
                              _inputFocusNode.requestFocus();
                            },
                          ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () => Navigator.of(context).pop(),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: _borderColor),
                            ),
                            child: Text(
                              'ESC',
                              style: AppTypography.groupLabel(
                                fontSize: 10.5,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, thickness: 1, color: _borderColor),

                  // Daftar Hasil Tergrup (Tanpa clipping, tanpa ikon 3D glossy)
                  Flexible(
                    child: totalCount == 0
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 36,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Icon(
                                  Icons.search_off_rounded,
                                  size: 32,
                                  color: AppTypography.inkHint,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Tidak ada hasil untuk "$q"',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.cardTitle(
                                    fontSize: 14,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  widget.includeFirestoreUsers
                                      ? 'Coba kata kunci menu lain, nama siswa/guru, kelas, atau NISN.'
                                      : 'Coba kata kunci nama menu atau layanan lainnya.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.supporting(
                                    fontSize: 12.5,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Scrollbar(
                            controller: _scrollController,
                            thumbVisibility: totalCount > 7,
                            child: ListView(
                              controller: _scrollController,
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                              children: <Widget>[
                                for (int s = 0; s < result.sections.length; s++) ...[
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      10,
                                      s == 0 ? 4 : 14,
                                      10,
                                      6,
                                    ),
                                    child: Text(
                                      result.sections[s].title.toUpperCase(),
                                      style: AppTypography.groupLabel(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppTypography.inkMuted,
                                        letterSpacing: 0.7,
                                      ),
                                    ),
                                  ),
                                  for (final (_PaletteRowEntry entry, int idx)
                                      in result.sections[s].rows)
                                    _buildPaletteRow(
                                      entry: entry,
                                      flatIndex: idx,
                                      isSelected: idx == activeIdx,
                                    ),
                                ],
                              ],
                            ),
                          ),
                  ),

                  // Footer Petunjuk Keyboard & Jumlah Hasil
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      border: Border(top: BorderSide(color: _borderColor)),
                    ),
                    child: Row(
                      children: <Widget>[
                        if (!isCompact) ...[
                          _buildKeyHint('↑↓', 'Pilih'),
                          const SizedBox(width: 12),
                          _buildKeyHint('Enter', 'Buka'),
                          const SizedBox(width: 12),
                          _buildKeyHint('Esc', 'Tutup'),
                        ] else
                          Text(
                            widget.includeFirestoreUsers
                                ? 'Ketik min. 2 huruf untuk mencari pengguna'
                                : 'Ketuk item untuk membuka',
                            style: AppTypography.supporting(
                              fontSize: 11.5,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        const Spacer(),
                        Text(
                          '$totalCount hasil',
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
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeyHint(String keyLabel, String action) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: _borderColor),
          ),
          child: Text(
            keyLabel,
            style: AppTypography.groupLabel(
              fontSize: 10,
              color: AppTypography.inkSecondary,
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          action,
          style: AppTypography.supporting(
            fontSize: 11.5,
            color: AppTypography.inkMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildPaletteRow({
    required _PaletteRowEntry entry,
    required int flatIndex,
    required bool isSelected,
  }) {
    final String title;
    final String subtitle;
    final IconData icon;
    final String? trailingBadge;

    switch (entry) {
      case _PaletteActionEntry(:final item):
        title = item.title;
        subtitle = item.subtitle;
        icon = item.icon;
        trailingBadge = null;
      case _PaletteUserEntry(:final user):
        title = user.nama;
        subtitle = user.meta;
        icon = user.role == 'siswa'
            ? Icons.person_outline_rounded
            : Icons.badge_outlined;
        trailingBadge = user.roleLabel;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (_selectedIndex != flatIndex) {
          setState(() => _selectedIndex = flatIndex);
        }
      },
      child: Material(
        color: isSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: const Color(0xFFEFF6FF),
          splashColor: _accentBlue.withValues(alpha: 0.08),
          onTap: () => _executeEntry(entry),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFFBFDBFE)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: 17,
                    color: isSelected ? _accentBlue : _navyPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.subtitle(
                          fontSize: 13.5,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: isSelected
                              ? _navyPrimary
                              : AppTypography.inkHeading,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailingBadge != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: _borderColor),
                    ),
                    child: Text(
                      trailingBadge,
                      style: AppTypography.supporting(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppTypography.inkSecondary,
                      ),
                    ),
                  ),
                ] else if (isSelected) ...[
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.subdirectory_arrow_left_rounded,
                    size: 15,
                    color: _accentBlue,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
