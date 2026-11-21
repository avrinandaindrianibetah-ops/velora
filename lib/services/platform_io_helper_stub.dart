import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

/// Implementasi aman untuk Web / platform tanpa dart:io.
Future<bool> checkInternetReachable() async {
  return true;
}

Future<String?> readPlatformFileAsUtf8(PlatformFile file) async {
  final Uint8List bytes = await file.readAsBytes();
  if (bytes.isEmpty) return null;
  return utf8.decode(bytes, allowMalformed: true);
}

Future<XFile> buildCsvExportXFile({
  required String fileName,
  required String csvContent,
}) async {
  return XFile.fromData(
    Uint8List.fromList(utf8.encode(csvContent)),
    mimeType: 'text/csv',
    name: fileName,
  );
}
