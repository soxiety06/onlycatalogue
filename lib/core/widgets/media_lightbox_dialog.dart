import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../features/media/data/media_repository.dart';
import '../theme/app_theme.dart';

class MediaLightboxDialog extends StatefulWidget {
  final List<MediaItem> items;
  final int initialIndex;

  const MediaLightboxDialog({
    super.key,
    required this.items,
    this.initialIndex = 0,
  });

  static Future<void> show(
    BuildContext context, {
    required List<MediaItem> items,
    int initialIndex = 0,
  }) {
    if (items.isEmpty) return Future.value();
    final safeIndex = initialIndex.clamp(0, items.length - 1);

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close media viewer',
      barrierColor: Colors.black.withValues(alpha: 0.94),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, _) => MediaLightboxDialog(
        items: items,
        initialIndex: safeIndex,
      ),
      transitionBuilder: (ctx, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<MediaLightboxDialog> createState() => _MediaLightboxDialogState();
}

class _MediaLightboxDialogState extends State<MediaLightboxDialog> {
  late final PageController _pageController;
  late int _currentIndex;
  bool _isZoomed = false;
  bool _chromeVisible = true;
  double _verticalDragOffset = 0.0;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _goToPrevious() {
    if (_currentIndex <= 0) return;
    HapticFeedback.selectionClick();
    _pageController.previousPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _goToNext() {
    if (_currentIndex >= widget.items.length - 1) return;
    HapticFeedback.selectionClick();
    _pageController.nextPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _goToPrevious();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _goToNext();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.items.length;
    final currentItem = widget.items[_currentIndex];
    final hasPrev = _currentIndex > 0;
    final hasNext = _currentIndex < total - 1;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktopOrTablet = screenWidth >= 680;

    final dragOpacity =
        (1.0 - (_verticalDragOffset.abs() / 320.0)).clamp(0.35, 1.0);

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _handleKeyEvent,
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          onVerticalDragUpdate: _isZoomed
              ? null
              : (details) {
                  setState(() {
                    _verticalDragOffset += details.delta.dy;
                  });
                },
          onVerticalDragEnd: _isZoomed
              ? null
              : (details) {
                  if (_verticalDragOffset.abs() > 110 ||
                      (details.primaryVelocity ?? 0).abs() > 650) {
                    Navigator.of(context).maybePop();
                  } else {
                    setState(() => _verticalDragOffset = 0.0);
                  }
                },
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 120),
            opacity: dragOpacity,
            child: Transform.translate(
              offset: Offset(0, _verticalDragOffset),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Swipeable PageView for Photos & Videos
                  PageView.builder(
                    controller: _pageController,
                    physics: _isZoomed
                        ? const NeverScrollableScrollPhysics()
                        : const BouncingScrollPhysics(),
                    itemCount: total,
                    onPageChanged: (index) {
                      setState(() {
                        _currentIndex = index;
                        _isZoomed = false;
                      });
                    },
                    itemBuilder: (context, index) {
                      final item = widget.items[index];
                      if (item.mediaType == MediaType.video) {
                        return _LightboxVideoPage(
                          key: ValueKey('video_${item.id}'),
                          item: item,
                          isActive: index == _currentIndex,
                          onToggleChrome: () => setState(
                            () => _chromeVisible = !_chromeVisible,
                          ),
                        );
                      }
                      return _LightboxPhotoPage(
                        key: ValueKey('photo_${item.id}'),
                        item: item,
                        onZoomChanged: (zoomed) {
                          if (_isZoomed != zoomed) {
                            setState(() => _isZoomed = zoomed);
                          }
                        },
                        onTap: () => setState(
                          () => _chromeVisible = !_chromeVisible,
                        ),
                      );
                    },
                  ),

                  // 2. Top SafeArea Header (Counter Pill + Media Badge + Close Button)
                  if (_chromeVisible)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.78),
                              Colors.transparent,
                            ],
                          ),
                        ),
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                // Counter Pill (e.g., 1 / 18)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.16),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        currentItem.mediaType == MediaType.video
                                            ? Icons.videocam_rounded
                                            : Icons.photo_rounded,
                                        size: 14,
                                        color: currentItem.mediaType ==
                                                MediaType.video
                                            ? AppTheme.accentRose
                                            : AppTheme.accentCyan,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${_currentIndex + 1} / $total',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                // Close Button (44x44 touch target)
                                Material(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => Navigator.of(context).maybePop(),
                                    child: const SizedBox(
                                      width: 42,
                                      height: 42,
                                      child: Icon(
                                        Icons.close_rounded,
                                        color: Colors.white,
                                        size: 22,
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

                  // 3. Desktop/Tablet Side Floating Arrows
                  if (_chromeVisible && isDesktopOrTablet && hasPrev)
                    Positioned(
                      left: 20,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: _SideArrowButton(
                          icon: Icons.chevron_left_rounded,
                          tooltip: 'Previous',
                          onTap: _goToPrevious,
                        ),
                      ),
                    ),
                  if (_chromeVisible && isDesktopOrTablet && hasNext)
                    Positioned(
                      right: 20,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: _SideArrowButton(
                          icon: Icons.chevron_right_rounded,
                          tooltip: 'Next',
                          onTap: _goToNext,
                        ),
                      ),
                    ),

                  // 4. Bottom Thumb-Friendly Navigation Bar (Mobile & Desktop)
                  if (_chromeVisible && total > 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.85),
                              Colors.transparent,
                            ],
                          ),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 520),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _BottomNavButton(
                                        icon: Icons.arrow_back_ios_new_rounded,
                                        label: 'Previous',
                                        enabled: hasPrev,
                                        onTap: _goToPrevious,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _BottomNavButton(
                                        icon: Icons.arrow_forward_ios_rounded,
                                        label: 'Next',
                                        iconRight: true,
                                        enabled: hasNext,
                                        onTap: _goToNext,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
    );
  }
}

