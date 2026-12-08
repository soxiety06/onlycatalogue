import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/seo_meta_updater.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/stacked_card.dart';
import '../../../core/widgets/visitor_presence_tracker.dart';
import '../../media/data/media_repository.dart';
import '../data/geo_and_rating_service.dart';
import '../data/model_repository.dart';
import 'widgets/live_cams_section.dart';

class ModelProfileScreen extends ConsumerStatefulWidget {
  final String modelId;

  const ModelProfileScreen({
    super.key,
    required this.modelId,
  });

  @override
  ConsumerState<ModelProfileScreen> createState() => _ModelProfileScreenState();
}

class _ModelProfileScreenState extends ConsumerState<ModelProfileScreen> {
  int? _myRating;
  bool _submittingRating = false;
  bool _visitRecorded = false;
  bool _initialRatingLoaded = false;
  bool _launchingExclusive = false;
  bool _bioExpanded = false;

  Future<void> _loadInitialVisitorStateOnce(String resolvedModelId) async {
    if (_initialRatingLoaded) return;
    _initialRatingLoaded = true;
    try {
      final existingRating = await ref
          .read(visitorEngagementProvider)
          .fetchMyRating(resolvedModelId);
      if (mounted && existingRating != null) {
        setState(() => _myRating = existingRating);
      }
    } catch (_) {}
  }

  void _recordVisitOnce(String resolvedModelId, String visitorCountry) {
    if (_visitRecorded) return;
    _visitRecorded = true;
    ref.read(visitorEngagementProvider).recordProfileVisit(resolvedModelId);
    ref.read(modelRepositoryProvider).logAnalyticsEvent(
      eventType: 'profile_view',
      modelId: resolvedModelId,
      metadata: {
        if (visitorCountry.isNotEmpty) 'country': visitorCountry,
      },
    );
  }

  Future<void> _submitRating(String resolvedModelId, int stars) async {
    if (_submittingRating) return;
    setState(() {
      _submittingRating = true;
      _myRating = stars;
    });

    try {
      await ref.read(visitorEngagementProvider).submitRating(
            modelId: resolvedModelId,
            rating: stars,
          );
      ref.invalidate(modelByIdProvider(widget.modelId));
      ref.invalidate(modelsListProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('Thanks for rating $stars star${stars > 1 ? 's' : ''}!'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to submit rating right now.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _submittingRating = false);
      }
    }
  }

