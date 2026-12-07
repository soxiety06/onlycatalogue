import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/seo_meta_updater.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/stacked_card.dart';
import '../data/geo_and_rating_service.dart';
import '../data/model_repository.dart';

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

  void _recordVisitOnce(String resolvedModelId) {
    if (_visitRecorded) return;
    _visitRecorded = true;
    ref.read(visitorEngagementProvider).recordProfileVisit(resolvedModelId);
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

  Future<void> _openExternalLink(BuildContext context, String rawUrl) async {
    final uri = ModelRepository.parseSafeHttpsUrl(rawUrl);
    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Link is unavailable or invalid.')),
        );
      }
      return;
    }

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
        metadata: {'source': 'profile_card'},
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

  @override
  Widget build(BuildContext context) {
    final modelAsync = ref.watch(modelByIdProvider(widget.modelId));
    final visitorCountry = ref.watch(visitorCountryProvider).value ?? '';

    return GradientScaffold(
      body: modelAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppTheme.accentRose),
        ),
        error: (err, _) => Center(
          child: Container(
            padding: const EdgeInsets.all(24),
            margin: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(18),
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
                const SizedBox(height: 16),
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
                    style: TextStyle(color: Colors.white70, fontSize: 16),
                  ),
                  const SizedBox(height: 16),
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

          // Enforce per-creator geo-blocking on direct profile URLs
          if (visitorCountry.isNotEmpty &&
              model.blockedCountries.contains(visitorCountry)) {
            return Center(
              child: Container(
                padding: const EdgeInsets.all(28),
                margin: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.public_off_rounded,
                      size: 52,
                      color: Colors.white38,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'This creator profile is not available in your region.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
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

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _loadInitialVisitorStateOnce(model.id);
            _recordVisitOnce(model.id);
            SeoMetaUpdater.updatePageMeta(
              title:
                  '${model.name} (@${model.handle}) — Photos, Videos & VIP Profile | OnlyCatalogue',
              description: model.bio.isNotEmpty
                  ? model.bio
                  : 'Browse ${model.name} (@${model.handle}) curated photo galleries, video previews, ratings, and exclusive VIP access on OnlyCatalogue.',
              canonicalPath: '/creator/$safeSlug',
              imageUrl: model.coverFrontUrl,
              jsonLd: {
                '@context': 'https://schema.org',
                '@type': 'ProfilePage',
                'mainEntity': {
                  '@type': 'Person',
                  'name': model.name,
                  'alternateName': '@${model.handle}',
                  'description': model.bio,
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
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1060),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Top Navigation: Large Transparent Logo + Directory Button
                    Row(
                      children: [
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => context.go('/'),
                            child: SizedBox(
                              width: 240,
                              height: 86,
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
                        const SizedBox(width: 16),
                        ElevatedButton.icon(
                          onPressed: () => context.go('/'),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: const Text(
                            'Directory',
                            style: TextStyle(fontWeight: FontWeight.w700),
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

                    const SizedBox(height: 20),

                    // 2. Dark Editorial Profile Header Card + Visitor Star Rating
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 24,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppTheme.surfaceElevated,
                            AppTheme.accentRose.withValues(alpha: 0.12),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            model.name,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 10),
                          // Interactive 1-5 Star Rating Bar
                          Wrap(
                            spacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.center,
                            children: [
                              ...List.generate(5, (index) {
                                final starValue = index + 1;
                                final activeThreshold =
                                    _myRating ?? model.ratingAvg.round();
                                final isFilled = starValue <= activeThreshold;
                                return IconButton(
                                  constraints: const BoxConstraints(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 4,
                                  ),
                                  tooltip:
                                      'Rate $starValue star${starValue > 1 ? 's' : ''}',
                                  onPressed: _submittingRating
                                      ? null
                                      : () => _submitRating(model.id, starValue),
                                  icon: Icon(
                                    isFilled
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    color: AppTheme.accentGold,
                                    size: 26,
                                  ),
                                );
                              }),
                              const SizedBox(width: 8),
                              Text(
                                model.ratingCount > 0
                                    ? '${model.ratingAvg.toStringAsFixed(1)} (${model.ratingCount})'
                                    : 'Rate this profile',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          if (model.bio.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 620),
                              child: Text(
                                model.bio,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.45,
                                  color: Colors.white70,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                          if (model.socialLinks.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: model.socialLinks.entries.map((entry) {
                                return ActionChip(
                                  avatar: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 15,
                                    color: AppTheme.accentCyan,
                                  ),
                                  label: Text(entry.key),
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.08),
                                  labelStyle: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.12),
                                  ),
                                  onPressed: () =>
                                      _openExternalLink(context, entry.value),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 32),

                    // 3. Direct 3 Cards: Photos | Exclusive Content | Videos
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isMobile = constraints.maxWidth < 650;
                        return GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: isMobile ? 1 : 3,
                          crossAxisSpacing: 28,
                          mainAxisSpacing: 28,
                          childAspectRatio: isMobile ? 1.15 : 0.74,
                          children: [
                            StackedCard(
                              label: 'Photos',
                              sublabel: 'Browse Gallery',
                              onTap: () =>
                                  context.push('/creator/$safeSlug/photos'),
                              secondaryChild: _buildCardHoverMedia(
                                model.hoverImageUrl,
                                'Browse Photos',
                              ),
                              child: _buildCardMedia(
                                model.coverImageUrl,
                                Icons.photo_library_outlined,
                                AppTheme.accentCyan,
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
                              sublabel: 'Watch Clips',
                              onTap: () =>
                                  context.push('/creator/$safeSlug/videos'),
                              secondaryChild: _buildCardHoverMedia(
                                model.hoverImageUrl,
                                'Watch Videos',
                              ),
                              child: _buildCardMedia(
                                model.coverImageUrl,
                                Icons.play_circle_outline_rounded,
                                AppTheme.accentRose,
                              ),
                            ),
                          ],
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
          child: Icon(badgeIcon, size: 56, color: accent.withValues(alpha: 0.85)),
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
              child: Icon(badgeIcon, size: 52, color: Colors.white24),
            ),
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              shape: BoxShape.circle,
              border: Border.all(
                color: accent.withValues(alpha: 0.55),
              ),
            ),
            child: Icon(badgeIcon, size: 18, color: accent),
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