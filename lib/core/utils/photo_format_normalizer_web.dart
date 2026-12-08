import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'photo_format_normalizer.dart';

const Set<String> _webNativeExtensions = {
  'jpg',
  'jpeg',
  'jfif',
  'png',
  'webp',
  'gif',
  'avif',
  'svg',
  'apng',
  'ico',
};

const Set<String> _heifExtensions = {
  'heif',
  'heic',
  'heifs',
  'heics',
  'hif',
};

bool _hasHeifMagicBytes(Uint8List bytes) {
  if (bytes.length < 12) return false;
  if (bytes[4] != 0x66 ||
      bytes[5] != 0x74 ||
      bytes[6] != 0x79 ||
      bytes[7] != 0x70) {
    return false;
  }
  final brand = String.fromCharCodes(bytes.sublist(8, 12)).toLowerCase();
  return const {
    'heic',
    'heix',
    'hevc',
    'hevx',
    'heim',
    'heis',
    'hevm',
    'hevs',
    'mif1',
    'msf1',
  }.contains(brand);
}

Uint8List _canvasToJpegBytes(web.HTMLCanvasElement sourceCanvas,
    {int maxDimension = 2048, double quality = 0.90}) {
  final srcW = sourceCanvas.width;
  final srcH = sourceCanvas.height;
  final longest = math.max(srcW, srcH);

  web.HTMLCanvasElement targetCanvas = sourceCanvas;
  if (longest > maxDimension) {
    final scale = maxDimension / longest;
    final dstW = math.max(1, (srcW * scale).round());
    final dstH = math.max(1, (srcH * scale).round());
    targetCanvas = web.HTMLCanvasElement()
      ..width = dstW
      ..height = dstH;
    final targetCtx =
        targetCanvas.getContext('2d') as web.CanvasRenderingContext2D?;
    if (targetCtx != null) {
      targetCtx.drawImage(sourceCanvas, 0, 0, dstW, dstH);
    }
  }

  final dataUrl = targetCanvas.toDataURL('image/jpeg', quality.toJS);
  final commaIdx = dataUrl.indexOf(',');
  if (commaIdx == -1) {
    throw StateError('Canvas toDataURL returned invalid data URL');
  }
  return base64Decode(dataUrl.substring(commaIdx + 1));
}

Future<Uint8List?> _decodeWithLibheifToJpeg(Uint8List bytes) async {
  JSAny? libheifObj = web.window.getProperty('libheif'.toJS);
  if (libheifObj == null || libheifObj.isUndefinedOrNull) {
    return null;
  }

  if (libheifObj.isA<JSFunction>()) {
    final res = (libheifObj as JSFunction).callAsFunction(web.window);
    if (res != null && !res.isUndefinedOrNull) {
      if (res.isA<JSPromise>()) {
        libheifObj = await (res as JSPromise<JSAny>).toDart;
      } else {
        libheifObj = res;
      }
    }
  }

  final decoderCtor =
      (libheifObj as JSObject).getProperty('HeifDecoder'.toJS);
  if (decoderCtor == null || decoderCtor.isUndefinedOrNull) {
    return null;
  }

  final decoder = (decoderCtor as JSFunction).callAsConstructor<JSObject>();
  final imagesAny = decoder.callMethod<JSAny?>('decode'.toJS, bytes.toJS);
  if (imagesAny == null || imagesAny.isUndefinedOrNull) {
    return null;
  }

  final images = imagesAny as JSArray<JSObject>;
  if (images.length == 0) {
    return null;
  }

  final image = images[0];
  final width = (image.callMethod<JSNumber>('get_width'.toJS)).toDartInt;
  final height = (image.callMethod<JSNumber>('get_height'.toJS)).toDartInt;
  if (width <= 0 || height <= 0) {
    return null;
  }

  final canvas = web.HTMLCanvasElement()
    ..width = width
    ..height = height;
  final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
  if (ctx == null) {
    return null;
  }

  final imageData = ctx.createImageData(width.toJS, height);
  final displayCompleter = Completer<void>();

  image.callMethod<JSAny?>(
    'display'.toJS,
    imageData,
    ((JSAny? displayData) {
      if (!displayCompleter.isCompleted) {
        if (displayData == null || displayData.isUndefinedOrNull) {
          displayCompleter.completeError(
            StateError('libheif could not render pixel frame'),
          );
        } else {
          displayCompleter.complete();
        }
      }
    }).toJS,
  );

  await displayCompleter.future.timeout(
    const Duration(seconds: 25),
    onTimeout: () => throw StateError('libheif frame decode timed out'),
  );

  ctx.putImageData(imageData, 0, 0);
  final converted = _canvasToJpegBytes(canvas);
  return converted.isNotEmpty ? converted : null;
}

