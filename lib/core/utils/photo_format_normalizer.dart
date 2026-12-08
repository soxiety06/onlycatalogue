import 'dart:typed_data';

import 'photo_format_normalizer_stub.dart'
    if (dart.library.js_interop) 'photo_format_normalizer_web.dart';

class NormalizedPhoto {
  final Uint8List bytes;
  final String fileName;
  final String extension;

  const NormalizedPhoto({
    required this.bytes,
    required this.fileName,
    required this.extension,
  });
}

class PhotoFormatNormalizer {
  const PhotoFormatNormalizer._();

  /// Converts non-web-standard photo formats (e.g., HEIC/HEIF/TIFF/BMP)
  /// to JPEG/WebP when supported by the runtime, while keeping standard
  /// web formats (JPG, PNG, WebP, GIF, AVIF, SVG) untouched.
  static Future<NormalizedPhoto> normalize({
    required Uint8List bytes,
    required String fileName,
  }) {
    return normalizePhotoImpl(bytes: bytes, fileName: fileName);
  }
}