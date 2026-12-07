import 'package:chewie/chewie.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/protected_media_box.dart';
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
  int _selectedIndex = 0;
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  String? _loadedVideoId;
  int _loadToken = 0;
  bool _isInitializing = false;
  bool _isMuted = true;
  String? _playerError;

  String get _categoryTitle {
    if (widget.category.isEmpty) return 'Videos';
    return widget.category[0].toUpperCase() + widget.category.substring(1);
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

  Future<void> _initializeVideo(MediaItem item) async {
    if (_loadedVideoId == item.id && _chewieController != null) return;

    final currentToken = ++_loadToken;

    setState(() {
      _isInitializing = true;
      _playerError = null;
      _loadedVideoId = item.id;
    });

    _disposeControllers();

    final uri = Uri.tryParse(item.mediaUrl);
    if (item.mediaUrl.isEmpty || uri == null || !uri.hasScheme) {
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

      // Tube-site style muted autoplay so browsers & mobile OS allow instant playback
      await videoCtrl.setVolume(_isMuted ? 0.0 : 1.0);
      await videoCtrl.setLooping(true);

      final actualRatio = videoCtrl.value.aspectRatio > 0
          ? videoCtrl.value.aspectRatio
          : item.aspectRatio;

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
              child: Text(
                'Playback error: $errorMessage',
                style: const TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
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

      // Log telemetry event non-blockingly
      ref.read(mediaRepositoryProvider).logEvent(
            modelId: widget.modelId,
            mediaId: item.id,
            category: widget.category,
            eventType: 'video_view',
          );
    } catch (_) {
      await videoCtrl?.dispose();
      if (mounted && currentToken == _loadToken) {
        setState(() {
          _isInitializing = false;
          _playerError =
              'Unable to load video stream. Please try another clip.';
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

  void _selectVideo(int index, List<MediaItem> videos) {
    if (index < 0 || index >= videos.length) return;
    setState(() => _selectedIndex = index);
    _initializeVideo(videos[index]);
  }

  Future<void> _unlockOnOnlyFans(String onlyfansUrl) async {
    await ref.read(mediaRepositoryProvider).logEvent(
          modelId: widget.modelId,
          category: widget.category,
          eventType: 'onlyfans_click',
        );

    final uri = ModelRepository.parseSafeHttpsUrl(onlyfansUrl);
    if (uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('OnlyFans link is not configured for this creator.'),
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
          const SnackBar(content: Text('Unable to open OnlyFans link.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error launching OnlyFans link.')),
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
        category: widget.category,
        mediaType: MediaType.video,
      )),
    );

    final safeId = Uri.encodeComponent(widget.modelId);
    final safeCategory = Uri.encodeComponent(widget.category);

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
            return const Center(
              child: Text(
                'No videos in this category yet.',
                style: TextStyle(color: Colors.white70, fontSize: 16),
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

          // Determine orientation responsively (9:16 portrait vs 16:9 landscape)
          final effectiveRatio = (_videoController != null &&
                  _videoController!.value.isInitialized &&
                  _videoController!.value.aspectRatio > 0)
              ? _videoController!.value.aspectRatio
              : activeVideo.aspectRatio;
          final isPortrait = effectiveRatio < 1.0;

          final modelName =
              modelAsync.value?.name ?? 'Creator ${widget.modelId}';
          final onlyfansUrl = modelAsync.value?.onlyFansUrl ?? '';

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Top Navigation: Logo + Back to Category Hub
                    Row(
                      children: [
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => context.go('/'),
                            child: SizedBox(
                              width: 220,
                              height: 80,
                              child: Transform.scale(
                                scale: 1.35,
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
                                        fontSize: 22,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        ElevatedButton.icon(
                          onPressed: () =>
                              context.go('/model/$safeId/$safeCategory'),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: Text(
                            '$modelName • $_categoryTitle',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: ElevatedButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: AppTheme.surfaceElevated,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // 2. Section Heading
                    Text(
                      '$_categoryTitle • Videos (${currentIndex + 1}/${videos.length})',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 20),

                    // 3. Responsive Main Video Stage (Adapts to 9:16 Vertical or 16:9 Horizontal)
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
                                      child: Text(
                                        _playerError!,
                                        style: const TextStyle(
                                          color: Colors.white70,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  )
                                else if (_chewieController != null)
                                  Chewie(controller: _chewieController!),

                                // Quick Tube-Site Mute / Unmute Pill
                                if (!_isInitializing &&
                                    _chewieController != null)
                                  Positioned(
                                    top: 12,
                                    right: 12,
                                    child: Material(
                                      color: Colors.black.withValues(
                                        alpha: 0.68,
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(20),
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
                                                    ? Icons.volume_off_rounded
                                                    : Icons.volume_up_rounded,
                                                color: _isMuted
                                                    ? AppTheme.accentRose
                                                    : Colors.white,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                _isMuted ? 'Unmute' : 'Mute',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // 4. CTA Button Below Video Stage
                    Center(
                      child: ElevatedButton.icon(
                        onPressed: () => _unlockOnOnlyFans(onlyfansUrl),
                        icon: const Icon(Icons.lock_open_rounded, size: 19),
                        label: const Text(
                          'Watch Full Videos on OnlyFans',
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
                            vertical: 16,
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

                    const SizedBox(height: 28),

                    // 5. Related Video Thumbnails Strip / Grid Below Stage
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
                            crossAxisSpacing: 18,
                            mainAxisSpacing: 18,
                            childAspectRatio: 3 / 4,
                          ),
                          itemBuilder: (context, index) {
                            final item = videos[index];
                            final isSelected = index == currentIndex;

                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => _selectVideo(index, videos),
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
    final isVertical = item.aspectRatio < 1.0;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (item.thumbnailUrl.isNotEmpty && uri != null && uri.hasScheme)
          Image.network(
            item.thumbnailUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              color: AppTheme.cardFill,
              child: Center(
                child: Icon(
                  Icons.movie_filter_outlined,
                  size: 36,
                  color: isSelected ? AppTheme.accentRose : Colors.white24,
                ),
              ),
            ),
          )
        else
          Container(
            color: AppTheme.cardFill,
            child: Center(
              child: Icon(
                Icons.movie_filter_outlined,
                size: 36,
                color: isSelected ? AppTheme.accentRose : Colors.white24,
              ),
            ),
          ),

        // Center play badge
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

        // Orientation badge (9:16 vs 16:9) + Title
        Positioned(
          top: 8,
          right: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              isVertical ? '9:16' : '16:9',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        Positioned(
          left: 10,
          right: 10,
          bottom: 10,
          child: Text(
            item.title.isNotEmpty ? item.title : 'Clip #${index + 1}',
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.white70,
              fontSize: 12,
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