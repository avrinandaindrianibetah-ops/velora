import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Implementasi berbasis dart:io untuk Android, iOS, Windows, macOS, dan Linux.
Future<bool> checkInternetReachable() async {
  try {
    final List<InternetAddress> result = await InternetAddress.lookup(
      'google.com',
    ).timeout(const Duration(seconds: 5));
    return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}

Future<String?> readPlatformFileAsUtf8(PlatformFile file) async {
  try {
    final Uint8List bytes = await file.readAsBytes();
    if (bytes.isNotEmpty) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  } catch (_) {
    // Fallback membaca via path jika stream/bytes gagal
  }
  final String? filePath = file.path;
  if (filePath == null || filePath.isEmpty) return null;
  return File(filePath).readAsString(encoding: utf8);
}

Future<XFile> buildCsvExportXFile({
  required String fileName,
  required String csvContent,
}) async {
  return buildBinaryExportXFile(
    fileName: fileName,
    bytes: Uint8List.fromList(utf8.encode(csvContent)),
    mimeType: 'text/csv',
  );
}

Future<XFile> buildBinaryExportXFile({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final Directory tempDir = await getTemporaryDirectory();
  final File file = File('${tempDir.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return XFile(
    file.path,
    mimeType: mimeType,
    name: fileName,
  );
}
