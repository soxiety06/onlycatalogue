import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/seo_meta_updater.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/stacked_card.dart';
import '../data/geo_and_rating_service.dart';
import '../data/model_repository.dart';
import '../domain/model_entity.dart';

enum DirectorySortOption {
  featured,      // Spotlight / Default curated order
  highestRated,  // ratingAvg DESC, then ratingCount DESC
  mostVisited,   // viewCount DESC
  mostMedia,     // mediaCount DESC
  newest,        // createdAt DESC
  verified5Star, // Filter: ratingAvg >= 4.5 & ratingCount >= 1
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  DirectorySortOption _sortOption = DirectorySortOption.featured;
  bool _isNavigating = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _sortLabel(DirectorySortOption option) {
    switch (option) {
      case DirectorySortOption.featured:
        return 'Featured';
      case DirectorySortOption.highestRated:
        return 'Highest Rated';
      case DirectorySortOption.mostVisited:
        return 'Most Visited';
      case DirectorySortOption.mostMedia:
        return 'Most Media';
      case DirectorySortOption.newest:
        return 'Newest';
      case DirectorySortOption.verified5Star:
        return '4.5★ & Up';
    }
  }

  String _cardSublabel(ModelEntity model) {
    final parts = <String>['${model.mediaCount} items'];
    if (model.ratingCount > 0) {
      parts.add('★ ${model.ratingAvg.toStringAsFixed(1)}');
    }
    return parts.join(' • ');
  }

