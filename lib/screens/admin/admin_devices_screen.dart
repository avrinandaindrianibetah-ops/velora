import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/device_binding_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class _AdminDeviceSlot {
  final String docId;
  final String ownerName;
  final String ownerNisn;
  final String ownerClass;
  final String deviceId;
  final String deviceName;
  final Timestamp? lastActive;
  final bool isBound;
  final int slotNumber;
  final int ownerDeviceCount;

  const _AdminDeviceSlot({
    required this.docId,
    required this.ownerName,
    required this.ownerNisn,
    required this.ownerClass,
    required this.deviceId,
    required this.deviceName,
    required this.lastActive,
    required this.isBound,
    required this.slotNumber,
    required this.ownerDeviceCount,
  });
}

class AdminDevicesScreen extends StatefulWidget {
  const AdminDevicesScreen({super.key});

  @override
  State<AdminDevicesScreen> createState() => _AdminDevicesScreenState();
}

class _AdminDevicesScreenState extends State<AdminDevicesScreen> {
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  late final Stream<SecuritySettings> _securityStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _studentsStream;

  String _searchQuery = '';
  String _selectedStatusFilter = 'Semua';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _securityStream = SecuritySettingsService.watchSettings();
    _studentsStream = FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'siswa')
        .snapshots();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty || _selectedStatusFilter != 'Semua';

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  void _resetFilters() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchQuery = '';
      _selectedStatusFilter = 'Semua';
    });
  }

  bool _isStudentAccountActive(Map<String, dynamic> data) {
    final String status =
        (data['status_akun'] ?? data['status'] ?? 'Aktif')
            .toString()
            .toLowerCase()
            .trim();
    return status != 'lulus' &&
        status != 'nonaktif' &&
        status != 'non-aktif' &&
        status != 'tidak aktif';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF3F6FC),
      child: StreamBuilder<SecuritySettings>(
        stream: _securityStream,
        initialData: SecuritySettingsService.cached,
        builder: (context, securitySnapshot) {
          final int activeMaxDevices =
              (securitySnapshot.data ?? SecuritySettingsService.cached)
                  .maxStudentDevices;

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _studentsStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: Color(0xFF0B2454)),
                );
              }
              if (snapshot.hasError && !snapshot.hasData) {
                return Center(
                  child: Text('Gagal memuat data perangkat: ${snapshot.error}'),
                );
              }

              final allStudents = snapshot.data?.docs ?? const [];
              final List<_AdminDeviceSlot> allSlots = [];
              int aktifDevicesCount = 0;
              int belumTertautCount = 0;

              for (final doc in allStudents) {
                final Map<String, dynamic> data = doc.data();
                // Jangan tampilkan siswa berstatus Lulus atau Nonaktif
                if (!_isStudentAccountActive(data)) continue;

                final String ownerName =
                    (data['nama_lengkap'] ?? data['nama'] ?? 'Siswa')
                        .toString()
                        .trim();
                final String ownerNisn = (data['nisn_nip'] ??
                        data['nis_nip'] ??
                        data['nisn'] ??
                        '')
                    .toString()
                    .trim();
                final String ownerClass =
                    (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                        .toString()
                        .trim();
                final List<RegisteredDevice> devices =
                    DeviceBindingService.parseStudentDevices(data);

                if (devices.isEmpty) {
                  belumTertautCount++;
                  allSlots.add(
                    _AdminDeviceSlot(
                      docId: doc.id,
                      ownerName: ownerName.isNotEmpty ? ownerName : 'Siswa',
                      ownerNisn: ownerNisn,
                      ownerClass: ownerClass,
                      deviceId: '',
                      deviceName: 'Belum Ada Perangkat',
                      lastActive: null,
                      isBound: false,
                      slotNumber: 0,
                      ownerDeviceCount: 0,
                    ),
                  );
                } else {
                  aktifDevicesCount += devices.length;
                  for (int i = 0; i < devices.length; i++) {
                    final RegisteredDevice dev = devices[i];
                    allSlots.add(
                      _AdminDeviceSlot(
                        docId: doc.id,
                        ownerName: ownerName.isNotEmpty ? ownerName : 'Siswa',
                        ownerNisn: ownerNisn,
                        ownerClass: ownerClass,
                        deviceId: dev.deviceId,
                        deviceName: dev.deviceName,
                        lastActive: dev.lastActive,
                        isBound: true,
                        slotNumber: i + 1,
                        ownerDeviceCount: devices.length,
                      ),
                    );
                  }
                }
              }

              allSlots.sort((a, b) {
                if (a.isBound != b.isBound) {
                  return a.isBound ? -1 : 1;
                }
                final int nameCmp = a.ownerName
                    .toLowerCase()
                    .compareTo(b.ownerName.toLowerCase());
                if (nameCmp != 0) return nameCmp;
                return a.slotNumber.compareTo(b.slotNumber);
              });

              final int totalPerangkat = aktifDevicesCount + belumTertautCount;

              final String q = _searchQuery.trim().toLowerCase();
              final List<_AdminDeviceSlot> filteredSlots =
                  allSlots.where((slot) {
                if (_selectedStatusFilter == 'Aktif' && !slot.isBound) {
                  return false;
                }
                if (_selectedStatusFilter == 'Tidak Aktif' && slot.isBound) {
                  return false;
                }
                if (q.isEmpty) return true;
                return slot.ownerName.toLowerCase().contains(q) ||
                    slot.ownerNisn.toLowerCase().contains(q) ||
                    slot.ownerClass.toLowerCase().contains(q) ||
                    slot.deviceId.toLowerCase().contains(q) ||
                    slot.deviceName.toLowerCase().contains(q);
              }).toList();

              final double hPad = ResponsiveLayout.horizontalPadding(context);
              final bool isDesktop = ResponsiveLayout.isDesktop(context);
              final bool isWide = !ResponsiveLayout.isMobile(context);

              if (isDesktop) {
                return ResponsivePageContainer(
                  type: ResponsivePageWidth.wide,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. 3 Kartu KPI Desktop Rata Kiri (Tanpa border navy tebal / latar pastel)
                        Row(
                          children: [
                            Expanded(
                              child: DesktopKpiCard(
                                label: 'Total Perangkat',
                                value: '$totalPerangkat',
                                icon: Icons.devices_outlined,
                                iconColor: const Color(0xFF1E5AA8),
                                isActive: _selectedStatusFilter == 'Semua',
                                onTap: () => setState(
                                  () => _selectedStatusFilter = 'Semua',
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: DesktopKpiCard(
                                label: 'Terikat',
                                value: '$aktifDevicesCount',
                                icon: Icons.verified_user_outlined,
                                iconColor: const Color(0xFF10B981),
                                valueColor: const Color(0xFF065F46),
                                isActive: _selectedStatusFilter == 'Aktif',
                                onTap: () => setState(
                                  () => _selectedStatusFilter = 'Aktif',
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: DesktopKpiCard(
                                label: 'Belum Terikat',
                                value: '$belumTertautCount',
                                icon: Icons.smartphone_outlined,
                                iconColor: const Color(0xFF64748B),
                                isActive:
                                    _selectedStatusFilter == 'Tidak Aktif',
                                onTap: () => setState(
                                  () => _selectedStatusFilter = 'Tidak Aktif',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 2. Filter Toolbar Satu Baris (Tab Hitungan + Search Bar Proporsional)
                        DesktopFilterToolbar(
                          options: <DesktopFilterOption>[
                            DesktopFilterOption(
                              value: 'Semua',
                              label: 'Semua',
                              count: totalPerangkat,
                            ),
                            DesktopFilterOption(
                              value: 'Aktif',
                              label: 'Terikat',
                              count: aktifDevicesCount,
                            ),
                            DesktopFilterOption(
                              value: 'Tidak Aktif',
                              label: 'Belum Terikat',
                              count: belumTertautCount,
                            ),
                          ],
                          selectedValue: _selectedStatusFilter,
                          onSelected: (String value) => setState(
                            () => _selectedStatusFilter = value,
                          ),
                          searchController: _searchController,
                          searchFocusNode: _searchFocusNode,
                          searchHint: 'Cari nama siswa, NISN, kelas, atau ID...',
                          searchWidth: 340,
                          onSearchChanged: (String val) =>
                              setState(() => _searchQuery = val),
                          onClearSearch: _clearSearch,
                        ),
                        const SizedBox(height: 16),

                        // 3. Tabel 6 Kolom Anti-Kaku
                        DesktopDataTableCard(
                          columns: const <DesktopTableColumn>[
                            DesktopTableColumn(
                              label: 'Siswa / Pemilik',
                              flex: 26,
                            ),
                            DesktopTableColumn(label: 'Perangkat', flex: 24),
                            DesktopTableColumn(label: 'Slot', flex: 10),
                            DesktopTableColumn(label: 'Status', flex: 14),
                            DesktopTableColumn(
                              label: 'Terakhir Aktif',
                              flex: 16,
                            ),
                            DesktopTableColumn(
                              label: 'Aksi',
                              fixedWidth: 136,
                              alignment: Alignment.centerRight,
                            ),
                          ],
                          emptyIcon: Icons.devices_other_rounded,
                          emptyTitle: _hasActiveFilters
                              ? 'Tidak ada perangkat yang cocok dengan filter saat ini'
                              : 'Belum ada data perangkat siswa',
                          emptyAction: _hasActiveFilters
                              ? OutlinedButton.icon(
                                  onPressed: _resetFilters,
                                  icon: const Icon(
                                    Icons.restart_alt_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Reset Filter'),
                                )
                              : null,
                          rows: filteredSlots.map((_AdminDeviceSlot slot) {
                            final String shortId = slot.deviceId.length > 10
                                ? '...${slot.deviceId.substring(slot.deviceId.length - 8)}'
                                : slot.deviceId;
                            final String ownerMeta = <String>[
                              'Kuota ${slot.ownerDeviceCount}/$activeMaxDevices',
                              if (slot.ownerClass.trim().isNotEmpty &&
                                  slot.ownerClass != '-')
                                slot.ownerClass.trim(),
                            ].join(' • ');

                            return DesktopTableRowData(
                              cells: <Widget>[
                                // 1. Siswa / Pemilik (Utama)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      slot.ownerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.dataValue(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: AppTypography.inkHeading,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      ownerMeta,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.supporting(
                                        fontSize: 12,
                                        color: AppTypography.inkMuted,
                                      ),
                                    ),
                                  ],
                                ),

                                // 2. Perangkat + Potongan ID (Tooltip ID penuh)
                                slot.isBound
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            slot.deviceName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.subtitle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              color: AppTypography.inkHeading,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Tooltip(
                                            message: slot.deviceId,
                                            child: Text(
                                              shortId,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.supporting(
                                                fontSize: 11.5,
                                                color: AppTypography.inkMuted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : Text(
                                        '— Belum tertaut',
                                        style: AppTypography.supporting(
                                          fontSize: 12.5,
                                          color: AppTypography.inkMuted,
                                        ),
                                      ),

                                // 3. Slot
                                Text(
                                  slot.isBound
                                      ? 'Slot ${slot.slotNumber}'
                                      : '—',
                                  style: AppTypography.dataValue(
                                    fontSize: 12.5,
                                    color: slot.isBound
                                        ? AppTypography.inkBody
                                        : AppTypography.inkHint,
                                  ),
                                ),

                                // 4. Status
                                slot.isBound
                                    ? DesktopStatusDot.active()
                                    : DesktopStatusDot.inactive(),

                                // 5. Terakhir Aktif
                                Text(
                                  slot.isBound
                                      ? DeviceBindingService
                                          .formatShortLastActive(
                                          slot.lastActive,
                                          fallback: 'Tersinkron',
                                        )
                                      : '—',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.supporting(
                                    fontSize: 12.5,
                                    color: AppTypography.inkSecondary,
                                  ),
                                ),

                                // 6. Aksi
                                slot.isBound
                                    ? DesktopGhostAction(
                                        label: 'Lepas Tautan',
                                        color: const Color(0xFFDC2626),
                                        onPressed: () => _confirmUnbindDevice(
                                          context,
                                          slot,
                                          activeMaxDevices,
                                        ),
                                      )
                                    : Text(
                                        '—',
                                        style: AppTypography.supporting(
                                          color: AppTypography.inkHint,
                                        ),
                                      ),
                              ],
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ResponsivePageContainer(
                type: ResponsivePageWidth.wide,
                child: Column(
                  children: [
                  // 1. 3 KARTU FILTER STATISTIK PERANGKAT INTERAKTIF REAL-TIME
                  Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildPastelDeviceStat(
                            label: 'Total Perangkat',
                            value: '$totalPerangkat',
                            icon: Icons.smartphone_rounded,
                            iconColor: const Color(0xFF1769D2),
                            bgColor: const Color(0xFFEAF2FF),
                            isSelected: _selectedStatusFilter == 'Semua',
                            onTap: () =>
                                setState(() => _selectedStatusFilter = 'Semua'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildPastelDeviceStat(
                            label: 'Terikat',
                            value: '$aktifDevicesCount',
                            icon: Icons.check_circle_rounded,
                            iconColor: const Color(0xFF19B77A),
                            bgColor: const Color(0xFFE1F7EE),
                            isSelected: _selectedStatusFilter == 'Aktif',
                            onTap: () =>
                                setState(() => _selectedStatusFilter = 'Aktif'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildPastelDeviceStat(
                            label: 'Belum Terikat',
                            value: '$belumTertautCount',
                            icon: Icons.power_settings_new_rounded,
                            iconColor: const Color(0xFF64748B),
                            bgColor: const Color(0xFFF1F5F9),
                            isSelected: _selectedStatusFilter == 'Tidak Aktif',
                            onTap: () => setState(
                              () => _selectedStatusFilter = 'Tidak Aktif',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. KOLOM PENCARIAN PERANGKAT REAL-TIME
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      textInputAction: TextInputAction.search,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      onSubmitted: (_) => _searchFocusNode.unfocus(),
                      style: AppTypography.body(
                        fontSize: 13.5,
                        color: const Color(0xFF0B2454),
                      ),
                      decoration: InputDecoration(
                        hintText: 'Cari nama siswa, NISN, ID, atau perangkat...',
                        hintStyle: AppTypography.supporting(
                          fontSize: 12.5,
                          color: AppTypography.inkHint,
                        ),
                        prefixIcon: IconButton(
                          tooltip: 'Fokus pencarian',
                          onPressed: () => _searchFocusNode.requestFocus(),
                          icon: const Icon(
                            Icons.search_rounded,
                            color: AppTypography.inkMuted,
                            size: 20,
                          ),
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                tooltip: 'Hapus pencarian',
                                onPressed: _clearSearch,
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: AppTypography.inkMuted,
                                  size: 18,
                                ),
                              )
                            : null,
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: Color(0xFF1E5AA8),
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_hasActiveFilters)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 16, 0),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.filter_list_rounded,
                            size: 15,
                            color: AppTypography.inkMuted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Menampilkan ${filteredSlots.length} dari ${allSlots.length} perangkat',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.clockStatus(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppTypography.inkSecondary,
                              ),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF1E5AA8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: _resetFilters,
                            child: Text(
                              'Reset',
                              style: AppTypography.subtitle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF1E5AA8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),

                  // 3. DAFTAR PERANGKAT MULTI-SLOT REAL-TIME (AKSI LEPAS TAUTAN LANGSUNG PER KARTU)
                  Expanded(
                    child: filteredSlots.isEmpty
                        ? Padding(
                            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 16),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 28,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.devices_other_rounded,
                                      size: 40,
                                      color: AppTypography.inkHint,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _hasActiveFilters
                                          ? 'Tidak ada perangkat yang cocok dengan filter saat ini'
                                          : 'Belum ada data perangkat siswa',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.supporting(
                                        fontSize: 13.5,
                                        color: AppTypography.inkMuted,
                                      ),
                                    ),
                                    if (_hasActiveFilters) ...[
                                      const SizedBox(height: 12),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              const Color(0xFF0B1F4B),
                                          side: const BorderSide(
                                            color: Color(0xFFCBD5E1),
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                        onPressed: _resetFilters,
                                        icon: const Icon(
                                          Icons.restart_alt_rounded,
                                          size: 16,
                                        ),
                                        label: Text(
                                          'Reset Filter',
                                          style: AppTypography.button(
                                            fontSize: 12.5,
                                            color: const Color(0xFF0B1F4B),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          )
                        : isWide
                            ? SingleChildScrollView(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 24),
                                child: ResponsiveCardGrid(
                                  mobileColumns: 1,
                                  tabletColumns: 2,
                                  desktopColumns: 2,
                                  spacing: 14,
                                  runSpacing: 12,
                                  children: filteredSlots
                                      .map(
                                        (slot) => _buildDeviceSlotCard(
                                          context,
                                          slot,
                                          activeMaxDevices,
                                          bottomMargin: 0,
                                        ),
                                      )
                                      .toList(),
                                ),
                              )
                            : ListView.builder(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 20),
                                itemCount: filteredSlots.length,
                                itemBuilder: (context, index) =>
                                    _buildDeviceSlotCard(
                                  context,
                                  filteredSlots[index],
                                  activeMaxDevices,
                                  bottomMargin: 10,
                                ),
                              ),
                  ),
                ],
              ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildDeviceSlotCard(
    BuildContext context,
    _AdminDeviceSlot slot,
    int activeMaxDevices, {
    double bottomMargin = 10,
  }) {
    final bool isQuotaFull = slot.ownerDeviceCount >= activeMaxDevices;

    return Container(
      margin: EdgeInsets.only(bottom: bottomMargin),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B2454).withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: slot.isBound
                        ? const [
                            Color(0xFF1769D2),
                            Color(0xFF0B2454),
                          ]
                        : const [
                            Color(0xFFCBD5E1),
                            Color(0xFF94A3B8),
                          ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.smartphone_rounded,
                  color: Colors.white,
                  size: 22,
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
                            slot.deviceName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0B2454),
                            ),
                          ),
                        ),
                        if (slot.isBound) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Slot ${slot.slotNumber}',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      slot.isBound
                          ? 'ID: ${slot.deviceId}'
                          : 'ID: Belum tertaut',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Pemilik: ${slot.ownerName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: !slot.isBound
                                ? const Color(0xFFF1F5F9)
                                : isQuotaFull
                                    ? const Color(0xFFFEF3C7)
                                    : const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${slot.ownerDeviceCount}/$activeMaxDevices',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: !slot.isBound
                                  ? const Color(0xFF64748B)
                                  : isQuotaFull
                                      ? const Color(0xFFB45309)
                                      : const Color(0xFF1769D2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: slot.isBound
                          ? const Color(0xFFE1F7EE)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      slot.isBound ? 'Aktif' : 'Tidak Aktif',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: slot.isBound
                            ? const Color(0xFF19B77A)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Terakhir:\n${DeviceBindingService.formatShortLastActive(slot.lastActive, fallback: slot.isBound ? 'Tersinkron' : 'Belum Masuk')}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 9,
                      color: Color(0xFF64748B),
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (slot.isBound) ...[
            const Divider(
              height: 16,
              color: Color(0xFFE2E8F0),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    backgroundColor: const Color(0xFFFFF5F5),
                    side: const BorderSide(
                      color: Color(0xFFFCA5A5),
                    ),
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => _confirmUnbindDevice(
                    context,
                    slot,
                    activeMaxDevices,
                  ),
                  icon: const Icon(
                    Icons.link_off_rounded,
                    size: 15,
                  ),
                  label: const Text(
                    'Lepas Tautan',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPastelDeviceStat({
    required String label,
    required String value,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(16),
      elevation: isSelected ? 2 : 0,
      shadowColor: const Color(0xFF0B2454).withValues(alpha: 0.16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF0B2454)
                  : iconColor.withValues(alpha: 0.18),
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: iconColor, size: 20),
              const SizedBox(height: 4),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: iconColor == const Color(0xFF19B77A)
                      ? const Color(0xFF19B77A)
                      : const Color(0xFF0B2454),
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected
                      ? const Color(0xFF0B2454)
                      : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmUnbindDevice(
    BuildContext context,
    _AdminDeviceSlot slot,
    int activeMaxDevices,
  ) {
    bool isProcessing = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Konfirmasi Lepas Tautan',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0B2454),
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pemilik Akun: ${slot.ownerName} (${slot.ownerDeviceCount}/$activeMaxDevices)',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF0B2454),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Perangkat: ${slot.deviceName}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'ID Perangkat: ${slot.deviceId}',
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 12),
              const Text(
                'Tindakan ini hanya melepas perangkat terpilih dari akun siswa. Perangkat lain yang masih tertaut (jika ada) akan tetap aktif dan kuota siswa kembali tersedia 1 slot.',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF334155),
                  height: 1.4,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isProcessing ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                minimumSize: const Size(110, 40),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: isProcessing
                  ? null
                  : () async {
                      setDialogState(() => isProcessing = true);
                      try {
                        final DocumentReference<Map<String, dynamic>> userRef =
                            FirebaseFirestore.instance
                                .collection('users')
                                .doc(slot.docId);

                        await FirebaseFirestore.instance
                            .runTransaction((transaction) async {
                          final DocumentSnapshot<Map<String, dynamic>> freshDoc =
                              await transaction.get(userRef);
                          final Map<String, dynamic> freshData =
                              freshDoc.data() ?? <String, dynamic>{};
                          final List<RegisteredDevice> currentDevices =
                              DeviceBindingService.parseStudentDevices(
                            freshData,
                          );
                          final List<RegisteredDevice> remainingDevices =
                              currentDevices
                                  .where((d) => d.deviceId != slot.deviceId)
                                  .toList();

                          transaction.update(
                            userRef,
                            DeviceBindingService.buildFirestorePayload(
                              remainingDevices,
                            ),
                          );
                        });

                        final String actorName = FirebaseAuth
                                .instance.currentUser?.email
                                ?.split('@')
                                .first ??
                            'Admin';
                        await FirebaseFirestore.instance
                            .collection('audit_logs')
                            .add({
                          'action':
                              'Perangkat dilepas: ${slot.deviceName} (${slot.ownerName})',
                          'actor_name': actorName,
                          'category': 'Perangkat',
                          'badge': 'Perangkat',
                          'timestamp': FieldValue.serverTimestamp(),
                        });

                        if (ctx.mounted) Navigator.pop(ctx);
                        NotificationService.scaffoldMessengerKey.currentState
                            ?.showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            content: Text(
                              'Perangkat ${slot.deviceName} milik ${slot.ownerName} berhasil dilepas.',
                            ),
                            backgroundColor: const Color(0xFF19B77A),
                          ),
                        );
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() => isProcessing = false);
                        }
                        NotificationService.scaffoldMessengerKey.currentState
                            ?.showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            content: Text('Gagal melepas tautan: $e'),
                            backgroundColor: const Color(0xFFDC2626),
                          ),
                        );
                      }
                    },
              child: isProcessing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'Lepas Tautan',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
