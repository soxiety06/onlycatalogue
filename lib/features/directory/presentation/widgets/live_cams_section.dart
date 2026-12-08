import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/live_cams_repository.dart';

class LiveCamsSection extends ConsumerStatefulWidget {
  const LiveCamsSection({
    super.key,
    this.title = 'Live Cam Models Online Now',
    this.subtitle = 'Real-time interactive streams • Updated every minute',
    this.track = 'onlycatalogue_home',
    this.limit = 16,
    this.initialTag = '',
  });

  final String title;
  final String subtitle;
  final String track;
  final int limit;
  final String initialTag;

  @override
  ConsumerState<LiveCamsSection> createState() => _LiveCamsSectionState();
}

class _LiveCamsSectionState extends ConsumerState<LiveCamsSection> {
  String _selectedGender = 'f';
  late String _selectedTag = widget.initialTag;

  Future<void> _openAffiliateRoom(LiveCamRoom room) async {
    final uri = Uri.tryParse(room.chatRoomUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final query = LiveCamsQuery(
      gender: _selectedGender,
      tag: _selectedTag,
      track: widget.track,
      limit: widget.limit,
    );
    final roomsAsync = ref.watch(liveCamsProvider(query));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header + Gender Filter Pills + Refresh
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: Color(0xFF22C55E),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _GenderChip(
                  label: 'Women',
                  selected: _selectedGender == 'f',
                  onTap: () => setState(() => _selectedGender = 'f'),
                ),
                _GenderChip(
                  label: 'Couples',
                  selected: _selectedGender == 'c',
                  onTap: () => setState(() => _selectedGender = 'c'),
                ),
                _GenderChip(
                  label: 'Trans',
                  selected: _selectedGender == 't',
                  onTap: () => setState(() => _selectedGender = 't'),
                ),
                _GenderChip(
                  label: 'Men',
                  selected: _selectedGender == 'm',
                  onTap: () => setState(() => _selectedGender = 'm'),
                ),
                IconButton(
                  tooltip: 'Refresh Live Cams',
                  onPressed: () => ref.invalidate(liveCamsProvider(query)),
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white70,
                    size: 20,
                  ),
                ),
              ],
            ),
          ],
        ),

        if (_selectedTag.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              InputChip(
                label: Text('#$_selectedTag'),
                selected: true,
                selectedColor: AppTheme.accentCyan.withValues(alpha: 0.22),
                labelStyle: const TextStyle(
                  color: AppTheme.accentCyan,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                deleteIconColor: AppTheme.accentCyan,
                onDeleted: () => setState(() => _selectedTag = ''),
              ),
            ],
          ),
        ],

        const SizedBox(height: 16),

        roomsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: CircularProgressIndicator(color: AppTheme.accentRose),
            ),
          ),
          error: (err, _) => Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Live cams unavailable right now: $err',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: () => ref.invalidate(liveCamsProvider(query)),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.accentCyan,
                  ),
                ),
              ],
            ),
          ),
          data: (rooms) {
            if (rooms.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.10)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'No live cam rooms returned for this filter right now.',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 12),
                    TextButton.icon(
                      onPressed: () => ref.invalidate(liveCamsProvider(query)),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Retry'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.accentCyan,
                      ),
                    ),
                  ],
                ),
              );
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final crossAxisCount = w >= 1040
                    ? 4
                    : w >= 720
                        ? 3
                        : 2;

                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: rooms.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: w < 520 ? 0.76 : 0.84,
                  ),
                  itemBuilder: (context, index) {
                    final room = rooms[index];
                    return _LiveCamCard(
                      room: room,
                      onTap: () => _openAffiliateRoom(room),
                      onTagTap: (tag) => setState(() => _selectedTag = tag),
                    );
                  },
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _LiveCamCard extends StatelessWidget {
  const _LiveCamCard({
    required this.room,
    required this.onTap,
    required this.onTagTap,
  });

  final LiveCamRoom room;
  final VoidCallback onTap;
  final ValueChanged<String> onTagTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surfaceElevated,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (room.imageUrl.isNotEmpty)
                Image.network(
                  room.imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: const Color(0xFF141622),
                    child: const Center(
                      child: Icon(
                        Icons.videocam_rounded,
                        color: Colors.white38,
                        size: 36,
                      ),
                    ),
                  ),
                )
              else
                Container(
                  color: const Color(0xFF141622),
                  child: const Center(
                    child: Icon(
                      Icons.videocam_rounded,
                      color: Colors.white38,
                      size: 36,
                    ),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.25),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.90),
                      ],
                      stops: const [0.0, 0.42, 1.0],
                    ),
                  ),
                ),
              ),

              // Top Badges: LIVE + Viewer Count + HD
              Positioned(
                top: 8,
                left: 8,
                right: 8,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'LIVE • ${room.numUsers}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (room.isHd)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: AppTheme.accentCyan.withValues(alpha: 0.6),
                          ),
                        ),
                        child: const Text(
                          'HD',
                          style: TextStyle(
                            color: AppTheme.accentCyan,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Bottom Info: Username, Age, Subject, Tags & Watch CTA
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.age != null
                          ? '${room.username}, ${room.age}'
                          : room.username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (room.roomSubject.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        room.roomSubject,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    ],
                    if (room.tags.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: room.tags.take(2).map((tag) {
                          return GestureDetector(
                            onTap: () => onTagTap(tag),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                '#$tag',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.accentRose,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Center(
                        child: Text(
                          'Watch Free Live Stream',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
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

class _GenderChip extends StatelessWidget {
  const _GenderChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppTheme.accentRose,
      backgroundColor: Colors.white.withValues(alpha: 0.07),
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.white70,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      side: BorderSide.none,
    );
  }
}