class _LightboxPhotoPage extends StatefulWidget {
  final MediaItem item;
  final ValueChanged<bool> onZoomChanged;
  final VoidCallback onTap;

  const _LightboxPhotoPage({
    super.key,
    required this.item,
    required this.onZoomChanged,
    required this.onTap,
  });

  @override
  State<_LightboxPhotoPage> createState() => _LightboxPhotoPageState();
}

class _LightboxPhotoPageState extends State<_LightboxPhotoPage>
    with SingleTickerProviderStateMixin {
  final TransformationController _transformController =
      TransformationController();
  TapDownDetails? _doubleTapDetails;

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    if (currentScale > 1.05) {
      _transformController.value = Matrix4.identity();
      widget.onZoomChanged(false);
    } else {
      final pos = _doubleTapDetails?.localPosition ?? Offset.zero;
      const zoomScale = 2.4;
      final zoomed = Matrix4.identity()
        ..translateByDouble(
          -pos.dx * (zoomScale - 1),
          -pos.dy * (zoomScale - 1),
          0,
          1,
        )
        ..scaleByDouble(zoomScale, zoomScale, 1, 1);
      _transformController.value = zoomed;
      widget.onZoomChanged(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fullUrl = widget.item.mediaUrl.isNotEmpty
        ? widget.item.mediaUrl
        : widget.item.thumbnailUrl;

    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (details) => _doubleTapDetails = details,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _transformController,
        minScale: 1.0,
        maxScale: 4.0,
        onInteractionEnd: (_) {
          final scale = _transformController.value.getMaxScaleOnAxis();
          widget.onZoomChanged(scale > 1.05);
        },
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 64),
            child: Image.network(
              fullUrl,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    if (widget.item.thumbnailUrl.isNotEmpty &&
                        widget.item.thumbnailUrl != fullUrl)
                      Image.network(
                        widget.item.thumbnailUrl,
                        fit: BoxFit.contain,
                      ),
                    const CircularProgressIndicator(
                      color: AppTheme.accentCyan,
                    ),
                  ],
                );
              },
              errorBuilder: (_, _, _) => const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 48,
                    color: Colors.white38,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Unable to load photo',
                    style: TextStyle(color: Colors.white60),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LightboxVideoPage extends StatefulWidget {
  final MediaItem item;
  final bool isActive;
  final VoidCallback onToggleChrome;

  const _LightboxVideoPage({
    super.key,
    required this.item,
    required this.isActive,
    required this.onToggleChrome,
  });

  @override
  State<_LightboxVideoPage> createState() => _LightboxVideoPageState();
}

