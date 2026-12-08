import 'package:chewie/chewie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/media_lightbox_dialog.dart';
import '../../../core/widgets/protected_media_box.dart';
import '../../../core/widgets/video_frame_thumbnail.dart';
import '../../directory/data/model_repository.dart';
import '../data/media_repository.dart';

class VideoPlayerScreen extends ConsumerStatefulWidget {
  final String modelId;
  final String category;

  const VideoPlayerScreen({
    super.key,
    required this.modelId,
    required this.category,
  });

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  static const List<String> _fallbackTitles = [
    'After Hours Teaser',
    'Private Lens',
    'Midnight Mood',
    'Behind the Curtain',
    'VIP Preview',
    'Uncut Reel',
    'Secret Session',
    'Exclusive Drop',
  ];

  int _selectedIndex = 0;
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  String? _loadedVideoId;
  int _loadToken = 0;
  bool _isInitializing = false;
  bool _isMuted = true;
  String? _playerError;
  String? _failedVideoUrl;

  String _resolveVideoTitle(MediaItem item, int index) {
    final raw = item.title.trim();
    if (raw.isNotEmpty &&
        !RegExp(r'^clip\s*#?\d+$', caseSensitive: false).hasMatch(raw)) {
      return raw;
    }
    return _fallbackTitles[index % _fallbackTitles.length];
  }

  @override
  void dispose() {
    _loadToken++;
    _disposeControllers();
    super.dispose();
  }

  void _disposeControllers() {
    _chewieController?.dispose();
    _chewieController = null;
    _videoController?.dispose();
    _videoController = null;
  }

  Future<void> _openDirectMediaUrl(String rawUrl) async {
    final uri = ModelRepository.parseSafeHttpsUrl(rawUrl) ?? Uri.tryParse(rawUrl);
    if (uri == null || !uri.hasScheme) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _initializeVideo(MediaItem item) async {
    if (_loadedVideoId == item.id && _chewieController != null) return;

    final currentToken = ++_loadToken;

    setState(() {
      _isInitializing = true;
      _playerError = null;
      _failedVideoUrl = null;
      _loadedVideoId = item.id;
    });

    _disposeControllers();

    final cleanUrl = item.mediaUrl.trim();
    final uri = Uri.tryParse(cleanUrl);
    if (cleanUrl.isEmpty || uri == null || !uri.hasScheme) {
      if (mounted && currentToken == _loadToken) {
        setState(() {
          _isInitializing = false;
          _playerError = 'Video stream URL is not configured yet.';
        });
      }
      return;
    }

    VideoPlayerController? videoCtrl;
    try {
      videoCtrl = VideoPlayerController.networkUrl(uri);
      await videoCtrl.initialize();

      if (!mounted || currentToken != _loadToken) {
        await videoCtrl.dispose();
        return;
      }

      await videoCtrl.setVolume(_isMuted ? 0.0 : 1.0);
      await videoCtrl.setLooping(true);

      final actualRatio = videoCtrl.value.aspectRatio > 0
          ? videoCtrl.value.aspectRatio
          : (item.aspectRatio > 0 ? item.aspectRatio : 16 / 9);

      final chewieCtrl = ChewieController(
        videoPlayerController: videoCtrl,
        aspectRatio: actualRatio,
        autoPlay: true,
        looping: true,
        showControls: true,
        allowMuting: true,
        allowFullScreen: true,
        materialProgressColors: ChewieProgressColors(
          playedColor: AppTheme.accentRose,
          handleColor: AppTheme.accentRose,
          bufferedColor: Colors.white38,
          backgroundColor: Colors.white12,
        ),
        errorBuilder: (context, errorMessage) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Playback error: $errorMessage',
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () => _openDirectMediaUrl(cleanUrl),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Open Stream Directly'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentCyan,
                      foregroundColor: Colors.black,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (!mounted || currentToken != _loadToken) {
        chewieCtrl.dispose();
        await videoCtrl.dispose();
        return;
      }

      setState(() {
        _videoController = videoCtrl;
        _chewieController = chewieCtrl;
        _isInitializing = false;
      });

      ref.read(mediaRepositoryProvider).logEvent(
            modelId: widget.modelId,
            mediaId: item.id,
            category: 'all',
            eventType: 'video_view',
          );
    } catch (_) {
      await videoCtrl?.dispose();
      if (mounted && currentToken == _loadToken) {
        setState(() {
          _isInitializing = false;
          _failedVideoUrl = cleanUrl;
          _playerError =
              'This video format or codec cannot be decoded inline on this browser.';
        });
      }
    }
  }

  Future<void> _toggleMute() async {
    final ctrl = _videoController;
    if (ctrl == null) return;
    final nextMuted = !_isMuted;
    await ctrl.setVolume(nextMuted ? 0.0 : 1.0);
    if (mounted) {
      setState(() => _isMuted = nextMuted);
    }
  }

  Future<void> _openVideoLightbox(int index, List<MediaItem> videos) async {
    if (index < 0 || index >= videos.length) return;
    setState(() => _selectedIndex = index);

    await _videoController?.pause();

    ref.read(mediaRepositoryProvider).logEvent(
          modelId: widget.modelId,
          mediaId: videos[index].id,
          category: 'all',
          eventType: 'video_view',
        );

    if (!mounted) return;
    await MediaLightboxDialog.show(
      context,
      items: videos,
      initialIndex: index,
    );
  }

  Future<void> _unlockExclusiveContent(String exclusiveUrl) async {
    await ref.read(mediaRepositoryProvider).logEvent(
          modelId: widget.modelId,
          category: 'all',
          eventType: 'exclusive_click',
        );

    final uri = ModelRepository.parseSafeHttpsUrl(exclusiveUrl);
    if (uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Exclusive link is not configured for this creator.'),
          ),
        );
      }
      return;
    }

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open exclusive link.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error launching exclusive link.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final modelAsync = ref.watch(modelByIdProvider(widget.modelId));
    final videosAsync = ref.watch(
      mediaListProvider((
        modelId: widget.modelId,
        category: 'all',
        mediaType: MediaType.video,
      )),
    );

