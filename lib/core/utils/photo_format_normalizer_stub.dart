import 'dart:typed_data';
import 'photo_format_normalizer.dart';

Future<NormalizedPhoto> normalizePhotoImpl({
  required Uint8List bytes,
  required String fileName,
}) async {
  final dotIdx = fileName.lastIndexOf('.');
  final ext = (dotIdx != -1 && dotIdx < fileName.length - 1)
      ? fileName.substring(dotIdx + 1).toLowerCase().trim()
      : 'jpg';
  return NormalizedPhoto(
    bytes: bytes,
    fileName: fileName,
    extension: ext.isNotEmpty ? ext : 'jpg',
  );
}