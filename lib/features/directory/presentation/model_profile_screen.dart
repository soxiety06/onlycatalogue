import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../../core/widgets/stacked_card.dart';
import '../data/model_repository.dart';

class ModelProfileScreen extends ConsumerWidget {
  final String modelId;

  const ModelProfileScreen({
    super.key,
    required this.modelId,
  });

  static const _fixedCategories = [
    {'id': 'lifestyle', 'label': 'Lifestyle', 'icon': Icons.wb_sunny_outlined},
    {'id': 'tiktok', 'label': 'Tiktok', 'icon': Icons.music_note_outlined},
    {'id': 'lingerie', 'label': 'Lingerie', 'icon': Icons.favorite_border},
  ];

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modelAsync = ref.watch(modelByIdProvider(modelId));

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

                    // 2. Dark Editorial Profile Header Card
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
                          if (model.bio.isNotEmpty) ...[
                            const SizedBox(height: 8),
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

                    // 3. Always-visible 3 Category Cards (No item counts)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isMobile = constraints.maxWidth < 650;
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _fixedCategories.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: isMobile ? 1 : 3,
                            crossAxisSpacing: 28,
                            mainAxisSpacing: 28,
                            childAspectRatio: isMobile ? 1.15 : 0.74,
                          ),
                          itemBuilder: (context, index) {
                            final cat = _fixedCategories[index];
                            final catId = cat['id'] as String;
                            final catLabel = cat['label'] as String;
                            final catIcon = cat['icon'] as IconData;
                            final frontUrl = model.categoryCoverUrls(catId);
                            final hoverUrl = model.categoryHoverUrls(catId);

                            return StackedCard(
                              label: catLabel,
                              onTap: () => context.push(
                                '/model/${Uri.encodeComponent(model.id)}/$catId',
                              ),
                              secondaryChild: _buildCategoryHoverMedia(
                                hoverUrl,
                                catLabel,
                              ),
                              child: _buildCategoryMedia(frontUrl, catIcon),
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

  Widget _buildCategoryMedia(String url, IconData fallbackIcon) {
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
          child: Icon(fallbackIcon, size: 52, color: Colors.white24),
        ),
      );
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Center(
        child: Icon(fallbackIcon, size: 52, color: Colors.white24),
      ),
    );
  }

  Widget _buildCategoryHoverMedia(String hoverUrl, String label) {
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
            'Explore $label',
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