class _LightboxVideoPageState extends State<_LightboxVideoPage> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _hasError = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant _LightboxVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive) {
      _controller?.pause();
    }
  }

  Future<void> _initController() async {
    final rawUrl = widget.item.mediaUrl.trim();
    final uri = Uri.tryParse(rawUrl);
    if (rawUrl.isEmpty || uri == null || !uri.hasScheme) {
      if (mounted) setState(() => _hasError = true);
      return;
    }

    try {
      final controller = VideoPlayerController.networkUrl(uri);
      _controller = controller;
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(1.0);
      controller.addListener(_onPlayerTick);
      if (mounted) {
        setState(() => _initialized = true);
      }
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  void _onPlayerTick() {
    if (mounted) setState(() {});
  }

  Future<void> _togglePlayPause() async {
    final c = _controller;
    if (c == null || !_initialized) return;
    HapticFeedback.lightImpact();
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      await c.play();
    }
  }

  Future<void> _toggleMute() async {
    final c = _controller;
    if (c == null || !_initialized) return;
    final nextMute = !_muted;
    await c.setVolume(nextMute ? 0.0 : 1.0);
    if (mounted) setState(() => _muted = nextMute);
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  void dispose() {
    _controller?.removeListener(_onPlayerTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final isPlaying = _initialized && (controller?.value.isPlaying ?? false);
    final duration = controller?.value.duration ?? Duration.zero;
    final position = controller?.value.position ?? Duration.zero;
    final maxMs = duration.inMilliseconds > 0 ? duration.inMilliseconds : 1;
    final currentMs = position.inMilliseconds.clamp(0, maxMs);

    return GestureDetector(
      onTap: widget.onToggleChrome,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 68, 12, 78),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (_initialized && controller != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: AspectRatio(
                            aspectRatio: controller.value.aspectRatio > 0
                                ? controller.value.aspectRatio
                                : 9 / 16,
                            child: VideoPlayer(controller),
                          ),
                        )
                      else if (widget.item.thumbnailUrl.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.network(
                            widget.item.thumbnailUrl,
                            fit: BoxFit.contain,
                          ),
                        )
                      else
                        Container(
                          width: 260,
                          height: 360,
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),

                      // Centered Play / Pause Button Overlay
                      if (_hasError)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            'Video unavailable',
                            style: TextStyle(color: Colors.white70),
                          ),
                        )
                      else if (!_initialized)
                        const CircularProgressIndicator(
                          color: AppTheme.accentRose,
                        )
                      else
                        GestureDetector(
                          onTap: _togglePlayPause,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 180),
                            opacity: isPlaying ? 0.25 : 1.0,
                            child: Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                color: AppTheme.accentRose.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.accentRose
                                        .withValues(alpha: 0.45),
                                    blurRadius: 20,
                                  ),
                                ],
                              ),
                              child: Icon(
                                isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 38,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Scrubber + Play/Pause + Mute Pill Bar
                if (_initialized && controller != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _togglePlayPause,
                          icon: Icon(
                            isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          _formatDuration(position),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              value: currentMs.toDouble(),
                              min: 0,
                              max: maxMs.toDouble(),
                              activeColor: AppTheme.accentRose,
                              inactiveColor: Colors.white24,
                              onChanged: (val) {
                                controller.seekTo(
                                  Duration(milliseconds: val.round()),
                                );
                              },
                            ),
                          ),
                        ),
                        Text(
                          _formatDuration(duration),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _toggleMute,
                          icon: Icon(
                            _muted
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SideArrowButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _SideArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.14),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
        ),
      ),
    );
  }
}

class _BottomNavButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final bool iconRight;
  final VoidCallback onTap;

  const _BottomNavButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.iconRight = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = enabled ? Colors.white : Colors.white30;
    return Material(
      color: enabled
          ? Colors.white.withValues(alpha: 0.12)
          : Colors.white.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? onTap : null,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: enabled
                  ? Colors.white.withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.06),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: iconRight
                ? [
                    Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(icon, size: 15, color: fg),
                  ]
                : [
                    Icon(icon, size: 15, color: fg),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
          ),
        ),
      ),
    );
  }
}