import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/countries.dart';
import '../../../core/widgets/gradient_scaffold.dart';
import '../../directory/data/model_repository.dart';
import '../../directory/domain/media_item.dart';
import '../../directory/domain/model_entity.dart';
import '../data/admin_repository.dart';
import 'analytics_tab.dart';
import 'widgets/admin_live_and_vault_widgets.dart';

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

const Set<String> _videoExtensions = {
  'mp4',
  'm4v',
  'mov',
  'webm',
  'mkv',
  'avi',
  'wmv',
  'flv',
  '3gp',
  '3g2',
  'ogv',
  'ogg',
  'mpeg',
  'mpg',
  'mpe',
  'ts',
  'm2ts',
  'mts',
  'vob',
  'f4v',
  'm3u8',
};

Future<List<_PickedFile>> _pickFiles({
  bool allowMultiple = false,
}) async {
  final files = await FilePicker.pickFiles(type: FileType.any);
  if (files.isEmpty) return const [];

  final selected = allowMultiple ? files : [files.first];
  final picked = <_PickedFile>[];
  for (final file in selected) {
    final bytes = await file.xFile.readAsBytes();
    if (bytes.isEmpty) continue;
    picked.add(_PickedFile(name: file.name, bytes: bytes));
  }
  return picked;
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
  final TextEditingController _creatorSearchCtrl = TextEditingController();
  String _creatorSearchQuery = '';

  @override
  void dispose() {
    _creatorSearchCtrl.dispose();
    super.dispose();
  }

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
              final files = await _pickFiles(allowMultiple: false);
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

  Future<void> _openUploadSourceChooser(
    ModelEntity model, {
    String? forceMediaType,
  }) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141622),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Upload Media',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Destination: ${model.displayName} (@${model.handle})',
                    style:
                        const TextStyle(color: Colors.white60, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(ctx).pop(),
              icon: const Icon(Icons.close_rounded, color: Colors.white60),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _UploadSourceOptionTile(
                icon: Icons.computer_rounded,
                accent: const Color(0xFF00AEEF),
                title: 'Upload from Computer / Device',
                subtitle: 'Select one or multiple local photo & video files',
                onTap: () => Navigator.of(ctx).pop('device'),
              ),
              const SizedBox(height: 10),
              _UploadSourceOptionTile(
                icon: Icons.link_rounded,
                accent: const Color(0xFFA855F7),
                title: 'Import from Direct Link',
                subtitle:
                    'Paste direct HTTPS image or video URLs (one per line)',
                onTap: () => Navigator.of(ctx).pop('link'),
              ),
              const SizedBox(height: 10),
              _UploadSourceOptionTile(
                icon: Icons.add_to_drive_rounded,
                accent: const Color(0xFF34D399),
                title: 'Import from Google Drive',
                subtitle:
                    'Supports single file links or an entire public Drive folder',
                onTap: () => Navigator.of(ctx).pop('gdrive'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || choice == null) return;

    if (choice == 'device') {
      await _uploadMediaForModel(model, forceMediaType: forceMediaType);
    } else if (choice == 'link') {
      await _openRemoteImportDialog(
        model,
        mode: 'link',
        initialMediaType: forceMediaType ?? 'auto',
      );
    } else if (choice == 'gdrive') {
      await _openRemoteImportDialog(
        model,
        mode: 'gdrive',
        initialMediaType: forceMediaType ?? 'auto',
      );
    }
  }

  Future<void> _openRemoteImportDialog(
    ModelEntity model, {
    required String mode, // 'link' or 'gdrive'
    String initialMediaType = 'auto',
  }) async {
    final linksCtrl = TextEditingController();
    String typeOverride = initialMediaType;
    final isDrive = mode == 'gdrive';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        bool importing = false;
        String statusText = '';
        String? errorText;

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> startImport() async {
              final rawLines = linksCtrl.text
                  .split(RegExp(r'[\r\n,]+'))
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList();

              if (rawLines.isEmpty) {
                setDialogState(() {
                  errorText = isDrive
                      ? 'Paste at least one public Google Drive file or folder link.'
                      : 'Paste at least one direct HTTPS photo or video link.';
                });
                return;
              }

              setDialogState(() {
                importing = true;
                errorText = null;
                statusText = 'Processing ${rawLines.length} link(s)...';
              });

              final repo = ref.read(adminRepositoryProvider);
              const r2Base = String.fromEnvironment(
                'R2_API_BASE_URL',
                defaultValue: 'https://onlycatalogue.com',
              );
              const r2Secret = String.fromEnvironment('R2_UPLOAD_SECRET');

              int importedCount = 0;
              final failures = <String>[];

              for (int i = 0; i < rawLines.length; i++) {
                setDialogState(() {
                  statusText = isDrive
                      ? 'Importing Drive link ${i + 1} of ${rawLines.length} (folders may take a moment)...'
                      : 'Downloading URL ${i + 1} of ${rawLines.length}...';
                });

                try {
                  final endpoint = isDrive
                      ? '$r2Base/api/r2/import-gdrive'
                      : '$r2Base/api/r2/import-url';

                  final res = await http.post(
                    Uri.parse(endpoint),
                    headers: {
                      'Authorization': 'Bearer $r2Secret',
                      'Content-Type': 'application/json',
                    },
                    body: jsonEncode({
                      if (isDrive)
                        'driveUrl': rawLines[i]
                      else
                        'sourceUrl': rawLines[i],
                      'modelId': model.id,
                      if (typeOverride != 'auto')
                        'forceMediaType': typeOverride,
                    }),
                  );

                  final decoded = jsonDecode(res.body) as Map<String, dynamic>;
                  if (res.statusCode < 200 || res.statusCode >= 300) {
                    failures.add(
                      'Link ${i + 1}: ${decoded['error'] ?? 'HTTP ${res.statusCode}'}',
                    );
                    continue;
                  }

                  final items =
                      (decoded['items'] as List<dynamic>? ?? const []);
                  for (final rawItem in items) {
                    final map = rawItem as Map<String, dynamic>;
                    final publicUrl = map['publicUrl'] as String;
                    final resolvedType =
                        (map['mediaType'] as String?) ?? 'photo';

                    await repo.addMediaItem(
                      modelId: model.id,
                      mediaUrl: publicUrl,
                      mediaType: resolvedType,
                      category: 'all',
                      aspectRatio: resolvedType == 'video' ? '9:16' : '4:5',
                    );
                    importedCount++;
                  }

                  final partialErrors =
                      (decoded['errors'] as List<dynamic>? ?? const []);
                  for (final err in partialErrors) {
                    failures.add(err.toString());
                  }
                } catch (e) {
                  failures.add('Link ${i + 1}: $e');
                }
              }

              _invalidateAll(model.id);

              if (failures.isEmpty) {
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                _showSnack(
                  'Imported $importedCount media item(s) to Cloudflare R2.',
                );
              } else {
                setDialogState(() {
                  importing = false;
                  statusText = 'Imported $importedCount item(s).';
                  errorText = failures.join('\n');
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
                isDrive
                    ? 'Import from Google Drive → ${model.displayName}'
                    : 'Import from Direct Link → ${model.displayName}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SizedBox(
                width: 490,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isDrive
                          ? 'Paste public Google Drive file links OR a public Google Drive folder link (one per line). Make sure sharing is set to "Anyone with the link".'
                          : 'Paste direct HTTPS image or video URLs (one per line). Files will be downloaded and saved to your R2 bucket.',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: linksCtrl,
                      maxLines: 5,
                      enabled: !importing,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: isDrive
                            ? 'https://drive.google.com/drive/folders/1AbC...\nhttps://drive.google.com/file/d/2XyZ.../view'
                            : 'https://example.com/photo.jpg\nhttps://example.com/clip.mp4',
                        hintStyle: const TextStyle(color: Colors.white30),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: typeOverride,
                      dropdownColor: const Color(0xFF141622),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Media Type',
                        labelStyle: const TextStyle(color: Colors.white70),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'auto',
                          child: Text('Auto-detect (Photos & Videos)'),
                        ),
                        DropdownMenuItem(
                          value: 'photo',
                          child: Text('Force Photo'),
                        ),
                        DropdownMenuItem(
                          value: 'video',
                          child: Text('Force Video'),
                        ),
                      ],
                      onChanged: importing
                          ? null
                          : (val) {
                              if (val != null) {
                                setDialogState(() => typeOverride = val);
                              }
                            },
                    ),
                    if (statusText.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        statusText,
                        style: const TextStyle(
                          color: Color(0xFF34D399),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 120),
                        child: SingleChildScrollView(
                          child: Text(
                            errorText!,
                            style: const TextStyle(
                              color: Color(0xFFFCA5A5),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      importing ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Close'),
                ),
                ElevatedButton.icon(
                  onPressed: importing ? null : startImport,
                  icon: const Icon(Icons.cloud_download_rounded, size: 18),
                  label: Text(importing ? 'Importing...' : 'Import to R2'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDrive
                        ? const Color(0xFF10B981)
                        : const Color(0xFFA855F7),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    linksCtrl.dispose();
  }

  Future<void> _uploadMediaForModel(
    ModelEntity model, {
    String? forceMediaType,
  }) async {
    final files = await _pickFiles(allowMultiple: true);
    if (files.isEmpty) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      int uploadedCount = 0;

      for (final file in files) {
        final ext = file.extension;
        final isVideo = forceMediaType != null
            ? forceMediaType == 'video'
            : _videoExtensions.contains(ext);
        final resolvedType = isVideo ? 'video' : 'photo';

        final url = await repo.uploadMediaFile(
          modelId: model.id,
          bytes: file.bytes,
          fileName: file.name,
          mediaType: resolvedType,
        );

        await repo.addMediaItem(
          modelId: model.id,
          mediaUrl: url,
          mediaType: resolvedType,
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
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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

                Wrap(
                  spacing: 10,
                  runSpacing: 8,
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
                      label: 'Analytics & Live Visitors',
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

                if (_tabIndex == 0)
                  _buildCreatorsTab(modelsAsync)
                else if (_tabIndex == 1)
                  _buildMediaVaultTab(modelsAsync)
                else
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LiveVisitorsActivityCard(),
                      SizedBox(height: 20),
                      AnalyticsTab(),
                    ],
                  ),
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

        final q = _creatorSearchQuery.trim().toLowerCase();
        final filteredModels = q.isEmpty
            ? models
            : models.where((m) {
                return m.displayName.toLowerCase().contains(q) ||
                    m.handle.toLowerCase().contains(q) ||
                    '@${m.handle}'.toLowerCase().contains(q) ||
                    m.bio.toLowerCase().contains(q);
              }).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: TextField(
                controller: _creatorSearchCtrl,
                onChanged: (val) => setState(() => _creatorSearchQuery = val),
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search creators by name, @handle, or bio...',
                  hintStyle: const TextStyle(color: Colors.white54),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Color(0xFFFF4D6D),
                  ),
                  suffixIcon: _creatorSearchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white60,
                            size: 20,
                          ),
                          onPressed: () {
                            _creatorSearchCtrl.clear();
                            setState(() => _creatorSearchQuery = '');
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

            if (filteredModels.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    'No creators matched "$_creatorSearchQuery"',
                    style: const TextStyle(color: Colors.white60, fontSize: 14),
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final crossAxisCount = width >= 980 ? 3 : 2;
                  final spacing = width < 520 ? 10.0 : 14.0;

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredModels.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: spacing,
                      mainAxisSpacing: spacing,
                      childAspectRatio: width < 520 ? 0.62 : 0.78,
                    ),
                    itemBuilder: (context, index) {
                      final model = filteredModels[index];
                      return _AdminCreatorGridCard(
                        model: model,
                        onUploadMedia: () => _openUploadSourceChooser(model),
                        onEdit: () => _openCreatorDialog(existing: model),
                        onToggleFeatured: () async {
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
                        onToggleActive: () async {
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
                        onDelete: () async {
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
                      );
                    },
                  );
                },
              ),
          ],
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
                  onPressed: () => _openUploadSourceChooser(activeModel),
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
              data: (items) => SeparatedMediaVaultSection(
                mediaItems: items,
                onUploadPhoto: () => _openUploadSourceChooser(
                  activeModel,
                  forceMediaType: 'photo',
                ),
                onUploadVideo: () => _openUploadSourceChooser(
                  activeModel,
                  forceMediaType: 'video',
                ),
                onImportGoogleDrive: () => _openRemoteImportDialog(
                  activeModel,
                  mode: 'gdrive',
                ),
                onSetAsCover: (item, slot) async {
                  try {
                    final field =
                        slot == 'back' ? 'cover_back_url' : 'cover_front_url';
                    await ref
                        .read(adminRepositoryProvider)
                        .updateModelProfile(activeId, {field: item.mediaUrl});
                    _invalidateAll(activeId);
                    _showSnack(
                      slot == 'back'
                          ? 'Updated hover back cover.'
                          : 'Updated front profile cover.',
                    );
                  } catch (e) {
                    _showSnack('Failed to update cover: $e', isError: true);
                  }
                },
                onBulkDeleteItems: (selectedItems) async {
                  final ok = await _confirmDelete(
                    'Delete ${selectedItems.length} Media Item(s)?',
                    'All ${selectedItems.length} selected files will be permanently removed from R2 and the database.',
                  );
                  if (!ok) return;
                  setState(() => _busy = true);
                  try {
                    final repo = ref.read(adminRepositoryProvider);
                    for (final item in selectedItems) {
                      await repo.deleteMediaItem(item);
                    }
                    _invalidateAll(activeId);
                    _showSnack('Deleted ${selectedItems.length} item(s).');
                  } catch (e) {
                    _showSnack('Bulk delete failed: $e', isError: true);
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
                onDeleteItem: (item) async {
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
                    _showSnack('Delete failed: $e', isError: true);
                  }
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AdminCreatorGridCard extends StatelessWidget {
  const _AdminCreatorGridCard({
    required this.model,
    required this.onUploadMedia,
    required this.onEdit,
    required this.onToggleFeatured,
    required this.onToggleActive,
    required this.onDelete,
  });

  final ModelEntity model;
  final VoidCallback onUploadMedia;
  final VoidCallback onEdit;
  final VoidCallback onToggleFeatured;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (model.coverFrontUrl.isNotEmpty)
                  Image.network(
                    model.coverFrontUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(
                        Icons.person_rounded,
                        size: 40,
                        color: Colors.white38,
                      ),
                    ),
                  )
                else
                  const Center(
                    child: Icon(
                      Icons.person_rounded,
                      size: 40,
                      color: Colors.white38,
                    ),
                  ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.85),
                        ],
                        stops: const [0.45, 1.0],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  right: 8,
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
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
                          text: '${model.blockedCountries.length} BLOCKED',
                          color: const Color(0xFFFCA5A5),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        model.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '@${model.handle} • ${model.mediaCount} media',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Upload Media',
                  onPressed: onUploadMedia,
                  icon: const Icon(
                    Icons.cloud_upload_outlined,
                    color: Color(0xFF00AEEF),
                    size: 19,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Edit Profile',
                  onPressed: onEdit,
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: Colors.white70,
                    size: 19,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: model.isFeatured ? 'Unfeature' : 'Spotlight',
                  onPressed: onToggleFeatured,
                  icon: Icon(
                    model.isFeatured
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: model.isFeatured
                        ? const Color(0xFFFF4D6D)
                        : Colors.white60,
                    size: 19,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: model.isActive ? 'Hide' : 'Publish',
                  onPressed: onToggleActive,
                  icon: Icon(
                    model.isActive
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    color: Colors.white70,
                    size: 19,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Delete',
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFFCA5A5),
                    size: 19,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UploadSourceOptionTile extends StatelessWidget {
  const _UploadSourceOptionTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white54,
              ),
            ],
          ),
        ),
      ),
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