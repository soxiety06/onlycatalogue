import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/stacked_card.dart';
import '../../directory/data/model_repository.dart';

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
        return category;
    }
  }

  Uri? _parseSafeHttpsUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  Future<void> _redirectToOnlyFans(
    BuildContext context,
    String onlyfansUrl,
  ) async {
    final uri = _parseSafeHttpsUrl(onlyfansUrl);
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
            return const Center(
              child: Text(
                'Model not found.',
                style: TextStyle(color: Colors.white),
              ),
            );
          }

          final safeId = Uri.encodeComponent(model.id);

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
                          onPressed: () => context.go('/model/$safeId'),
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
                                '/model/$safeId/$category/photos',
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
                                '/model/$safeId/$category/videos',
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
