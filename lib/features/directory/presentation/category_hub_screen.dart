import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/stacked_card.dart';
import '../data/model_repository.dart';

class CategoryHubScreen extends ConsumerWidget {
  final String modelId;
  final String category;

  const CategoryHubScreen({
    super.key,
    required this.modelId,
    required this.category,
  });

  String get _categoryTitle {
    switch (category.toLowerCase()) {
      case 'lifestyle':
        return 'Lifestyle';
      case 'tiktok':
        return 'Tiktok';
      case 'lingerie':
        return 'Lingerie';
      default:
        if (category.isEmpty) return 'Category';
        return category[0].toUpperCase() + category.substring(1);
    }
  }

  Future<void> _redirectToOnlyFans(
    BuildContext context,
    WidgetRef ref,
    String resolvedModelId,
    String onlyfansUrl,
  ) async {
    ref.read(modelRepositoryProvider).logAnalyticsEvent(
      eventType: 'onlyfans_click',
      modelId: resolvedModelId,
      metadata: {'category': category.toLowerCase()},
    );

    final uri = ModelRepository.parseSafeHttpsUrl(onlyfansUrl);
    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Exclusive OnlyFans link is not configured yet.'),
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
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open OnlyFans link.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to launch OnlyFans link.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modelAsync = ref.watch(modelBySlugProvider(modelId));

    return GradientScaffold(
      body: modelAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppTheme.accentRose),
        ),
        error: (err, _) => Center(
          child: Text(
            err.toString(),
            style: const TextStyle(color: Colors.white),
          ),
        ),
        data: (model) {
          if (model == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Model not found.',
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

          final safeId = Uri.encodeComponent(model.id);
          final safeCategory = Uri.encodeComponent(category);

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1060),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Top Navigation: Large Transparent Logo + Back to Model Profile
                    Row(
                      children: [
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => context.go('/'),
                            child: SizedBox(
                              width: 200,
                              height: 60,
                              child: Transform.scale(
                                scale: 1.25,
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
                          onPressed: () => context.go('/creator/$safeId'),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: Text(
                            model.name,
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

                    const SizedBox(height: 24),

                    // 2. Category Title
                    Text(
                      _categoryTitle,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 32),

                    // 3. Three Cards: Photos | Exclusive Content | Videos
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
                              onTap: () => context.push(
                                '/model/$safeId/$safeCategory/photos',
                              ),
                              child: _buildHubCardBg(
                                Icons.photo_library_outlined,
                                AppTheme.accentCyan,
                              ),
                            ),
                            StackedCard(
                              label: 'Exclusive Content',
                              sublabel: 'OnlyFans VIP',
                              badgeText: 'VIP',
                              onTap: () => _redirectToOnlyFans(
                                context,
                                ref,
                                model.id,
                                model.onlyfansUrl,
                              ),
                              child: _buildHubCardBg(
                                Icons.lock_open_rounded,
                                AppTheme.accentGold,
                              ),
                            ),
                            StackedCard(
                              label: 'Videos',
                              sublabel: 'Watch Clips',
                              onTap: () => context.push(
                                '/model/$safeId/$safeCategory/videos',
                              ),
                              child: _buildHubCardBg(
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

  Widget _buildHubCardBg(IconData icon, Color accent) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.surfaceElevated, accent.withValues(alpha: 0.14)],
        ),
      ),
      child: Center(
        child: Icon(icon, size: 56, color: accent.withValues(alpha: 0.85)),
      ),
    );
  }
}