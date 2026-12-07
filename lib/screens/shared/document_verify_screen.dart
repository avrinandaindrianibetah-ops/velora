import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../services/document_authenticity_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Verifikasi Keaslian Dokumen PDF Resmi VELORA (Scan QR `VLRDOC1|...` / Kode Dokumen).
class DocumentVerifyScreen extends StatefulWidget {
  const DocumentVerifyScreen({super.key});

  @override
  State<DocumentVerifyScreen> createState() => _DocumentVerifyScreenState();
}

class _DocumentVerifyScreenState extends State<DocumentVerifyScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _inputCtrl = TextEditingController();
  bool _isVerifying = false;
  bool _showScanner = false;
  DocumentVerificationResult? _result;

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify(String input) async {
    if (_isVerifying) return;
    setState(() {
      _isVerifying = true;
      _showScanner = false;
    });
    final DocumentVerificationResult res =
        await DocumentAuthenticityService.verifyCodeOrQr(input);
    if (!mounted) return;
    setState(() {
      _result = res;
      _isVerifying = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final DocumentVerificationResult? res = _result;

    return Scaffold(
      backgroundColor: _bg,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Verifikasi Keaslian Dokumen',
        subtitle: 'Validasi QR dan kode pengesahan dokumen resmi sekolah',
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: 22,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Velora3DIconBadge(
                          icon: Icons.verified_user_rounded,
                          tone: Velora3DIconTone.primary,
                          size: Velora3DIconSize.large,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Periksa Stempel Digital Dokumen PDF',
                                style: AppTypography.cardTitle(
                                  fontSize: 16,
                                  color: AppTypography.inkHeading,
                                ),
                              ),
                              Text(
                                'Pindai QR di sudut bawah laporan PDF atau masukkan kode VLRDOC-YYYYMMDD-XXXXXX.',
                                style: AppTypography.supporting(
                                  fontSize: 12.5,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (_showScanner) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          height: 240,
                          child: MobileScanner(
                            onDetect: (BarcodeCapture capture) {
                              for (final Barcode b in capture.barcodes) {
                                final String? raw = b.rawValue;
                                if (raw != null && raw.startsWith('VLRDOC1|')) {
                                  _inputCtrl.text = raw;
                                  _verify(raw);
                                  break;
                                }
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _showScanner = false),
                        icon: const Icon(Icons.close_rounded, size: 17),
                        label: const Text('Tutup Kamera Pemindai'),
                      ),
                    ] else
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _showScanner = true),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _navy,
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                        label: const Text('Pindai QR Stempel Dokumen PDF'),
                      ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _inputCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Kode Dokumen atau Payload QR',
                        hintText: 'Contoh: VLRDOC-20260818-A1B2C3',
                        prefixIcon: Icon(Icons.document_scanner_outlined),
                      ),
                      onSubmitted: _verify,
                    ),
                    VeloraFormActionFooter(
                      primaryAction: FilledButton.icon(
                        onPressed: _isVerifying
                            ? null
                            : () => _verify(_inputCtrl.text),
                        style: FilledButton.styleFrom(
                          backgroundColor: _navy,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: _isVerifying
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.search_rounded, size: 18),
                        label: const Text('Verifikasi Dokumen'),
                      ),
                    ),
                  ],
                ),
              ),
              if (res != null) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: res.isValid
                        ? const Color(0xFFF0FDF4)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: res.isValid
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DesktopStatusDot(
                        label: res.isValid
                            ? 'DOKUMEN SAH & TERVERIFIKASI'
                            : 'VERIFIKASI GAGAL / TIDAK SAH',
                        color: res.isValid
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                        textColor: res.isValid
                            ? const Color(0xFF065F46)
                            : const Color(0xFF991B1B),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        res.message,
                        style: AppTypography.body(
                          fontSize: 13.5,
                          color: AppTypography.inkBody,
                        ),
                      ),
                      if (res.document != null) ...[
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        const SizedBox(height: 10),
                        Text(
                          'Kode Dokumen : ${res.document!.docCode}\n'
                          'Jenis Laporan: ${res.document!.documentType}\n'
                          'Judul        : ${res.document!.title}\n'
                          'Diterbitkan  : ${res.document!.issuedBy} (${res.document!.issuedDateKey})\n'
                          'Signature    : ${res.document!.signature}',
                          style: AppTypography.supporting(
                            fontSize: 12.5,
                            color: AppTypography.inkBody,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ],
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