  Future<void> _handleModelTap(ModelEntity model) async {
    if (_isNavigating) return;

    if (!ModelRepository.isValidModelId(model.id)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid model identifier.')),
        );
      }
      return;
    }

    setState(() => _isNavigating = true);
    try {
      final isVerified = ref.read(ageVerifiedProvider);
      if (isVerified) {
        if (mounted) {
          final slugOrId = model.handle.isNotEmpty ? model.handle : model.id;
          context.push('/creator/${Uri.encodeComponent(slugOrId)}');
        }
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.surfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          title: const Text(
            'Age Verification (18+)',
            style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
          ),
          content: const Text(
            'This directory contains age-restricted model content. '
            'Please confirm that you are 18 years of age or older to continue.',
            style: TextStyle(color: Colors.white70, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text(
                'Exit',
                style: TextStyle(color: Colors.white60),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentRose,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text(
                'I am 18 or older',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );

      if (confirmed == true && mounted) {
        ref.read(ageVerifiedProvider.notifier).verify();
        final slugOrId = model.handle.isNotEmpty ? model.handle : model.id;
        context.push('/creator/${Uri.encodeComponent(slugOrId)}');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Navigation failed. Please try again.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isNavigating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final modelsAsync = ref.watch(modelsListProvider);
    final visitorCountry = ref.watch(visitorCountryProvider).value ?? '';

    return GradientScaffold(
      body: modelsAsync.when(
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
                const Icon(
                  Icons.error_outline,
                  size: 40,
                  color: AppTheme.accentRose,
                ),
                const SizedBox(height: 12),
                Text(
                  err.toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentRose,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => ref.invalidate(modelsListProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (models) {
          // 1. Apply per-creator geo-blocking based on visitor's ISO-2 country
          final geoVisibleModels = models.where((m) {
            if (visitorCountry.isEmpty) return true;
            return !m.blockedCountries.contains(visitorCountry);
          }).toList();

          if (geoVisibleModels.isEmpty) {
            return const Center(
              child: Text(
                'No creators available in your region yet.',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                  color: Colors.white70,
                ),
              ),
            );
          }

          // 2. If the #1 featured creator is geo-blocked for this visitor,
          //    the next unblocked featured/top creator automatically moves to the top.
          final featuredModel = geoVisibleModels.firstWhere(
            (m) => m.isModelOfTheWeek,
            orElse: () => geoVisibleModels.first,
          );

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            SeoMetaUpdater.updatePageMeta(
              title:
                  'OnlyCatalogue — Top Instagram Models, Popular Creators & Portfolio Galleries',
              description:
                  'Explore OnlyCatalogue, the verified creator and influencer directory to find top Instagram models, famous TikTok creators, photo portfolio galleries, and video previews.',
              canonicalPath: '/',
              imageUrl: featuredModel.coverFrontUrl,
              jsonLd: {
                '@context': 'https://schema.org',
                '@type': 'CollectionPage',
                'name':
                    'OnlyCatalogue — Top Instagram Models & Content Creator Directory',
                'description':
                    'Curated directory of top Instagram models, popular female creators, TikTok famous creators, and verified portfolio galleries.',
                'mainEntity': {
                  '@type': 'ItemList',
                  'itemListElement': [
                    for (var i = 0; i < geoVisibleModels.take(20).length; i++)
                      {
                        '@type': 'ListItem',
                        'position': i + 1,
                        'name': geoVisibleModels[i].name,
                        'url':
                            'https://onlycatalogue.com/creator/${Uri.encodeComponent(geoVisibleModels[i].handle.isNotEmpty ? geoVisibleModels[i].handle : geoVisibleModels[i].id)}',
                      },
                  ],
                },
              },
            );
          });

          final sanitizedSearch =
              ModelRepository.sanitizeQuery(_searchQuery).toLowerCase();

          final filteredModels = geoVisibleModels.where((m) {
            return m.name.toLowerCase().contains(sanitizedSearch) ||
                m.handle.toLowerCase().contains(sanitizedSearch);
          }).toList();

          // 3. Apply directory sort / rating filter
          switch (_sortOption) {
            case DirectorySortOption.highestRated:
              filteredModels.sort((a, b) {
                final cmp = b.ratingAvg.compareTo(a.ratingAvg);
                return cmp != 0 ? cmp : b.ratingCount.compareTo(a.ratingCount);
              });
              break;
            case DirectorySortOption.mostVisited:
              filteredModels.sort((a, b) => b.viewCount.compareTo(a.viewCount));
              break;
            case DirectorySortOption.mostMedia:
              filteredModels
                  .sort((a, b) => b.mediaCount.compareTo(a.mediaCount));
              break;
            case DirectorySortOption.newest:
              filteredModels.sort((a, b) {
                final aDate =
                    a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
                final bDate =
                    b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
                return bDate.compareTo(aDate);
              });
              break;
            case DirectorySortOption.verified5Star:
              filteredModels.removeWhere(
                (m) => m.ratingAvg < 4.5 || m.ratingCount == 0,
              );
              filteredModels.sort((a, b) => b.ratingAvg.compareTo(a.ratingAvg));
              break;
            case DirectorySortOption.featured:
              break;
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1160),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Top Header Bar: Large Transparent Logo
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isMobile = constraints.maxWidth < 720;
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  setState(() {
                                    _searchController.clear();
                                    _searchQuery = '';
                                    _sortOption = DirectorySortOption.featured;
                                  });
                                },
                                child: SizedBox(
                                  width: isMobile ? 210 : 300,
                                  height: isMobile ? 74 : 96,
                                  child: Transform.scale(
                                    scale: 1.4,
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
                                            fontSize: 24,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (!isMobile)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.1),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: AppTheme.accentCyan,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${geoVisibleModels.length} Verified Creators',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 18),

                    // 2. Split Editorial Hero Banner (Model of the Week)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isMobile = constraints.maxWidth < 760;
                        return Container(
                          padding: EdgeInsets.all(isMobile ? 20 : 28),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppTheme.surfaceElevated,
                                AppTheme.accentRose.withValues(alpha: 0.14),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.10),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 30,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: isMobile
                              ? Column(
                                  children: [
                                    SizedBox(
                                      width: 230,
                                      child: _buildHeroCard(featuredModel),
                                    ),
                                    const SizedBox(height: 22),
                                    _buildHeroDetails(
                                      featuredModel,
                                      centered: true,
                                    ),
                                  ],
                                )
                              : Row(
                                  children: [
                                    SizedBox(
                                      width: 265,
                                      child: _buildHeroCard(featuredModel),
                                    ),
                                    const SizedBox(width: 40),
                                    Expanded(
                                      child: _buildHeroDetails(
                                        featuredModel,
                                        centered: false,
                                      ),
                                    ),
                                  ],
                                ),
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    const Text(
                      'Browse verified profiles, photo portfolio galleries, and video previews from top Instagram models and popular content creators.',
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 13,
                        height: 1.4,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 18),

                    // 3. Dark Glass Search Bar + Sort / Rating Filter Chips
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceDark.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.09),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _searchController,
                            maxLength: 60,
                            style: const TextStyle(color: Colors.white),
                            onChanged: (val) =>
                                setState(() => _searchQuery = val),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: 'Find content creators & top models...',
                              hintStyle: const TextStyle(
                                color: Colors.white38,
                              ),
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: Colors.white54,
                              ),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: Colors.white54,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.06),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: DirectorySortOption.values.map((option) {
                              final isSelected = _sortOption == option;
                              return ChoiceChip(
                                label: Text(_sortLabel(option)),
                                selected: isSelected,
                                onSelected: (_) =>
                                    setState(() => _sortOption = option),
                                selectedColor: AppTheme.accentRose,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.06),
                                labelStyle: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                                side: BorderSide(
                                  color: isSelected
                                      ? AppTheme.accentRose
                                      : Colors.white.withValues(alpha: 0.10),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 28),

                    // 4. Full-Bleed Staggered Model Grid
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final crossAxisCount =
                            constraints.maxWidth >= 780 ? 4 : 2;
                        if (filteredModels.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 48),
                            child: Center(
                              child: Text(
                                'No creators match your filter.',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: Colors.white60,
                                ),
                              ),
                            ),
                          );
                        }
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filteredModels.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: 26,
                            mainAxisSpacing: 28,
                            childAspectRatio: 0.72,
                          ),
                          itemBuilder: (context, index) {
                            final model = filteredModels[index];
                            return TweenAnimationBuilder<double>(
                              key: ValueKey(model.id),
                              tween: Tween(begin: 0.0, end: 1.0),
                              duration: Duration(
                                milliseconds: 260 + (index * 55).clamp(0, 350),
                              ),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, child) {
                                return Opacity(
                                  opacity: value,
                                  child: Transform.translate(
                                    offset: Offset(0, 16 * (1 - value)),
                                    child: child,
                                  ),
                                );
                              },
                              child: StackedCard(
                                label: model.name,
                                sublabel: _cardSublabel(model),
                                onTap: () => _handleModelTap(model),
                                secondaryChild: _buildHoverImage(
                                  model.hoverImageUrl,
                                  model.name,
                                ),
                                child: _buildCoverImage(model.coverImageUrl),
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

  Widget _buildHeroCard(ModelEntity featuredModel) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.94, end: 1.0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) {
        return Transform.scale(scale: scale, child: child);
      },
      child: StackedCard(
        isHero: true,
        badgeText: 'MODEL OF THE WEEK',
        label: featuredModel.name,
        sublabel: _cardSublabel(featuredModel),
        onTap: () => _handleModelTap(featuredModel),
        secondaryChild: _buildHoverImage(
          featuredModel.hoverImageUrl,
          featuredModel.name,
        ),
        child: _buildCoverImage(featuredModel.coverImageUrl, isHero: true),
      ),
    );
  }

  Widget _buildHeroDetails(
    ModelEntity featuredModel, {
    required bool centered,
  }) {
    return Column(
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.accentRose.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppTheme.accentRose.withValues(alpha: 0.4),
                ),
              ),
              child: const Text(
                'FEATURED SPOTLIGHT',
                style: TextStyle(
                  color: AppTheme.accentRose,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
            ),
            if (featuredModel.ratingCount > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.accentGold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '★ ${featuredModel.ratingAvg.toStringAsFixed(1)} (${featuredModel.ratingCount})',
                  style: const TextStyle(
                    color: AppTheme.accentGold,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          featuredModel.name,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            letterSpacing: -0.5,
          ),
          textAlign: centered ? TextAlign.center : TextAlign.left,
        ),
        if (featuredModel.bio.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            featuredModel.bio,
            style: const TextStyle(
              fontSize: 15,
              height: 1.5,
              color: Colors.white70,
            ),
            textAlign: centered ? TextAlign.center : TextAlign.left,
          ),
        ],
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: () => _handleModelTap(featuredModel),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text(
            'Explore Profile',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.accentRose,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 8,
            shadowColor: AppTheme.accentRose.withValues(alpha: 0.45),
          ),
        ),
      ],
    );
  }

  Widget _buildCoverImage(String url, {bool isHero = false}) {
    final uri = Uri.tryParse(url);
    if (url.isEmpty || uri == null || !uri.hasScheme) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF232636), Color(0xFF161822)],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.person_outline_rounded,
            size: isHero ? 68 : 46,
            color: Colors.white24,
          ),
        ),
      );
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const Center(
        child: Icon(
          Icons.broken_image_outlined,
          size: 36,
          color: Colors.white24,
        ),
      ),
    );
  }

  Widget _buildHoverImage(String hoverUrl, String modelName) {
    final uri = Uri.tryParse(hoverUrl);
    if (hoverUrl.isEmpty || uri == null || !uri.hasScheme) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF2D1B2E), Color(0xFF141622)],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: AppTheme.accentRose,
                size: 32,
              ),
              const SizedBox(height: 8),
              Text(
                'Preview $modelName',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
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