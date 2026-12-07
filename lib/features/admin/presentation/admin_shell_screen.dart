import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web/web.dart' as web;

import '../../../core/constants/countries.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../directory/data/model_repository.dart';
import '../../directory/domain/media_item.dart';
import '../../directory/domain/model_entity.dart';
import '../data/admin_repository.dart';
import 'analytics_tab.dart';

final adminModelsProvider = FutureProvider<List<ModelEntity>>((ref) async {
  return ref.watch(adminRepositoryProvider).fetchAllAdminModels();
});

final adminAnalyticsProvider =
    FutureProvider<AdminAnalyticsSummary>((ref) async {
  return ref.watch(adminRepositoryProvider).fetchAnalyticsSummary();
});

final adminModelMediaProvider =
    FutureProvider.family<List<MediaItem>, String>((ref, modelId) async {
  return ref.watch(adminRepositoryProvider).fetchAdminMediaForModel(modelId);
});

class _PickedFile {
  const _PickedFile({
    required this.name,
    required this.bytes,
  });

  final String name;
  final Uint8List bytes;

  String get extension {
    final dot = name.lastIndexOf('.');
    if (dot == -1 || dot == name.length - 1) return 'jpg';
    return name.substring(dot + 1).toLowerCase();
  }
}

Future<List<_PickedFile>> _pickFiles({
  required String accept,
  bool allowMultiple = false,
}) async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept
    ..multiple = allowMultiple;

  final completer = Completer<List<_PickedFile>>();
  var changeStarted = false;

  input.onChange.listen((_) async {
    changeStarted = true;
    final fileList = input.files;
    if (fileList == null || fileList.length == 0) {
      if (!completer.isCompleted) completer.complete(const []);
      return;
    }

    final results = <_PickedFile>[];
    for (var i = 0; i < fileList.length; i++) {
      final file = fileList.item(i);
      if (file == null) continue;
      final arrayBuffer = await file.arrayBuffer().toDart;
      final bytes = arrayBuffer.toDart.asUint8List();
      results.add(_PickedFile(name: file.name, bytes: bytes));
    }

    if (!completer.isCompleted) completer.complete(results);
  });

  web.window.addEventListener(
    'focus',
    ((web.Event _) {
      Timer(const Duration(milliseconds: 300), () {
        if (!changeStarted && !completer.isCompleted) {
          completer.complete(const []);
        }
      });
    }).toJS,
  );

  input.click();
  return completer.future;
}

class AdminShellScreen extends ConsumerStatefulWidget {
  const AdminShellScreen({super.key});

  @override
  ConsumerState<AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends ConsumerState<AdminShellScreen> {
  int _tabIndex = 0; // 0 = Creators, 1 = Media Vault, 2 = Analytics
  String? _selectedModelId;
  bool _busy = false;

  void _invalidateAll([String? modelId]) {
    ref.invalidate(adminModelsProvider);
    ref.invalidate(adminAnalyticsProvider);
    ref.invalidate(modelsStreamProvider);
    ref.invalidate(modelsListProvider);
    ref.invalidate(spotlightModelsProvider);
    if (modelId != null) {
      ref.invalidate(adminModelMediaProvider(modelId));
    }
  }

  Future<void> _handleSignOut() async {
    await ref.read(adminAuthProvider.notifier).signOut();
    if (mounted) {
      context.go('/only-admin/login');
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? const Color(0xFF991B1B) : const Color(0xFF065F46),
      ),
    );
  }

