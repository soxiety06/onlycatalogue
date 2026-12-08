import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/media_lightbox_dialog.dart';
import '../../../core/widgets/protected_media_box.dart';
import '../../directory/data/model_repository.dart';
import '../data/media_repository.dart';

class PhotoGalleryScreen extends ConsumerStatefulWidget {
  final String modelId;
  final String category;

  const PhotoGalleryScreen({
    super.key,
    required this.modelId,
    required this.category,
  });

  @override
  ConsumerState<PhotoGalleryScreen> createState() => _PhotoGalleryScreenState();
}

class _PhotoGalleryScreenState extends ConsumerState<PhotoGalleryScreen> {
  int _selectedIndex = 0;
  String? _lastLoggedPhotoId;

  bool get _isAllMedia =>
      widget.category.isEmpty || widget.category.toLowerCase() == 'all';

  String get _categoryTitle {
    if (_isAllMedia) return 'Photos';
    return widget.category[0].toUpperCase() + widget.category.substring(1);
  }

  void _selectPhoto(int index, List<MediaItem> photos) {
    if (index < 0 || index >= photos.length) return;
    setState(() => _selectedIndex = index);
    _logPhotoView(photos[index]);
  }

  void _openPhotoLightbox(int index, List<MediaItem> photos) {
    if (index < 0 || index >= photos.length) return;
    setState(() => _selectedIndex = index);
    _logPhotoView(photos[index]);
    MediaLightboxDialog.show(
      context,
      items: photos,
      initialIndex: index,
    );
  }

