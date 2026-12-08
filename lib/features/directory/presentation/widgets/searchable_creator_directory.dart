import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/model_entity.dart';

class SearchableCreatorDirectory extends StatefulWidget {
  final List<ModelEntity> models;
  final ValueChanged<ModelEntity> onSelectModel;

  const SearchableCreatorDirectory({
    super.key,
    required this.models,
    required this.onSelectModel,
  });

  @override
  State<SearchableCreatorDirectory> createState() =>
      _SearchableCreatorDirectoryState();
}

class _SearchableCreatorDirectoryState
    extends State<SearchableCreatorDirectory> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ModelEntity> get _filteredModels {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.models;

    return widget.models.where((m) {
      final name = m.displayName.toLowerCase();
      final handle = m.handle.toLowerCase();
      final bio = m.bio.toLowerCase();
      final cats = m.categories.join(' ').toLowerCase();
      return name.contains(q) ||
          handle.contains(q) ||
          '@$handle'.contains(q) ||
          bio.contains(q) ||
          cats.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = _filteredModels;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Search Bar
        Container(
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: TextField(
            controller: _searchController,
            onChanged: (val) => setState(() => _query = val),
            style: const TextStyle(color: Colors.white, fontSize: 14.5),
            decoration: InputDecoration(
              hintText: 'Search creators by name, @handle, or category...',
              hintStyle: const TextStyle(color: Colors.white54, fontSize: 14),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: AppTheme.accentRose,
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white60,
                        size: 20,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        if (results.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(
              children: [
                const Icon(
                  Icons.person_search_rounded,
                  size: 44,
                  color: Colors.white38,
                ),
                const SizedBox(height: 10),
                Text(
                  'No creators matched "$_query"',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              // Always 2 columns on mobile; 3 on tablet; 4 on wide desktop
              final crossAxisCount = width >= 1040
                  ? 4
                  : width >= 720
                      ? 3
                      : 2;
              final spacing = width < 480 ? 12.0 : 18.0;

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: results.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: spacing,
                  mainAxisSpacing: spacing,
                  childAspectRatio: 0.72,
                ),
                itemBuilder: (context, index) {
                  final model = results[index];
                  return _CreatorDirectoryCard(
                    model: model,
                    onTap: () => widget.onSelectModel(model),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}

class _CreatorDirectoryCard extends StatelessWidget {
  final ModelEntity model;
  final VoidCallback onTap;

  const _CreatorDirectoryCard({
    required this.model,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final coverUrl = model.coverFrontUrl;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (coverUrl.isNotEmpty)
                Image.network(
                  coverUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Center(
                    child: Icon(
                      Icons.person_rounded,
                      size: 48,
                      color: Colors.white30,
                    ),
                  ),
                )
              else
                const Center(
                  child: Icon(
                    Icons.person_rounded,
                    size: 48,
                    color: Colors.white30,
                  ),
                ),

              // Bottom gradient for crisp mobile readability
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.82),
                      ],
                      stops: const [0.48, 1.0],
                    ),
                  ),
                ),
              ),

              if (model.isFeatured)
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.accentRose,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'FEATURED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),

              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      model.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${model.handle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.accentCyan,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}