  Future<bool> _confirmDelete(String title, String body) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141622),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: Text(body, style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _openCountryPickerDialog(
    BuildContext parentContext,
    Set<String> selectedCodes,
    VoidCallback onSelectionChanged,
  ) async {
    final searchCtrl = TextEditingController();
    String query = '';

    await showDialog<void>(
      context: parentContext,
      builder: (pickerCtx) {
        return StatefulBuilder(
          builder: (ctx, setPickerState) {
            final filtered = kAllCountries.where((c) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return c.name.toLowerCase().contains(q) ||
                  c.code.toLowerCase().contains(q);
            }).toList();

            return AlertDialog(
              backgroundColor: const Color(0xFF141622),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              ),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Select Blocked Countries',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (selectedCodes.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        setPickerState(() => selectedCodes.clear());
                        onSelectionChanged();
                      },
                      child: const Text(
                        'Clear All',
                        style: TextStyle(color: Color(0xFFFCA5A5)),
                      ),
                    ),
                ],
              ),
              content: SizedBox(
                width: 440,
                height: 420,
                child: Column(
                  children: [
                    TextField(
                      controller: searchCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      onChanged: (val) => setPickerState(() => query = val),
                      decoration: InputDecoration(
                        hintText: 'Search country name or ISO code (e.g. US)...',
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: Colors.white54,
                          size: 20,
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, index) {
                          final country = filtered[index];
                          final checked = selectedCodes.contains(country.code);
                          return CheckboxListTile(
                            dense: true,
                            value: checked,
                            activeColor: const Color(0xFFFF4D6D),
                            checkColor: Colors.white,
                            title: Text(
                              '${country.name} (${country.code})',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                            onChanged: (val) {
                              setPickerState(() {
                                if (val == true) {
                                  selectedCodes.add(country.code);
                                } else {
                                  selectedCodes.remove(country.code);
                                }
                              });
                              onSelectionChanged();
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                ElevatedButton(
                  onPressed: () => Navigator.of(pickerCtx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF4D6D),
                    foregroundColor: Colors.white,
                  ),
                  child: Text('Done (${selectedCodes.length} blocked)'),
                ),
              ],
            );
          },
        );
      },
    );

    searchCtrl.dispose();
  }

  Future<void> _openCreatorDialog({ModelEntity? existing}) async {
    final isEdit = existing != null;
    String initialPrivateLink = existing?.exclusiveUrl ?? '';

    if (isEdit) {
      try {
        final row = await Supabase.instance.client
            .from('creator_private_links')
            .select('destination_url')
            .eq('model_id', existing.id)
            .maybeSingle();
        final vaultUrl = (row?['destination_url'] as String? ?? '').trim();
        if (vaultUrl.isNotEmpty) {
          initialPrivateLink = vaultUrl;
        }
      } catch (_) {}
    }

    if (!mounted) return;

    final nameCtrl = TextEditingController(text: existing?.displayName ?? '');
    final handleCtrl = TextEditingController(text: existing?.handle ?? '');
    final bioCtrl = TextEditingController(text: existing?.bio ?? '');
    final exclusiveCtrl = TextEditingController(text: initialPrivateLink);
    final blockedCountries = <String>{
      ...(existing?.blockedCountries ?? const <String>[]),
    };
    bool isFeatured = existing?.isFeatured ?? false;
    _PickedFile? frontCover;
    _PickedFile? backCover;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        bool saving = false;
        String? errorText;

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> pickCover(bool isFront) async {
              final files = await _pickFiles(accept: 'image/*');
              if (files.isNotEmpty) {
                setDialogState(() {
                  if (isFront) {
                    frontCover = files.first;
                  } else {
                    backCover = files.first;
                  }
                });
              }
            }

            Future<void> submit() async {
              if (nameCtrl.text.trim().isEmpty ||
                  handleCtrl.text.trim().isEmpty) {
                setDialogState(() {
                  errorText = 'Display Name and Handle are required.';
                });
                return;
              }

              setDialogState(() {
                saving = true;
                errorText = null;
              });

              try {
                final repo = ref.read(adminRepositoryProvider);
                final supabase = Supabase.instance.client;
                final sortedBlocked = blockedCountries.toList()..sort();
                final rawLink = exclusiveCtrl.text.trim();

                // Store destination link strictly in creator_private_links (crawler-proof)
                // and leave exclusive_url null on public.models so crawlers cannot read it.
                late final ModelEntity model;
                if (isEdit) {
                  model = await repo.updateModelProfile(existing.id, {
                    'display_name': nameCtrl.text.trim(),
                    'handle': handleCtrl.text
                        .trim()
                        .toLowerCase()
                        .replaceAll('@', ''),
                    'bio': bioCtrl.text.trim(),
                    'categories': const ['all'],
                    'blocked_countries': sortedBlocked,
                    'exclusive_url': null,
                    'is_featured': isFeatured,
                  });
                } else {
                  model = await repo.createModelProfile(
                    displayName: nameCtrl.text,
                    handle: handleCtrl.text,
                    bio: bioCtrl.text,
                    categories: const ['all'],
                    exclusiveUrl: null,
                    isFeatured: isFeatured,
                  );
                  if (sortedBlocked.isNotEmpty) {
                    await repo.updateModelProfile(model.id, {
                      'blocked_countries': sortedBlocked,
                    });
                  }
                }

                if (rawLink.isNotEmpty) {
                  await supabase.from('creator_private_links').upsert(
                    {
                      'model_id': model.id,
                      'destination_url': rawLink,
                      'updated_at': DateTime.now().toUtc().toIso8601String(),
                    },
                    onConflict: 'model_id',
                  );
                } else {
                  await supabase
                      .from('creator_private_links')
                      .delete()
                      .eq('model_id', model.id);
                }

                final updates = <String, dynamic>{};
                if (frontCover != null) {
                  updates['cover_front_url'] = await repo.uploadCoverImage(
                    modelId: model.id,
                    bytes: frontCover!.bytes,
                    slot: 'front',
                    extension: frontCover!.extension,
                  );
                }
                if (backCover != null) {
                  updates['cover_back_url'] = await repo.uploadCoverImage(
                    modelId: model.id,
                    bytes: backCover!.bytes,
                    slot: 'back',
                    extension: backCover!.extension,
                  );
                }

                if (updates.isNotEmpty) {
                  await repo.updateModelProfile(model.id, updates);
                }

                if (dialogCtx.mounted) {
                  Navigator.of(dialogCtx).pop(true);
                }
              } catch (e) {
                setDialogState(() {
                  saving = false;
                  errorText = e.toString();
                });
              }
            }

            return AlertDialog(
              backgroundColor: const Color(0xFF141622),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              ),
              title: Text(
                isEdit ? 'Edit Creator' : 'Add New Creator',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _DialogField(
                        controller: nameCtrl,
                        label: 'Display Name *',
                        hint: 'e.g. Elena Vance',
                      ),
                      const SizedBox(height: 12),
                      _DialogField(
                        controller: handleCtrl,
                        label: 'Handle (Slug) *',
                        hint: 'e.g. elenavance',
                      ),
                      const SizedBox(height: 12),
                      _DialogField(
                        controller: bioCtrl,
                        label: 'Bio',
                        hint: 'Short creator tagline or bio...',
                        maxLines: 3,
                      ),
                      const SizedBox(height: 12),
                      _DialogField(
                        controller: exclusiveCtrl,
                        label: 'Protected Destination Link (HTTPS • Bot-Cloaked)',
                        hint: 'https://...',
                      ),
                      const SizedBox(height: 14),
                      // Geo-Block Countries Selector
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.10),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.public_off_rounded,
                                      color: Color(0xFFFCA5A5),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Geo-Blocked Countries (${blockedCountries.length})',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                TextButton.icon(
                                  onPressed: saving
                                      ? null
                                      : () => _openCountryPickerDialog(
                                            ctx,
                                            blockedCountries,
                                            () => setDialogState(() {}),
                                          ),
                                  icon: const Icon(Icons.add_rounded, size: 17),
                                  label: const Text('Manage'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFF00AEEF),
                                  ),
                                ),
                              ],
                            ),
                            if (blockedCountries.isEmpty)
                              const Text(
                                'Visible worldwide (no countries blocked).',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              )
                            else
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: (blockedCountries.toList()..sort())
                                    .map((code) {
                                  final match = kAllCountries
                                      .where((c) => c.code == code)
                                      .toList();
                                  final label = match.isNotEmpty
                                      ? '${match.first.name} ($code)'
                                      : code;
                                  return InputChip(
                                    label: Text(
                                      label,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                      ),
                                    ),
                                    backgroundColor: const Color(0xFF7F1D1D)
                                        .withValues(alpha: 0.55),
                                    deleteIconColor: Colors.white70,
                                    onDeleted: saving
                                        ? null
                                        : () => setDialogState(
                                              () =>
                                                  blockedCountries.remove(code),
                                            ),
                                  );
                                }).toList(),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: saving ? null : () => pickCover(true),
                              icon: const Icon(Icons.image_outlined, size: 18),
                              label: Text(
                                frontCover != null
                                    ? frontCover!.name
                                    : (isEdit &&
                                            existing.coverFrontUrl.isNotEmpty)
                                        ? 'Replace Front Cover'
                                        : 'Front Cover',
                                overflow: TextOverflow.ellipsis,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.2),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: saving ? null : () => pickCover(false),
                              icon: const Icon(Icons.flip_outlined, size: 18),
                              label: Text(
                                backCover != null
                                    ? backCover!.name
                                    : (isEdit &&
                                            existing.coverBackUrl.isNotEmpty)
                                        ? 'Replace Back Cover'
                                        : 'Hover Back Cover',
                                overflow: TextOverflow.ellipsis,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.2),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Spotlight / Featured Creator',
                          style: TextStyle(color: Colors.white, fontSize: 14),
                        ),
                        value: isFeatured,
                        activeThumbColor: const Color(0xFFFF4D6D),
                        onChanged: saving
                            ? null
                            : (val) => setDialogState(() => isFeatured = val),
                      ),
                      if (errorText != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          errorText!,
                          style: const TextStyle(
                            color: Color(0xFFFCA5A5),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      saving ? null : () => Navigator.of(dialogCtx).pop(false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: saving ? null : submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF4D6D),
                    foregroundColor: Colors.white,
                  ),
                  child: Text(
                    saving
                        ? 'Saving...'
                        : (isEdit ? 'Save Changes' : 'Create Creator'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    handleCtrl.dispose();
    bioCtrl.dispose();
    exclusiveCtrl.dispose();

    if (saved == true) {
      _invalidateAll(existing?.id);
      _showSnack(
        isEdit
            ? 'Creator profile updated successfully.'
            : 'Creator profile created successfully.',
      );
    }
  }

  Future<void> _uploadMediaForModel(ModelEntity model) async {
    final files = await _pickFiles(
      accept: 'image/*,video/*',
      allowMultiple: true,
    );
    if (files.isEmpty) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      int uploadedCount = 0;

      for (final file in files) {
        final ext = file.extension;
        final isVideo = ext == 'mp4' || ext == 'mov' || ext == 'webm';

        final url = await repo.uploadMediaFile(
          modelId: model.id,
          bytes: file.bytes,
          fileName: file.name,
        );

        await repo.addMediaItem(
          modelId: model.id,
          mediaUrl: url,
          mediaType: isVideo ? 'video' : 'photo',
          category: 'all',
          aspectRatio: isVideo ? '9:16' : '4:5',
        );
        uploadedCount++;
      }

      _invalidateAll(model.id);
      _showSnack(
        'Uploaded $uploadedCount media item(s) for ${model.displayName}.',
      );
    } catch (e) {
      _showSnack('Upload failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final modelsAsync = ref.watch(adminModelsProvider);
    final analyticsAsync = ref.watch(adminAnalyticsProvider);

    return GradientScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Bar
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF00AEEF).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_rounded,
                            color: Color(0xFF00AEEF),
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'OnlyCatalogue Admin',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Manage creators, media vaults & telemetry',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _openCreatorDialog(),
                          icon: const Icon(
                            Icons.person_add_alt_1_rounded,
                            size: 18,
                          ),
                          label: const Text('Add Creator'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFF4D6D),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/'),
                          icon: const Icon(Icons.public_rounded, size: 18),
                          label: const Text('View Live Directory'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.2),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _handleSignOut,
                          icon: const Icon(Icons.logout_rounded, size: 18),
                          label: const Text('Sign Out'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.10),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // KPI Summary Strip
                analyticsAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => _ErrorBanner(
                    message: 'Analytics unavailable: $e',
                    onRetry: _invalidateAll,
                  ),
                  data: (stats) => Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      _KpiCard(
                        label: 'Total Creators',
                        value: '${stats.totalModels}',
                        icon: Icons.people_alt_rounded,
                        accent: const Color(0xFF00AEEF),
                      ),
                      _KpiCard(
                        label: 'Published Media',
                        value: '${stats.totalMedia}',
                        icon: Icons.perm_media_rounded,
                        accent: const Color(0xFFA855F7),
                      ),
                      _KpiCard(
                        label: '7d Profile Views',
                        value: '${stats.totalProfileViews}',
                        icon: Icons.visibility_rounded,
                        accent: const Color(0xFF10B981),
                      ),
                      _KpiCard(
                        label: '7d Exclusive Clicks',
                        value: '${stats.totalOutboundClicks}',
                        icon: Icons.open_in_new_rounded,
                        accent: const Color(0xFFFF4D6D),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Navigation Pills
                Wrap(
                  spacing: 10,
                  children: [
                    _TabChip(
                      label: 'Creators Directory',
                      selected: _tabIndex == 0,
                      onTap: () => setState(() => _tabIndex = 0),
                    ),
                    _TabChip(
                      label: 'Media Vault',
                      selected: _tabIndex == 1,
                      onTap: () => setState(() => _tabIndex = 1),
                    ),
                    _TabChip(
                      label: 'Analytics',
                      selected: _tabIndex == 2,
                      onTap: () => setState(() => _tabIndex = 2),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                if (_busy) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 16),
                ],

                // Tab Body
                if (_tabIndex == 0)
                  _buildCreatorsTab(modelsAsync)
                else if (_tabIndex == 1)
                  _buildMediaVaultTab(modelsAsync)
                else
                  const AnalyticsTab(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreatorsTab(AsyncValue<List<ModelEntity>> modelsAsync) {
    return modelsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => _ErrorBanner(
        message: 'Failed to load models from Supabase: $err',
        onRetry: _invalidateAll,
      ),
      data: (models) {
        if (models.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.person_search_rounded,
                  size: 48,
                  color: Colors.white38,
                ),
                const SizedBox(height: 12),
                const Text(
                  'No creators in your directory yet',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Click "Add Creator" above to publish your first profile and upload covers.',
                  style: TextStyle(color: Colors.white60, fontSize: 14),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () => _openCreatorDialog(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Create First Creator'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF4D6D),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          );
        }

        return Column(
          children: models.map((model) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 56,
                          height: 70,
                          color: Colors.white.withValues(alpha: 0.08),
                          child: model.coverFrontUrl.isNotEmpty
                              ? Image.network(
                                  model.coverFrontUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.person_rounded,
                                    color: Colors.white38,
                                  ),
                                )
                              : const Icon(
                                  Icons.person_rounded,
                                  color: Colors.white38,
                                ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                model.displayName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (model.isFeatured)
                                const _Badge(
                                  text: 'SPOTLIGHT',
                                  color: Color(0xFFFF4D6D),
                                ),
                              if (!model.isActive)
                                const _Badge(
                                  text: 'HIDDEN',
                                  color: Colors.amber,
                                ),
                              if (model.blockedCountries.isNotEmpty)
                                _Badge(
                                  text:
                                      '${model.blockedCountries.length} GEO-BLOCKED',
                                  color: const Color(0xFFFCA5A5),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '@${model.handle} • ${model.mediaCount} media • ★ ${model.ratingAvg.toStringAsFixed(1)} (${model.ratingCount}) • ${model.viewCount} views',
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _uploadMediaForModel(model),
                        icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                        label: const Text('Upload Media'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.2),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit Profile',
                        onPressed: () => _openCreatorDialog(existing: model),
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: Colors.white70,
                        ),
                      ),
                      IconButton(
                        tooltip: model.isFeatured
                            ? 'Remove Spotlight'
                            : 'Mark Spotlight',
                        onPressed: () async {
                          try {
                            await ref
                                .read(adminRepositoryProvider)
                                .updateModelProfile(
                                  model.id,
                                  {'is_featured': !model.isFeatured},
                                );
                            _invalidateAll();
                          } catch (e) {
                            _showSnack('Update failed: $e', isError: true);
                          }
                        },
                        icon: Icon(
                          model.isFeatured
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: model.isFeatured
                              ? const Color(0xFFFF4D6D)
                              : Colors.white60,
                        ),
                      ),
                      IconButton(
                        tooltip: model.isActive
                            ? 'Hide from Directory'
                            : 'Publish to Directory',
                        onPressed: () async {
                          try {
                            await ref
                                .read(adminRepositoryProvider)
                                .updateModelProfile(
                                  model.id,
                                  {'is_active': !model.isActive},
                                );
                            _invalidateAll();
                          } catch (e) {
                            _showSnack('Update failed: $e', isError: true);
                          }
                        },
                        icon: Icon(
                          model.isActive
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          color: Colors.white70,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete Creator',
                        onPressed: () async {
                          final ok = await _confirmDelete(
                            'Delete ${model.displayName}?',
                            'This will permanently remove the profile, covers, and all uploaded media.',
                          );
                          if (!ok) return;
                          try {
                            await ref
                                .read(adminRepositoryProvider)
                                .deleteModelProfile(model.id);
                            _invalidateAll(model.id);
                            _showSnack('Deleted ${model.displayName}.');
                          } catch (e) {
                            _showSnack('Delete failed: $e', isError: true);
                          }
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Color(0xFFFCA5A5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildMediaVaultTab(AsyncValue<List<ModelEntity>> modelsAsync) {
    return modelsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _ErrorBanner(message: '$e', onRetry: _invalidateAll),
      data: (models) {
        if (models.isEmpty) {
          return const Text(
            'Create a creator profile first to manage media items.',
            style: TextStyle(color: Colors.white70),
          );
        }

        final activeId = _selectedModelId != null &&
                models.any((m) => m.id == _selectedModelId)
            ? _selectedModelId!
            : models.first.id;
        final activeModel = models.firstWhere((m) => m.id == activeId);
        final mediaAsync = ref.watch(adminModelMediaProvider(activeId));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<String>(
                  value: activeId,
                  dropdownColor: const Color(0xFF141622),
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                  items: models
                      .map(
                        (m) => DropdownMenuItem(
                          value: m.id,
                          child: Text('${m.displayName} (@${m.handle})'),
                        ),
                      )
                      .toList(),
                  onChanged: (val) => setState(() => _selectedModelId = val),
                ),
                ElevatedButton.icon(
                  onPressed: () => _uploadMediaForModel(activeModel),
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('Upload Photos / Videos'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00AEEF),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            mediaAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => _ErrorBanner(
                message: 'Failed to load media: $err',
                onRetry: () => ref.invalidate(adminModelMediaProvider(activeId)),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No media uploaded for this creator yet.',
                      style: TextStyle(color: Colors.white60),
                    ),
                  );
                }

                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: items.map((item) {
                    return Container(
                      width: 170,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(14),
                            ),
                            child: SizedBox(
                              height: 190,
                              child: item.mediaType == MediaType.photo
                                  ? Image.network(
                                      item.mediaUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          color: Colors.white38,
                                        ),
                                      ),
                                    )
                                  : Container(
                                      color: Colors.black45,
                                      child: const Center(
                                        child: Icon(
                                          Icons.play_circle_fill_rounded,
                                          size: 42,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    item.mediaType.name.toUpperCase(),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: Color(0xFFFCA5A5),
                                  ),
                                  onPressed: () async {
                                    final ok = await _confirmDelete(
                                      'Delete Media Item?',
                                      'This media file will be permanently removed from storage.',
                                    );
                                    if (!ok) return;
                                    try {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .deleteMediaItem(item);
                                      _invalidateAll(activeId);
                                    } catch (e) {
                                      _showSnack(
                                        'Delete failed: $e',
                                        isError: true,
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 270,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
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
      selectedColor: const Color(0xFFFF4D6D),
      backgroundColor: Colors.white.withValues(alpha: 0.07),
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.white70,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide.none,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF7F1D1D).withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFFCA5A5).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFFCA5A5)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _DialogField extends StatelessWidget {
  const _DialogField({
    required this.controller,
    required this.label,
    required this.hint,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: Colors.white70),
        hintStyle: const TextStyle(color: Colors.white38),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}