    final safeId = Uri.encodeComponent(widget.modelId);

    return GradientScaffold(
      body: videosAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppTheme.accentRose),
        ),
        error: (err, _) => Center(
          child: Text(
            err.toString(),
            style: const TextStyle(color: Colors.white),
          ),
        ),
        data: (videos) {
          if (videos.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'No videos available yet.',
                    style: TextStyle(color: Colors.white70, fontSize: 16),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => context.go('/creator/$safeId'),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back to Profile'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentRose,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            );
          }

          final currentIndex = _selectedIndex.clamp(0, videos.length - 1);
          final activeVideo = videos[currentIndex];

          if (_loadedVideoId != activeVideo.id && !_isInitializing) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _loadedVideoId != activeVideo.id) {
                _initializeVideo(activeVideo);
              }
            });
          }

          final effectiveRatio = (_videoController != null &&
                  _videoController!.value.isInitialized &&
                  _videoController!.value.aspectRatio > 0)
              ? _videoController!.value.aspectRatio
              : (activeVideo.aspectRatio > 0 ? activeVideo.aspectRatio : 16 / 9);
          final isPortrait = effectiveRatio < 1.0;

          final modelName =
              modelAsync.value?.name ?? 'Creator ${widget.modelId}';
          final exclusiveUrl = modelAsync.value?.onlyfansUrl ?? '';

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => context.go('/'),
                            child: SizedBox(
                              width: 170,
                              height: 48,
                              child: Transform.scale(
                                scale: 1.2,
                                alignment: Alignment.centerLeft,
                                child: Image.asset(
                                  'assets/images/only_catalogue_logo_2.png',
                                  fit: BoxFit.contain,
                                  alignment: Alignment.centerLeft,
                                  errorBuilder: (_, _, _) => const Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'OnlyCatalogue',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 20,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => context.go('/creator/$safeId'),
                          icon: const Icon(Icons.arrow_back_rounded, size: 16),
                          label: Text(
                            modelName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: AppTheme.surfaceElevated,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    Text(
                      'Videos (${currentIndex + 1}/${videos.length})',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 16),

                    Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        constraints: BoxConstraints(
                          maxWidth: isPortrait ? 360 : 820,
                          maxHeight: isPortrait ? 640 : 480,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                          boxShadow: AppTheme.elevatedCardShadow,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: AspectRatio(
                          aspectRatio: effectiveRatio,
                          child: ProtectedMediaBox(
                            watermarkText: '@OnlyCatalogue',
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (_isInitializing)
                                  const Center(
                                    child: CircularProgressIndicator(
                                      color: AppTheme.accentRose,
                                    ),
                                  )
                                else if (_playerError != null)
                                  Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.movie_filter_outlined,
                                            color: AppTheme.accentRose,
                                            size: 36,
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            _playerError!,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 13,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                          const SizedBox(height: 14),
                                          Wrap(
                                            spacing: 10,
                                            runSpacing: 8,
                                            alignment: WrapAlignment.center,
                                            children: [
                                              if (_failedVideoUrl != null &&
                                                  _failedVideoUrl!.isNotEmpty)
                                                ElevatedButton.icon(
                                                  onPressed: () =>
                                                      _openDirectMediaUrl(
                                                    _failedVideoUrl!,
                                                  ),
                                                  icon: const Icon(
                                                    Icons.open_in_new_rounded,
                                                    size: 16,
                                                  ),
                                                  label: const Text(
                                                    'Open / Download File',
                                                  ),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        AppTheme.accentCyan,
                                                    foregroundColor: Colors.black,
                                                  ),
                                                ),
                                              if (videos.length > 1)
                                                OutlinedButton.icon(
                                                  onPressed: () {
                                                    final nextIdx =
                                                        (currentIndex + 1) %
                                                            videos.length;
                                                    setState(() =>
                                                        _selectedIndex = nextIdx);
                                                    _initializeVideo(
                                                      videos[nextIdx],
                                                    );
                                                  },
                                                  icon: const Icon(
                                                    Icons.skip_next_rounded,
                                                    size: 16,
                                                  ),
                                                  label:
                                                      const Text('Next Video'),
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor:
                                                        Colors.white,
                                                    side: const BorderSide(
                                                      color: Colors.white30,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                else if (_chewieController != null)
                                  Chewie(controller: _chewieController!),

                                if (!_isInitializing &&
                                    _chewieController != null)
                                  Positioned(
                                    top: 12,
                                    left: 12,
                                    right: 12,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Material(
                                          color: Colors.black.withValues(
                                            alpha: 0.68,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            onTap: () => _openVideoLightbox(
                                              currentIndex,
                                              videos,
                                            ),
                                            child: const Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 11,
                                                vertical: 6,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.open_in_full_rounded,
                                                    color: Colors.white,
                                                    size: 14,
                                                  ),
                                                  SizedBox(width: 5),
                                                  Text(
                                                    'Popup',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        Material(
                                          color: Colors.black.withValues(
                                            alpha: 0.68,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            onTap: _toggleMute,
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 6,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    _isMuted
                                                        ? Icons
                                                            .volume_off_rounded
                                                        : Icons
                                                            .volume_up_rounded,
                                                    color: _isMuted
                                                        ? AppTheme.accentRose
                                                        : Colors.white,
                                                    size: 16,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    _isMuted
                                                        ? 'Unmute'
                                                        : 'Mute',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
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

                    const SizedBox(height: 18),

                    Center(
                      child: ElevatedButton.icon(
                        onPressed: () => _unlockExclusiveContent(exclusiveUrl),
                        icon: const Icon(Icons.lock_open_rounded, size: 19),
                        label: const Text(
                          'Watch Full Videos',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentRose,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 15,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 10,
                          shadowColor: AppTheme.accentRose.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    LayoutBuilder(
                      builder: (context, constraints) {
                        final crossAxisCount =
                            constraints.maxWidth >= 700 ? 4 : 2;
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: videos.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: 14,
                            childAspectRatio: 3 / 4,
                          ),
                          itemBuilder: (context, index) {
                            final item = videos[index];
                            final isSelected = index == currentIndex;

                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => _openVideoLightbox(index, videos),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  decoration: BoxDecoration(
                                    color: AppTheme.surfaceElevated,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isSelected
                                          ? AppTheme.accentRose
                                          : Colors.white.withValues(
                                              alpha: 0.10,
                                            ),
                                      width: isSelected ? 2.5 : 1.0,
                                    ),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: AppTheme.accentRose
                                                  .withValues(alpha: 0.35),
                                              blurRadius: 16,
                                              offset: const Offset(0, 6),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: ProtectedMediaBox(
                                    child: _buildVideoThumbnail(
                                      item,
                                      index,
                                      isSelected,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildVideoThumbnail(MediaItem item, int index, bool isSelected) {
    final uri = Uri.tryParse(item.thumbnailUrl);
    final hasExplicitThumb = item.thumbnailUrl.isNotEmpty &&
        uri != null &&
        uri.hasScheme &&
        item.thumbnailUrl != item.mediaUrl;
    final displayTitle = _resolveVideoTitle(item, index);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasExplicitThumb)
          Image.network(
            item.thumbnailUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => VideoFrameThumbnail(
              videoUrl: item.mediaUrl,
              seedKey: item.id,
              isSelected: isSelected,
            ),
          )
        else
          VideoFrameThumbnail(
            videoUrl: item.mediaUrl,
            seedKey: item.id,
            isSelected: isSelected,
          ),

        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.72),
                ],
                stops: const [0.55, 1.0],
              ),
            ),
          ),
        ),

        Center(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppTheme.accentRose
                  : Colors.black.withValues(alpha: 0.65),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isSelected ? Icons.equalizer_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
        ),

        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: Text(
            displayTitle,
            style: TextStyle(
              color: isSelected
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}