Future<NormalizedPhoto> normalizePhotoImpl({
  required Uint8List bytes,
  required String fileName,
}) async {
  final dotIdx = fileName.lastIndexOf('.');
  final rawExt = (dotIdx != -1 && dotIdx < fileName.length - 1)
      ? fileName.substring(dotIdx + 1).toLowerCase().trim()
      : 'jpg';
  final ext = rawExt.isNotEmpty ? rawExt : 'jpg';
  final baseName = dotIdx > 0 ? fileName.substring(0, dotIdx) : fileName;

  final isHeif = _heifExtensions.contains(ext) || _hasHeifMagicBytes(bytes);

  // 1. Decode HEIF / HEIC locally via bundled libheif-bundle.js
  String? heifDecodeError;
  if (isHeif) {
    try {
      final jpegBytes = await _decodeWithLibheifToJpeg(bytes);
      if (jpegBytes != null && jpegBytes.isNotEmpty) {
        return NormalizedPhoto(
          bytes: jpegBytes,
          fileName: '$baseName.jpg',
          extension: 'jpg',
        );
      }
      heifDecodeError = 'libheif decoder not loaded on page';
    } catch (e) {
      heifDecodeError = e.toString();
    }
  }

  // 2. Standard browser-renderable formats
  if (!isHeif && _webNativeExtensions.contains(ext)) {
    return NormalizedPhoto(bytes: bytes, fileName: fileName, extension: ext);
  }

  // 3. Fallback: HTMLImageElement -> Canvas JPEG
  try {
    final blobParts = <JSAny>[bytes.toJS].toJS;
    final blob = web.Blob(blobParts);
    final objectUrl = web.URL.createObjectURL(blob);

    try {
      final img = web.HTMLImageElement();
      final completer = Completer<void>();

      img.onload = ((web.Event _) {
        if (!completer.isCompleted) completer.complete();
      }).toJS;
      img.onerror = ((web.Event _) {
        if (!completer.isCompleted) {
          completer.completeError(StateError('Browser cannot decode .$ext'));
        }
      }).toJS;

      img.src = objectUrl;
      await completer.future.timeout(const Duration(seconds: 6));

      final width = img.naturalWidth;
      final height = img.naturalHeight;
      if (width <= 0 || height <= 0) {
        throw StateError('Invalid image dimensions');
      }

      final canvas = web.HTMLCanvasElement()
        ..width = width
        ..height = height;
      final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
      if (ctx == null) {
        throw StateError('2D canvas unavailable');
      }

      ctx.drawImage(img, 0, 0);
      final convertedBytes = _canvasToJpegBytes(canvas);

      return NormalizedPhoto(
        bytes: convertedBytes,
        fileName: '$baseName.jpg',
        extension: 'jpg',
      );
    } finally {
      web.URL.revokeObjectURL(objectUrl);
    }
  } catch (e) {
    if (isHeif) {
      throw StateError(
        'HEIF conversion failed for $fileName (${heifDecodeError ?? e}).',
      );
    }
    return NormalizedPhoto(bytes: bytes, fileName: fileName, extension: ext);
  }
}