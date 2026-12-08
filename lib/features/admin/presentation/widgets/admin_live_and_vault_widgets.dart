import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../directory/domain/media_item.dart';
import '../../data/admin_repository.dart';

/// 1. Live Online Visitors Card (shows current page & real-time stay duration)
class LiveVisitorsActivityCard extends ConsumerStatefulWidget {
  const LiveVisitorsActivityCard({super.key});

  @override
  ConsumerState<LiveVisitorsActivityCard> createState() =>
      _LiveVisitorsActivityCardState();
}

class _LiveVisitorsActivityCardState
    extends ConsumerState<LiveVisitorsActivityCard> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Refresh formatted stay duration every second smoothly
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visitorsAsync = ref.watch(activeVisitorsProvider);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
              const Expanded(
                child: Text(
                  'Live Active Visitors',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              visitorsAsync.when(
                data: (list) => Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF22C55E).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${list.length} online',
                    style: const TextStyle(
                      color: Color(0xFF4ADE80),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                loading: () => const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (_, _) => const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 14),
          visitorsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: CircularProgressIndicator(color: AppTheme.accentRose),
              ),
            ),
            error: (err, _) => Text(
              'Unable to load live visitors: $err',
              style: const TextStyle(color: Colors.white60, fontSize: 13),
            ),
            data: (visitors) {
              if (visitors.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No active visitors browsing right now.',
                    style: TextStyle(color: Colors.white60, fontSize: 13.5),
                  ),
                );
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visitors.length,
                separatorBuilder: (_, _) => Divider(
                  height: 16,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
                itemBuilder: (context, index) {
                  final v = visitors[index];
                  final elapsed =
                      DateTime.now().toUtc().difference(v.startedAt);
                  final mins = elapsed.inMinutes;
                  final secs = elapsed.inSeconds % 60;
                  final liveStay = mins > 0
                      ? '${mins}m ${secs.toString().padLeft(2, '0')}s'
                      : '${secs}s';

                  return Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          v.deviceType.contains('Android') ||
                                  v.deviceType.contains('iOS')
                              ? Icons.smartphone_rounded
                              : Icons.public_rounded,
                          size: 18,
                          color: AppTheme.accentCyan,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              v.pageLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${v.currentPath} • ${v.deviceType}',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.accentRose.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.timer_outlined,
                              size: 13,
                              color: AppTheme.accentRose,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              liveStay,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 2. Media Vault with Separated Photos & Videos Tabs, Multi-Select Delete & Drive Import
class SeparatedMediaVaultSection extends StatefulWidget {
  final List<MediaItem> mediaItems;
  final ValueChanged<MediaItem> onDeleteItem;
  final Future<void> Function(List<MediaItem> items)? onBulkDeleteItems;
  final Future<void> Function(MediaItem item, String slot)? onSetAsCover;
  final VoidCallback? onUploadPhoto;
  final VoidCallback? onUploadVideo;
  final VoidCallback? onImportGoogleDrive;

  const SeparatedMediaVaultSection({
    super.key,
    required this.mediaItems,
    required this.onDeleteItem,
    this.onBulkDeleteItems,
    this.onSetAsCover,
    this.onUploadPhoto,
    this.onUploadVideo,
    this.onImportGoogleDrive,
  });

  @override
  State<SeparatedMediaVaultSection> createState() =>
      _SeparatedMediaVaultSectionState();
}

class _SeparatedMediaVaultSectionState
    extends State<SeparatedMediaVaultSection> {
  int _activeTab = 0; // 0 = Photos, 1 = Videos
  bool _selectionMode = false;
  final Set<String> _selectedIds = <String>{};

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) {
          _selectionMode = false;
        }
      } else {
        _selectionMode = true;
        _selectedIds.add(id);
      }
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.mediaItems
        .where((m) => m.mediaType != MediaType.video)
        .toList();
    final videos = widget.mediaItems
        .where((m) => m.mediaType == MediaType.video)
        .toList();

    final visibleItems = _activeTab == 0 ? photos : videos;
    final isPhotos = _activeTab == 0;

    // Remove any IDs that are no longer present in the vault
    final validIds = widget.mediaItems.map((e) => e.id).toSet();
    _selectedIds.removeWhere((id) => !validIds.contains(id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Segmented Header Switcher: Photos vs Videos
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _VaultTabButton(
                  icon: Icons.photo_library_rounded,
                  label: 'Photos (${photos.length})',
                  selected: isPhotos,
                  accent: AppTheme.accentCyan,
                  onTap: () => setState(() {
                    _activeTab = 0;
                    _selectionMode = false;
                    _selectedIds.clear();
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _VaultTabButton(
                  icon: Icons.videocam_rounded,
                  label: 'Videos (${videos.length})',
                  selected: !isPhotos,
                  accent: AppTheme.accentRose,
                  onTap: () => setState(() {
                    _activeTab = 1;
                    _selectionMode = false;
                    _selectedIds.clear();
                  }),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Vault Toolbar: Upload, Google Drive Import & Multi-Select Toggle
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if ((isPhotos ? widget.onUploadPhoto : widget.onUploadVideo) !=
                    null)
                  OutlinedButton.icon(
                    onPressed:
                        isPhotos ? widget.onUploadPhoto : widget.onUploadVideo,
                    icon: Icon(
                      isPhotos
                          ? Icons.add_photo_alternate_outlined
                          : Icons.video_call_outlined,
                      size: 18,
                    ),
                    label: Text(isPhotos ? 'Add Photos' : 'Add Videos'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                  ),
                if (widget.onImportGoogleDrive != null)
                  OutlinedButton.icon(
                    onPressed: widget.onImportGoogleDrive,
                    icon: const Icon(Icons.add_to_drive_rounded, size: 18),
                    label: const Text('Import Drive Link'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF4ADE80),
                      side: const BorderSide(color: Color(0xFF4ADE80)),
                    ),
                  ),
              ],
            ),
            if (visibleItems.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    if (_selectionMode) {
                      _selectionMode = false;
                      _selectedIds.clear();
                    } else {
                      _selectionMode = true;
                    }
                  });
                },
                icon: Icon(
                  _selectionMode
                      ? Icons.close_rounded
                      : Icons.checklist_rounded,
                  size: 18,
                ),
                label: Text(_selectionMode ? 'Cancel Select' : 'Select'),
                style: OutlinedButton.styleFrom(
                  foregroundColor:
                      _selectionMode ? Colors.redAccent : Colors.white70,
                  side: BorderSide(
                    color: _selectionMode
                        ? Colors.redAccent
                        : Colors.white.withValues(alpha: 0.22),
                  ),
                ),
              ),
          ],
        ),

        // Multi-Select Bulk Action Bar
        if (_selectionMode) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppTheme.accentRose.withValues(alpha: 0.55),
              ),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${_selectedIds.length} of ${visibleItems.length} selected',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          if (_selectedIds.length == visibleItems.length) {
                            _selectedIds.clear();
                          } else {
                            _selectedIds
                              ..clear()
                              ..addAll(visibleItems.map((e) => e.id));
                          }
                        });
                      },
                      icon: const Icon(Icons.select_all_rounded, size: 18),
                      label: Text(
                        _selectedIds.length == visibleItems.length
                            ? 'Deselect All'
                            : 'Select All',
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.accentCyan,
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _selectedIds.isEmpty
                          ? null
                          : () async {
                              final toDelete = visibleItems
                                  .where((e) => _selectedIds.contains(e.id))
                                  .toList();
                              if (widget.onBulkDeleteItems != null) {
                                await widget.onBulkDeleteItems!(toDelete);
                              } else {
                                for (final item in toDelete) {
                                  widget.onDeleteItem(item);
                                }
                              }
                              if (mounted) _exitSelectionMode();
                            },
                      icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                      label: Text('Delete (${_selectedIds.length})'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),

        if (visibleItems.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Column(
              children: [
                Icon(
                  isPhotos
                      ? Icons.add_photo_alternate_outlined
                      : Icons.video_call_outlined,
                  size: 42,
                  color: Colors.white38,
                ),
                const SizedBox(height: 10),
                Text(
                  isPhotos
                      ? 'No photos in this creator\'s vault yet.'
                      : 'No videos in this creator\'s vault yet.',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                if ((isPhotos ? widget.onUploadPhoto : widget.onUploadVideo) !=
                    null) ...[
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed:
                        isPhotos ? widget.onUploadPhoto : widget.onUploadVideo,
                    icon: const Icon(Icons.upload_rounded, size: 18),
                    label: Text(isPhotos ? 'Upload Photos' : 'Upload Videos'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          isPhotos ? AppTheme.accentCyan : AppTheme.accentRose,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 820
                  ? 4
                  : constraints.maxWidth >= 520
                      ? 3
                      : 2;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visibleItems.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: isPhotos ? 0.85 : 0.72,
                ),
                itemBuilder: (context, index) {
                  final item = visibleItems[index];
                  final isSelected = _selectedIds.contains(item.id);
                  final previewUrl = item.thumbnailUrl.isNotEmpty
                      ? item.thumbnailUrl
                      : item.mediaUrl;

                  return GestureDetector(
                    onLongPress: () => _toggleSelection(item.id),
                    onTap: () {
                      if (_selectionMode) {
                        _toggleSelection(item.id);
                      } else {
                        showDialog<void>(
                          context: context,
                          builder: (dialogContext) => Dialog(
                            backgroundColor: Colors.transparent,
                            child: Stack(
                              alignment: Alignment.topRight,
                              children: [
                                InteractiveViewer(
                                  child: Image.network(
                                    previewUrl,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => const Center(
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        color: Colors.white70,
                                        size: 48,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                  icon: const Icon(Icons.close_rounded),
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.accentRose
                              : Colors.white.withValues(alpha: 0.10),
                          width: isSelected ? 2.5 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (previewUrl.isNotEmpty)
                            Image.network(
                              previewUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Center(
                                child: Icon(
                                  isPhotos
                                      ? Icons.image_outlined
                                      : Icons.movie_outlined,
                                  color: Colors.white38,
                                  size: 32,
                                ),
                              ),
                            )
                          else
                            Center(
                              child: Icon(
                                isPhotos
                                    ? Icons.image_outlined
                                    : Icons.movie_outlined,
                                color: Colors.white38,
                                size: 32,
                              ),
                            ),
                          if (!isPhotos)
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                            ),

                          // Top-left selection checkbox
                          Positioned(
                            top: 8,
                            left: 8,
                            child: GestureDetector(
                              onTap: () => _toggleSelection(item.id),
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppTheme.accentRose
                                      : Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppTheme.accentRose
                                        : Colors.white54,
                                    width: 1.5,
                                  ),
                                ),
                                child: isSelected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      )
                                    : null,
                              ),
                            ),
                          ),

                          // Top-right options menu (Cover assignment, Copy URL, Multi-select, Delete)
                          if (!_selectionMode)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Material(
                                color: Colors.black.withValues(alpha: 0.72),
                                shape: const CircleBorder(),
                                child: PopupMenuButton<String>(
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(
                                    Icons.more_vert_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  color: AppTheme.surfaceElevated,
                                  onSelected: (action) async {
                                    if (action == 'front_cover' &&
                                        widget.onSetAsCover != null) {
                                      await widget.onSetAsCover!(item, 'front');
                                    } else if (action == 'back_cover' &&
                                        widget.onSetAsCover != null) {
                                      await widget.onSetAsCover!(item, 'back');
                                    } else if (action == 'copy_url') {
                                      await Clipboard.setData(
                                        ClipboardData(text: item.mediaUrl),
                                      );
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Copied R2 media URL to clipboard.',
                                            ),
                                          ),
                                        );
                                      }
                                    } else if (action == 'select') {
                                      _toggleSelection(item.id);
                                    } else if (action == 'delete') {
                                      widget.onDeleteItem(item);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    if (isPhotos &&
                                        widget.onSetAsCover != null) ...[
                                      const PopupMenuItem(
                                        value: 'front_cover',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.portrait_rounded,
                                              color: AppTheme.accentCyan,
                                              size: 18,
                                            ),
                                            SizedBox(width: 8),
                                            Text(
                                              'Set as Front Cover',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'back_cover',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.flip_rounded,
                                              color: Color(0xFFA855F7),
                                              size: 18,
                                            ),
                                            SizedBox(width: 8),
                                            Text(
                                              'Set as Hover Back Cover',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    const PopupMenuItem(
                                      value: 'copy_url',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.link_rounded,
                                            color: Colors.white70,
                                            size: 18,
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'Copy R2 URL',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'select',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.check_box_outlined,
                                            color: Colors.white70,
                                            size: 18,
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'Select Multiple',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.delete_outline_rounded,
                                            color: Colors.redAccent,
                                            size: 18,
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'Delete',
                                            style: TextStyle(
                                              color: Colors.redAccent,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}

class _VaultTabButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _VaultTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? accent.withValues(alpha: 0.22) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.6)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? accent : Colors.white60,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}