  Future<void> _openExternalLink(
    BuildContext context, {
    required String resolvedModelId,
    required String linkLabel,
    required String rawUrl,
    required String visitorCountry,
  }) async {
    final uri = ModelRepository.parseSafeHttpsUrl(rawUrl);
    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Link is unavailable or invalid.')),
        );
      }
      return;
    }

    ref.read(modelRepositoryProvider).logAnalyticsEvent(
      eventType: 'social_click',
      modelId: resolvedModelId,
      metadata: {
        'link_label': linkLabel,
        'url': rawUrl,
        if (visitorCountry.isNotEmpty) 'country': visitorCountry,
      },
    );

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open external link.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error launching external link.')),
        );
      }
    }
  }

  Future<void> _openExclusiveContent(
    BuildContext context,
    String resolvedModelId,
    String fallbackUrl,
    String visitorCountry,
  ) async {
    if (_launchingExclusive) return;
    setState(() => _launchingExclusive = true);

    try {
      ref.read(modelRepositoryProvider).logAnalyticsEvent(
        eventType: 'exclusive_click',
        modelId: resolvedModelId,
        metadata: {
          'source': 'profile_card',
          'link_label': 'Exclusive VIP',
          if (visitorCountry.isNotEmpty) 'country': visitorCountry,
        },
      );

      String? resolvedUrl;
      try {
        resolvedUrl = await ref
            .read(visitorEngagementProvider)
            .resolveProtectedLink(
              modelId: resolvedModelId,
              countryCode: visitorCountry,
            );
      } catch (_) {}

      final targetUrl = (resolvedUrl != null && resolvedUrl.isNotEmpty)
          ? resolvedUrl
          : fallbackUrl;

      final uri = ModelRepository.parseSafeHttpsUrl(targetUrl);
      if (uri == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Exclusive link is unavailable or restricted.'),
            ),
          );
        }
        return;
      }

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open exclusive link.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to launch exclusive link.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _launchingExclusive = false);
      }
    }
  }

  String _compactBio(String raw) {
    return raw
        .replaceAll(RegExp(r'\s*\n+\s*'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final modelAsync = ref.watch(modelByIdProvider(widget.modelId));
    final visitorCountry = ref.watch(visitorCountryProvider).value ?? '';
    final loadedModel = modelAsync.value;
    final currentSlug = loadedModel?.handle.isNotEmpty == true
        ? loadedModel!.handle
        : widget.modelId;

    return VisitorPresenceTracker(
      currentPath: '/creator/${Uri.encodeComponent(currentSlug)}',
      pageLabel: loadedModel != null
          ? '${loadedModel.name} (@${loadedModel.handle}) • Profile'
          : 'Creator Profile',
      modelId: loadedModel?.id,
      child: GradientScaffold(
        body: modelAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: AppTheme.accentRose),
          ),
          error: (err, _) => Center(
            child: Container(
              padding: const EdgeInsets.all(20),
              margin: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    err.toString(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentRose,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => context.go('/'),
                    child: const Text('Back to Directory'),
                  ),
                ],
              ),
            ),
          ),
          data: (model) {
            if (model == null) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Creator not found',
                      style: TextStyle(color: Colors.white70, fontSize: 15),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentRose,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => context.go('/'),
                      child: const Text('Back to Directory'),
                    ),
                  ],
                ),
              );
            }

            if (visitorCountry.isNotEmpty &&
                model.blockedCountries.contains(visitorCountry)) {
              return Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  margin: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.public_off_rounded,
                        size: 46,
                        color: Colors.white38,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'This creator profile is not available in your region.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentRose,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => context.go('/'),
                        child: const Text('Back to Directory'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final slugOrId =
                model.handle.isNotEmpty ? model.handle : model.id;
            final safeSlug = Uri.encodeComponent(slugOrId);
            final cleanedBio = _compactBio(model.bio);
            final isLongBio = cleanedBio.length > 90;

            final photosAsync = ref.watch(
              mediaListProvider(
                (modelId: model.id, category: 'all', mediaType: MediaType.photo),
              ),
            );
            final videosAsync = ref.watch(
              mediaListProvider(
                (modelId: model.id, category: 'all', mediaType: MediaType.video),
              ),
            );

            final photoItems = photosAsync.value ?? const <MediaItem>[];
            final videoItems = videosAsync.value ?? const <MediaItem>[];

            final distinctPhotos = photoItems
                .where((item) => item.thumbnailUrl != model.coverImageUrl)
                .toList();
            final effectivePhotos =
                distinctPhotos.isNotEmpty ? distinctPhotos : photoItems;

            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _loadInitialVisitorStateOnce(model.id);
              _recordVisitOnce(model.id, visitorCountry);
              SeoMetaUpdater.updatePageMeta(
                title:
                    '${model.name} (@${model.handle}) — Photos, Videos & VIP Profile | Only Catalogue',
                description: cleanedBio.isNotEmpty
                    ? cleanedBio
                    : 'Browse ${model.name} (@${model.handle}) curated photo galleries, video previews, ratings, and exclusive VIP access on Only Catalogue.',
                canonicalPath: '/creator/$safeSlug',
                imageUrl: model.coverFrontUrl,
                jsonLd: {
                  '@context': 'https://schema.org',
                  '@type': 'ProfilePage',
                  'mainEntity': {
                    '@type': 'Person',
                    'name': model.name,
                    'alternateName': '@${model.handle}',
                    'description': cleanedBio,
                    'image': model.coverFrontUrl,
                    if (model.ratingCount > 0)
                      'aggregateRating': {
                        '@type': 'AggregateRating',
                        'ratingValue': model.ratingAvg.toStringAsFixed(1),
                        'reviewCount': model.ratingCount,
                        'bestRating': '5',
                        'worstRating': '1',
                      },
                  },
                },
              );
            });

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Compact Top Navigation Bar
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
                                height: 44,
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
                                        'Only Catalogue',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 19,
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
                            onPressed: () => context.go('/'),
                            icon: const Icon(Icons.arrow_back_rounded, size: 15),
                            label: const Text(
                              'Directory',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor: AppTheme.surfaceElevated,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 8,
                              ),
                              minimumSize: const Size(0, 34),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      // 2. Social-Media Profile Header
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              AppTheme.surfaceElevated,
                              AppTheme.accentRose.withValues(alpha: 0.09),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.10),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(2.5),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    AppTheme.accentRose,
                                    AppTheme.accentCyan,
                                  ],
                                ),
                              ),
                              child: ClipOval(
                                child: SizedBox(
                                  width: 72,
                                  height: 72,
                                  child: model.coverImageUrl.isNotEmpty
                                      ? Image.network(
                                          model.coverImageUrl,
                                          fit: BoxFit.cover,
                                          alignment: Alignment.topCenter,
                                          errorBuilder: (_, _, _) =>
                                              _avatarFallback(model.name),
                                        )
                                      : _avatarFallback(model.name),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),

                            // Name + @Handle Inline
                            Wrap(
                              spacing: 6,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.center,
                              children: [
                                Text(
                                  model.name,
                                  style: const TextStyle(
                                    fontSize: 18.5,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                if (model.handle.isNotEmpty)
                                  Text(
                                    '@${model.handle}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white54,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 3),

                            // Compact Star Rating Row
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ...List.generate(5, (index) {
                                  final starValue = index + 1;
                                  final activeThreshold =
                                      _myRating ?? model.ratingAvg.round();
                                  final isFilled = starValue <= activeThreshold;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: _submittingRating
                                        ? null
                                        : () =>
                                            _submitRating(model.id, starValue),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 1.5,
                                        vertical: 2,
                                      ),
                                      child: Icon(
                                        isFilled
                                            ? Icons.star_rounded
                                            : Icons.star_outline_rounded,
                                        color: AppTheme.accentGold,
                                        size: 17.5,
                                      ),
                                    ),
                                  );
                                }),
                                const SizedBox(width: 6),
                                Text(
                                  model.ratingCount > 0
                                      ? '${model.ratingAvg.toStringAsFixed(1)} (${model.ratingCount})'
                                      : 'Rate profile',
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),

                            // Minimized Bio
                            if (cleanedBio.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 520),
                                child: Text(
                                  cleanedBio,
                                  maxLines: _bioExpanded ? 6 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.3,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                              if (isLongBio)
                                GestureDetector(
                                  onTap: () => setState(
                                    () => _bioExpanded = !_bioExpanded,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      _bioExpanded ? 'Show less' : 'More',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.accentCyan,
                                      ),
                                    ),
                                  ),
                                ),
                            ],

                            // Compact Social Pills
                            if (model.socialLinks.isNotEmpty) ...[
                              const SizedBox(height: 7),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: model.socialLinks.entries.map((entry) {
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(18),
                                    onTap: () => _openExternalLink(
                                      context,
                                      resolvedModelId: model.id,
                                      linkLabel: entry.key,
                                      rawUrl: entry.value,
                                      visitorCountry: visitorCountry,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.white.withValues(alpha: 0.07),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.12),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.open_in_new_rounded,
                                            size: 11.5,
                                            color: AppTheme.accentCyan,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            entry.key,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // 3. Dynamic Media Cards
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isMobile = constraints.maxWidth < 680;
                          return GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: isMobile ? 1 : 3,
                            crossAxisSpacing: 18,
                            mainAxisSpacing: 16,
                            childAspectRatio: isMobile ? 1.25 : 0.76,
                            children: [
                              StackedCard(
                                label: 'Photos',
                                sublabel: effectivePhotos.isNotEmpty
                                    ? '${photoItems.length} Photos • Browse'
                                    : 'Browse Gallery',
                                onTap: () =>
                                    context.go('/creator/$safeSlug/photos'),
                                child: _RotatingPhotoPreview(
                                  items: effectivePhotos,
                                  fallbackUrl: model.hoverImageUrl.isNotEmpty
                                      ? model.hoverImageUrl
                                      : model.coverImageUrl,
                                  accent: AppTheme.accentCyan,
                                ),
                              ),
                              StackedCard(
                                label: 'Exclusive Content',
                                sublabel: 'Private VIP Access',
                                badgeText: 'VIP',
                                onTap: () => _openExclusiveContent(
                                  context,
                                  model.id,
                                  model.exclusiveUrl,
                                  visitorCountry,
                                ),
                                secondaryChild: _buildCardHoverMedia(
                                  model.hoverImageUrl,
                                  'Unlock VIP Access',
                                ),
                                child: _buildCardMedia(
                                  model.hoverImageUrl.isNotEmpty
                                      ? model.hoverImageUrl
                                      : model.coverImageUrl,
                                  Icons.lock_open_rounded,
                                  AppTheme.accentGold,
                                ),
                              ),
                              StackedCard(
                                label: 'Videos',
                                sublabel: videoItems.isNotEmpty
                                    ? '${videoItems.length} Clips • Watch'
                                    : 'Watch Clips',
                                onTap: () =>
                                    context.go('/creator/$safeSlug/videos'),
                                child: _RotatingVideoPreview(
                                  items: videoItems,
                                  fallbackUrl: model.coverImageUrl,
                                  accent: AppTheme.accentRose,
                                ),
                              ),
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 32),

                      // 4. More Creators Live Now (Chaturbate Affiliate Feed)
                      const LiveCamsSection(
                        title: 'More Creators Live Now',
                        subtitle:
                            'Interactive live streams • Refreshes every minute',
                        track: 'onlycatalogue_profile',
                        limit: 8,
                      ),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _avatarFallback(String name) {
    return Container(
      color: AppTheme.cardFill,
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildCardMedia(String url, IconData badgeIcon, Color accent) {
    final uri = Uri.tryParse(url);
    if (url.isEmpty || uri == null || !uri.hasScheme) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTheme.surfaceElevated, accent.withValues(alpha: 0.16)],
          ),
        ),
        child: Center(
          child: Icon(badgeIcon, size: 50, color: accent.withValues(alpha: 0.85)),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            color: AppTheme.cardFill,
            child: Center(
              child: Icon(badgeIcon, size: 46, color: Colors.white24),
            ),
          ),
        ),
        Positioned(
          top: 10,
          right: 10,
          child: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              shape: BoxShape.circle,
              border: Border.all(
                color: accent.withValues(alpha: 0.55),
              ),
            ),
            child: Icon(badgeIcon, size: 16, color: accent),
          ),
        ),
      ],
    );
  }

  Widget _buildCardHoverMedia(String hoverUrl, String label) {
    final uri = Uri.tryParse(hoverUrl);
    if (hoverUrl.isEmpty || uri == null || !uri.hasScheme) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2D1B2E), Color(0xFF141622)],
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      );
    }
    return Image.network(
      hoverUrl,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
}

