import 'dart:math';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../theme/app_theme.dart';

class VideoFrameThumbnail extends StatefulWidget {
  final String videoUrl;
  final String seedKey;
  final bool isSelected;

  const VideoFrameThumbnail({
    super.key,
    required this.videoUrl,
    required this.seedKey,
    this.isSelected = false,
  });

  @override
  State<VideoFrameThumbnail> createState() => _VideoFrameThumbnailState();
}

class _VideoFrameThumbnailState extends State<VideoFrameThumbnail> {
  static int _viewCounter = 0;
  late final String _viewType;
  bool _hasError = false;
  bool _isReady = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'oc-video-thumb-${_viewCounter++}';
    _registerFactory();
  }

  void _registerFactory() {
    final uri = Uri.tryParse(widget.videoUrl);
    if (widget.videoUrl.isEmpty || uri == null || !uri.hasScheme) {
      _hasError = true;
      return;
    }

    // Deterministic random factor between 0.15 and 0.75 per video ID
    final rng = Random(widget.seedKey.hashCode);
    final seekFactor = 0.15 + (rng.nextDouble() * 0.60);

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final video = web.HTMLVideoElement()
        ..src = widget.videoUrl
        ..muted = true
        ..playsInline = true
        ..preload = 'metadata'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'cover'
        ..style.pointerEvents = 'none'
        ..style.display = 'block';

      video.onLoadedMetadata.listen((_) {
        final duration = video.duration;
        if (!duration.isNaN && duration.isFinite && duration > 0.5) {
          video.currentTime = duration * seekFactor;
        } else {
          video.currentTime = 0.5;
        }
      });

      video.onSeeked.listen((_) {
        if (mounted) {
          setState(() => _isReady = true);
        }
      });

      video.onError.listen((_) {
        if (mounted) {
          setState(() => _hasError = true);
        }
      });

      return video;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: AppTheme.cardFill,
        child: Center(
          child: Icon(
            Icons.movie_filter_outlined,
            size: 36,
            color: widget.isSelected ? AppTheme.accentRose : Colors.white24,
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: AppTheme.cardFill),
        HtmlElementView(viewType: _viewType),
        if (!_isReady)
          Container(
            color: AppTheme.cardFill,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white30,
                ),
              ),
            ),
          ),
      ],
    );
  }
}