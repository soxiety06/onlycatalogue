import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/stacked_card.dart';
import '../data/model_repository.dart';
import '../domain/model_entity.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'all';
  bool _isNavigating = false;

  static const _categories = [
    {'id': 'all', 'label': 'All Creators'},
    {'id': 'lifestyle', 'label': 'Lifestyle'},
    {'id': 'tiktok', 'label': 'Tiktok'},
    {'id': 'lingerie', 'label': 'Lingerie'},
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
          context.push('/model/${Uri.encodeComponent(model.id)}');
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
        context.push('/model/${Uri.encodeComponent(model.id)}');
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
          if (models.isEmpty) {
            return const Center(
              child: Text(
                'No models available yet.',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                  color: Colors.white70,
                ),
              ),
            );
          }

          final featuredModel = models.firstWhere(
            (m) => m.isModelOfTheWeek,
            orElse: () => models.first,
          );

          final sanitizedSearch =
              ModelRepository.sanitizeQuery(_searchQuery).toLowerCase();

          final filteredModels = models.where((m) {
            final matchesName = m.name.toLowerCase().contains(sanitizedSearch) ||
                m.handle.toLowerCase().contains(sanitizedSearch);
            final matchesCategory = _selectedCategory == 'all' ||
                m.categories.contains(_selectedCategory);
            return matchesName && matchesCategory;
          }).toList();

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
                                    _selectedCategory = 'all';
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
                                      '${models.length} Verified Creators',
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

                    // 2. Split Editorial Hero Banner (Enlarged Model of the Week)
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

                    const SizedBox(height: 28),

                    // 3. Dark Glass Search & Category Filter Bar
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceDark.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.09),
                        ),
                      ),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 310,
                            child: TextField(
                              controller: _searchController,
                              maxLength: 60,
                              style: const TextStyle(color: Colors.white),
                              onChanged: (val) =>
                                  setState(() => _searchQuery = val),
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: 'Search creators...',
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
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _categories.map((cat) {
                              final isSelected = _selectedCategory == cat['id'];
                              return ChoiceChip(
                                label: Text(cat['label']!),
                                selected: isSelected,
                                showCheckmark: false,
                                onSelected: (_) {
                                  setState(
                                    () => _selectedCategory = cat['id']!,
                                  );
                                },
                                selectedColor: AppTheme.accentRose,
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.06,
                                ),
                                labelStyle: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white70,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: isSelected
                                        ? AppTheme.accentRose
                                        : Colors.white.withValues(alpha: 0.08),
                                  ),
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
                                'No creators match your search.',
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
                                sublabel: '${model.mediaCount} items',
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
        sublabel: '${featuredModel.mediaCount} items',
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
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          children: featuredModel.categories.map((cat) {
            final label = cat.isNotEmpty
                ? cat[0].toUpperCase() + cat.substring(1)
                : cat;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }).toList(),
        ),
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