class _RotatingPhotoPreview extends StatefulWidget {
  final List<MediaItem> items;
  final String fallbackUrl;
  final Color accent;

  const _RotatingPhotoPreview({
    required this.items,
    required this.fallbackUrl,
    required this.accent,
  });

  @override
  State<_RotatingPhotoPreview> createState() => _RotatingPhotoPreviewState();
}

class _RotatingPhotoPreviewState extends State<_RotatingPhotoPreview> {
  final Random _random = Random();
  Timer? _timer;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _pickInitialIndex();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _RotatingPhotoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _pickInitialIndex();
      _startTimer();
    }
  }

  void _pickInitialIndex() {
    if (widget.items.isNotEmpty) {
      _currentIndex = _random.nextInt(widget.items.length);
    } else {
      _currentIndex = 0;
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.items.length <= 1) return;
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || widget.items.length <= 1) return;
      int next = _random.nextInt(widget.items.length);
      if (next == _currentIndex) {
        next = (_currentIndex + 1) % widget.items.length;
      }
      setState(() => _currentIndex = next);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeUrl = widget.items.isNotEmpty
        ? widget.items[_currentIndex % widget.items.length].thumbnailUrl
        : widget.fallbackUrl;

    final uri = Uri.tryParse(activeUrl);
    if (activeUrl.isEmpty || uri == null || !uri.hasScheme) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppTheme.surfaceElevated,
              widget.accent.withValues(alpha: 0.16),
            ],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.photo_library_outlined,
            size: 50,
            color: widget.accent.withValues(alpha: 0.85),
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 550),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: SizedBox.expand(
            key: ValueKey<String>(activeUrl),
            child: Image.network(
              activeUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                color: AppTheme.cardFill,
                child: const Center(
                  child: Icon(
                    Icons.photo_library_outlined,
                    size: 46,
                    color: Colors.white24,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 10,
          right: 10,
          child: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              shape: BoxShape.circle,
              border: Border.all(
                color: widget.accent.withValues(alpha: 0.55),
              ),
            ),
            child: Icon(
              Icons.photo_library_outlined,
              size: 16,
              color: widget.accent,
            ),
          ),
        ),
      ],
    );
  }
}

