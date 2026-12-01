import 'dart:io';
import 'package:flutter/widgets.dart';

bool localImageFileExists(String path) {
  final String trimmed = path.trim();
  if (trimmed.isEmpty) return false;
  try {
    return File(trimmed).existsSync();
  } catch (_) {
    return false;
  }
}

Widget? buildLocalImagePreview(
  String path, {
  BoxFit fit = BoxFit.cover,
}) {
  final String trimmed = path.trim();
  if (trimmed.isEmpty) return null;
  try {
    final File file = File(trimmed);
    if (!file.existsSync()) return null;
    return Image.file(
      file,
      fit: fit,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  } catch (_) {
    return null;
  }
}