  void _logPhotoView(MediaItem photo) {
    if (_lastLoggedPhotoId == photo.id) return;
    _lastLoggedPhotoId = photo.id;
    ref.read(mediaRepositoryProvider).logEvent(
          modelId: widget.modelId,
          mediaId: photo.id,
          category: widget.category,
          eventType: 'photo_view',
        );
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
    final photosAsync = ref.watch(
      mediaListProvider((
        modelId: widget.modelId,
        category: widget.category,
        mediaType: MediaType.photo,
      )),
    );

    final safeId = Uri.encodeComponent(widget.modelId);

    return GradientScaffold(
      body: photosAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppTheme.accentRose),
        ),
        error: (err, _) => Center(
          child: Text(
            err.toString(),
            style: const TextStyle(color: Colors.white),
          ),
        ),
        data: (photos) {
          if (photos.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'No photos available yet.',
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

          final currentIndex = _selectedIndex.clamp(0, photos.length - 1);
          final activePhoto = photos[currentIndex];
          if (_lastLoggedPhotoId != activePhoto.id) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _logPhotoView(activePhoto);
            });
          }

          final modelName =
              modelAsync.value?.name ?? 'Creator ${widget.modelId}';
          final onlyfansUrl = modelAsync.value?.onlyfansUrl ?? '';

          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  _selectPhoto(currentIndex - 1, photos),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  _selectPhoto(currentIndex + 1, photos),
            },
            child: Focus(
              autofocus: true,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Top Navigation: Logo + Back to Creator Profile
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
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 16,
                              ),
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

                        // 2. Section Heading
                        Text(
                          _isAllMedia
                              ? 'Photos (${currentIndex + 1}/${photos.length})'
                              : '$_categoryTitle • Photos (${currentIndex + 1}/${photos.length})',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 16),

                        // 3. Large Main Photo Stage (Tap to open Fullscreen Lightbox)
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: 720,
                              maxHeight: 520,
                            ),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.zoomIn,
                              child: GestureDetector(
                                onTap: () =>
                                    _openPhotoLightbox(currentIndex, photos),
                                onHorizontalDragEnd: (details) {
                                  final v = details.primaryVelocity ?? 0;
                                  if (v < -200) {
                                    _selectPhoto(currentIndex + 1, photos);
                                  } else if (v > 200) {
                                    _selectPhoto(currentIndex - 1, photos);
                                  }
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: AppTheme.surfaceElevated,
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.14),
                                    ),
                                    boxShadow: AppTheme.elevatedCardShadow,
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: AspectRatio(
                                    aspectRatio: 4 / 3,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        ProtectedMediaBox(
                                          watermarkText: '@OnlyCatalogue',
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 260,
                                            ),
                                            child: _buildStagePhoto(
                                              activePhoto,
                                              currentIndex,
                                            ),
                                          ),
                                        ),
                                        // Fullscreen Expand Hint Pill
                                        Positioned(
                                          top: 12,
                                          right: 12,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black
                                                  .withValues(alpha: 0.65),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              border: Border.all(
                                                color: Colors.white
                                                    .withValues(alpha: 0.18),
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.fullscreen_rounded,
                                                  size: 16,
                                                  color: Colors.white,
                                                ),
                                                SizedBox(width: 4),
                                                Text(
                                                  'Tap to enlarge',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (currentIndex > 0)
                                          Positioned(
                                            left: 14,
                                            top: 0,
                                            bottom: 0,
                                            child: Center(
                                              child: _StageNavButton(
                                                icon:
                                                    Icons.chevron_left_rounded,
                                                onTap: () => _selectPhoto(
                                                  currentIndex - 1,
                                                  photos,
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (currentIndex < photos.length - 1)
                                          Positioned(
                                            right: 14,
                                            top: 0,
                                            bottom: 0,
                                            child: Center(
                                              child: _StageNavButton(
                                                icon:
                                                    Icons.chevron_right_rounded,
                                                onTap: () => _selectPhoto(
                                                  currentIndex + 1,
                                                  photos,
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
                          ),
                        ),

                        const SizedBox(height: 18),

                        // 4. CTA Button Below Stage
                        Center(
                          child: ElevatedButton.icon(
                            onPressed: () => _unlockOnOnlyFans(onlyfansUrl),
                            icon:
                                const Icon(Icons.lock_open_rounded, size: 19),
                            label: const Text(
                              'Unlock Full Set',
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

                        // 5. Thumbnail Grid (Tap any thumbnail to open enlarged Lightbox)
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final crossAxisCount =
                                constraints.maxWidth >= 700 ? 4 : 2;
                            return GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: photos.length,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                childAspectRatio: 4 / 3,
                              ),
                              itemBuilder: (context, index) {
                                final item = photos[index];
                                final isSelected = index == currentIndex;

                                return MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () =>
                                        _openPhotoLightbox(index, photos),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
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
                                        child: _buildThumbnailPhoto(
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
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStagePhoto(MediaItem item, int index) {
    final uri = Uri.tryParse(item.mediaUrl);
    if (item.mediaUrl.isEmpty || uri == null || !uri.hasScheme) {
      return _buildStagePlaceholder(item, index);
    }

    return Image.network(
      item.mediaUrl,
      key: ValueKey(item.id),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => _buildStagePlaceholder(item, index),
    );
  }

  Widget _buildStagePlaceholder(MediaItem item, int index) {
    return Container(
      key: ValueKey('placeholder_${item.id}'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.surfaceElevated,
            AppTheme.accentCyan.withValues(alpha: 0.16),
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.photo_camera_back_rounded,
              size: 56,
              color: Colors.white30,
            ),
            const SizedBox(height: 10),
            Text(
              item.title.isNotEmpty ? item.title : 'Photo #${index + 1}',
              style: const TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnailPhoto(MediaItem item, int index, bool isSelected) {
    final uri = Uri.tryParse(item.thumbnailUrl);
    if (item.thumbnailUrl.isEmpty || uri == null || !uri.hasScheme) {
      return _buildThumbnailPlaceholder(index, isSelected);
    }
    return Image.network(
      item.thumbnailUrl,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _buildThumbnailPlaceholder(index, isSelected),
    );
  }

  Widget _buildThumbnailPlaceholder(int index, bool isSelected) {
    return Container(
      color: AppTheme.cardFill,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_outlined,
              size: 28,
              color: isSelected ? AppTheme.accentRose : Colors.white38,
            ),
            const SizedBox(height: 4),
            Text(
              'Photo ${index + 1}',
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.white60,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StageNavButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _StageNavButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.6),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: Colors.white, size: 28),
        ),
      ),
    );
  }
}