class _RotatingVideoPreview extends StatefulWidget {
  final List<MediaItem> items;
  final String fallbackUrl;
  final Color accent;

  const _RotatingVideoPreview({
    required this.items,
    required this.fallbackUrl,
    required this.accent,
  });

  @override
  State<_RotatingVideoPreview> createState() => _RotatingVideoPreviewState();
}

class _RotatingVideoPreviewState extends State<_RotatingVideoPreview> {
  final Random _random = Random();
  Timer? _timer;
  int _currentIndex = 0;
  VideoPlayerController? _controller;
  bool _videoReady = false;
  String? _loadedVideoUrl;

  @override
  void initState() {
    super.initState();
    _pickInitialIndex();
    _initCurrentVideo();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _RotatingVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _pickInitialIndex();
      _initCurrentVideo();
      _startTimer();
    }
  }

  void _pickInitialIndex() {
    if (widget.items.isNotEmpty) {
      _currentIndex = _random.nextInt(widget.items.length);
    } else {
      _currentIndex = 0;
    }
  }

  bool _isDirectPlayableVideo(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.mp4') ||
        lower.contains('.webm') ||
        lower.contains('.mov') ||
        lower.contains('.m3u8');
  }

  Future<void> _initCurrentVideo() async {
    if (widget.items.isEmpty) {
      await _disposeController();
      return;
    }

    final item = widget.items[_currentIndex % widget.items.length];
    final url = item.mediaUrl.trim();
    if (url.isEmpty || !_isDirectPlayableVideo(url)) {
      await _disposeController();
      return;
    }
    if (_loadedVideoUrl == url && _controller != null) return;

    await _disposeController();
    _loadedVideoUrl = url;

    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) return;

    try {
      final controller = VideoPlayerController.networkUrl(uri);
      _controller = controller;
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
      await controller.play();
      if (mounted && _controller == controller) {
        setState(() => _videoReady = true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _videoReady = false);
      }
    }
  }

  Future<void> _disposeController() async {
    final old = _controller;
    _controller = null;
    _loadedVideoUrl = null;
    if (mounted && _videoReady) {
      setState(() => _videoReady = false);
    }
    try {
      await old?.dispose();
    } catch (_) {}
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.items.length <= 1) return;
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || widget.items.length <= 1) return;
      int next = _random.nextInt(widget.items.length);
      if (next == _currentIndex) {
        next = (_currentIndex + 1) % widget.items.length;
      }
      setState(() => _currentIndex = next);
      _initCurrentVideo();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentItem = widget.items.isNotEmpty
        ? widget.items[_currentIndex % widget.items.length]
        : null;
    final posterUrl = currentItem != null && currentItem.thumbnailUrl.isNotEmpty
        ? currentItem.thumbnailUrl
        : widget.fallbackUrl;

    final controller = _controller;
    final showLiveVideo =
        _videoReady && controller != null && controller.value.isInitialized;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (showLiveVideo)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: controller.value.size.width > 0
                  ? controller.value.size.width
                  : 360,
              height: controller.value.size.height > 0
                  ? controller.value.size.height
                  : 640,
              child: VideoPlayer(controller),
            ),
          )
        else
          _buildPoster(posterUrl),

        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.15),
                Colors.transparent,
                Colors.black.withValues(alpha: 0.45),
              ],
            ),
          ),
        ),
        Center(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              shape: BoxShape.circle,
              border: Border.all(
                color: widget.accent.withValues(alpha: 0.75),
                width: 1.5,
              ),
            ),
            child: const Icon(
              Icons.play_arrow_rounded,
              size: 30,
              color: Colors.white,
            ),
          ),
        ),
        Positioned(
          top: 10,
          right: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: widget.accent.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.videocam_rounded,
                  size: 13,
                  color: widget.accent,
                ),
                const SizedBox(width: 4),
                const Text(
                  'PREVIEW',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPoster(String url) {
    final uri = Uri.tryParse(url);
    if (url.isEmpty || uri == null || !uri.hasScheme) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppTheme.surfaceElevated,
              widget.accent.withValues(alpha: 0.18),
            ],
          ),
        ),
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 550),
      child: SizedBox.expand(
        key: ValueKey<String>(url),
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(color: AppTheme.cardFill),
        ),
      ),
    );
  }
}