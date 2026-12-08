import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/utils/photo_format_normalizer.dart';
import '../../directory/domain/media_item.dart';
import '../../directory/domain/model_entity.dart';

final adminAuthProvider =
    NotifierProvider<AdminAuthNotifier, bool>(AdminAuthNotifier.new);

class AdminAuthNotifier extends Notifier<bool> {
  @override
  bool build() {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return false;

    final sub = client.auth.onAuthStateChange.listen((data) {
      state = data.session != null;
    });
    ref.onDispose(sub.cancel);
    return client.auth.currentSession != null;
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      throw const AuthException(
        'Supabase is not configured. Launch with --dart-define=SUPABASE_URL and --dart-define=SUPABASE_ANON_KEY.',
      );
    }

    final response = await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    if (response.session == null) {
      throw const AuthException('Unable to establish admin session.');
    }
    state = true;
  }

  Future<void> signOut() async {
    final client = SupabaseConfig.clientOrNull;
    if (client != null) {
      await client.auth.signOut();
    }
    state = false;
  }
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(SupabaseConfig.clientOrNull);
});

/// Polls active/online visitors every 10 seconds while the Admin view is open.
final activeVisitorsProvider =
    StreamProvider.autoDispose<List<ActiveVisitorSession>>((ref) async* {
  final repo = ref.watch(adminRepositoryProvider);
  yield await repo.fetchActiveVisitors();
  await for (final _ in Stream<void>.periodic(const Duration(seconds: 10))) {
    yield await repo.fetchActiveVisitors();
  }
});

typedef TopModelMetric = Map<String, dynamic>;

class ActiveVisitorSession {
  const ActiveVisitorSession({
    required this.sessionId,
    required this.currentPath,
    required this.pageLabel,
    required this.deviceType,
    required this.startedAt,
    required this.lastSeenAt,
    this.modelId,
  });

  final String sessionId;
  final String currentPath;
  final String pageLabel;
  final String deviceType;
  final DateTime startedAt;
  final DateTime lastSeenAt;
  final String? modelId;

  Duration get stayDuration {
    final end = lastSeenAt.isAfter(startedAt) ? lastSeenAt : DateTime.now().toUtc();
    final diff = end.difference(startedAt);
    return diff.isNegative ? Duration.zero : diff;
  }

  String get formattedDuration {
    final totalSecs = stayDuration.inSeconds;
    final hours = totalSecs ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;
    if (hours > 0) {
      return '${hours}h ${mins}m ${secs}s';
    }
    if (mins > 0) {
      return '${mins}m ${secs.toString().padLeft(2, '0')}s';
    }
    return '${secs}s';
  }

  factory ActiveVisitorSession.fromJson(Map<String, dynamic> json) {
    return ActiveVisitorSession(
      sessionId: json['session_id'] as String? ?? '',
      currentPath: json['current_path'] as String? ?? '/',
      pageLabel: json['page_label'] as String? ?? 'Home',
      deviceType: json['device_type'] as String? ?? 'web',
      modelId: json['model_id'] as String?,
      startedAt: DateTime.tryParse(json['started_at'] as String? ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      lastSeenAt:
          DateTime.tryParse(json['last_seen_at'] as String? ?? '')?.toUtc() ??
              DateTime.now().toUtc(),
    );
  }
}

class SeparatedMediaVault {
  const SeparatedMediaVault({
    required this.photos,
    required this.videos,
  });

  final List<MediaItem> photos;
  final List<MediaItem> videos;

  int get totalCount => photos.length + videos.length;
}

class AdminAnalyticsSummary {
  const AdminAnalyticsSummary({
    required this.totalModels,
    required this.totalMedia,
    required this.totalProfileViews,
    required this.totalOutboundClicks,
    required this.dailyActivity,
    required this.topModels,
  });

  final int totalModels;
  final int totalMedia;
  final int totalProfileViews;
  final int totalOutboundClicks;
  final Map<String, int> dailyActivity;
  final List<TopModelMetric> topModels;
}

class AdminRepository {
  AdminRepository(this._client);

  final SupabaseClient? _client;

  SupabaseClient get _requireClient {
    final client = _client;
    if (client == null) {
      throw const AuthException(
        'Supabase is not configured. Launch with --dart-define=SUPABASE_URL and --dart-define=SUPABASE_ANON_KEY.',
      );
    }
    return client;
  }

  static const String _modelsTable = 'models';
  static const String _mediaTable = 'media_items';
  static const String _analyticsTable = 'analytics_events';
  static const String _activeVisitorsTable = 'active_visitors';
  static const Duration _timeout = Duration(seconds: 20);

  Future<List<ModelEntity>> fetchAllAdminModels() async {
    final client = _client;
    if (client == null) return const [];

    final response = await client
        .from(_modelsTable)
        .select()
        .order('created_at', ascending: false)
        .timeout(_timeout);

    return (response as List<dynamic>)
        .map((row) => ModelEntity.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<List<MediaItem>> fetchAdminMediaForModel(String modelId) async {
    final client = _client;
    if (client == null) return const [];

    final response = await client
        .from(_mediaTable)
        .select()
        .eq('model_id', modelId)
        .order('sort_order', ascending: true)
        .order('created_at', ascending: false)
        .timeout(_timeout);

    return (response as List<dynamic>)
        .map((row) => MediaItem.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Returns Media Vault items separated into Photos and Videos.
  Future<SeparatedMediaVault> fetchSeparatedMediaForModel(String modelId) async {
    final all = await fetchAdminMediaForModel(modelId);
    final photos = <MediaItem>[];
    final videos = <MediaItem>[];

    for (final item in all) {
      if (item.mediaType == MediaType.video) {
        videos.add(item);
      } else {
        photos.add(item);
      }
    }

    return SeparatedMediaVault(photos: photos, videos: videos);
  }

  /// Fetches visitors active within the last 90 seconds (excluding /only-admin).
  Future<List<ActiveVisitorSession>> fetchActiveVisitors({
    Duration activeWindow = const Duration(seconds: 90),
  }) async {
    final client = _client;
    if (client == null) return const [];

    final cutoff = DateTime.now().toUtc().subtract(activeWindow);

    try {
      final response = await client
          .from(_activeVisitorsTable)
          .select()
          .gte('last_seen_at', cutoff.toIso8601String())
          .order('last_seen_at', ascending: false)
          .timeout(_timeout);

      return (response as List<dynamic>)
          .map((row) =>
              ActiveVisitorSession.fromJson(row as Map<String, dynamic>))
          .where((s) => !s.currentPath.startsWith('/only-admin'))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<String> uploadCoverImage({
    required String modelId,
    required Uint8List bytes,
    required String slot,
    String extension = 'jpg',
  }) async {
    final normalized = await PhotoFormatNormalizer.normalize(
      bytes: bytes,
      fileName: '$slot.${_normalizeExtension(extension, fallback: 'jpg')}',
    );
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final storageKey =
        'covers/$modelId/${slot}_$timestamp.${normalized.extension}';

    return _uploadBytesToR2(
      storageKey: storageKey,
      bytes: normalized.bytes,
      contentType: _mimeFromExt(normalized.extension, mediaType: 'photo'),
    );
  }

  Future<String> uploadMediaFile({
    required String modelId,
    required Uint8List bytes,
    required String fileName,
    String? mediaType,
  }) async {
    final isVideo = mediaType == 'video';
    final normalized = isVideo
        ? null
        : await PhotoFormatNormalizer.normalize(
            bytes: bytes,
            fileName: fileName,
          );

    final effectiveBytes = normalized?.bytes ?? bytes;
    final effectiveName = normalized?.fileName ?? fileName;
    final defaultExt = isVideo ? 'mp4' : 'jpg';
    final ext = _extractExtension(effectiveName, fallback: defaultExt);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final safeBase = _sanitizeBaseName(effectiveName);
    final folder = isVideo ? 'videos' : 'photos';
    final storageKey = 'media/$modelId/$folder/${timestamp}_$safeBase.$ext';

    return _uploadBytesToR2(
      storageKey: storageKey,
      bytes: effectiveBytes,
      contentType: _mimeFromExt(ext, mediaType: mediaType),
    );
  }

  Future<String> _uploadBytesToR2({
    required String storageKey,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (SupabaseConfig.r2UploadSecret.isEmpty) {
      throw Exception(
        'Missing R2_UPLOAD_SECRET. Pass --dart-define-from-file=env.local.json.',
      );
    }

    final uri = Uri.parse('${SupabaseConfig.r2ApiBaseUrl}/api/r2/upload');
    final response = await http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer ${SupabaseConfig.r2UploadSecret}',
            'Content-Type': contentType,
            'X-Storage-Key': storageKey,
          },
          body: bytes,
        )
        .timeout(const Duration(minutes: 3));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'R2 upload failed (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final publicUrl = decoded['publicUrl'] as String?;
    if (publicUrl == null || publicUrl.isEmpty) {
      throw Exception('R2 upload succeeded without returning publicUrl.');
    }
    return publicUrl;
  }

  Future<void> _deleteKeysFromR2(List<String> keys) async {
    if (keys.isEmpty || SupabaseConfig.r2UploadSecret.isEmpty) return;

    final uri = Uri.parse('${SupabaseConfig.r2ApiBaseUrl}/api/r2/delete');
    await http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer ${SupabaseConfig.r2UploadSecret}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'keys': keys}),
        )
        .timeout(_timeout);
  }

  Future<ModelEntity> createModelProfile({
    required String displayName,
    required String handle,
    required String bio,
    required List<String> categories,
    String? exclusiveUrl,
    String? coverFrontUrl,
    String? coverBackUrl,
    bool isFeatured = false,
  }) async {
    final client = _requireClient;
    final normalizedHandle = handle
        .trim()
        .toLowerCase()
        .replaceAll('@', '')
        .replaceAll(RegExp(r'[^a-z0-9._-]'), '');

    final payload = {
      'display_name': displayName.trim(),
      'handle': normalizedHandle,
      'bio': bio.trim(),
      'categories': categories,
      'exclusive_url':
          (exclusiveUrl != null && exclusiveUrl.trim().isNotEmpty)
              ? exclusiveUrl.trim()
              : null,
      'cover_front_url': coverFrontUrl,
      'cover_back_url': coverBackUrl,
      'is_featured': isFeatured,
      'is_active': true,
    };

    final inserted = await client
        .from(_modelsTable)
        .insert(payload)
        .select()
        .single()
        .timeout(_timeout);

    return ModelEntity.fromJson(inserted);
  }

  Future<ModelEntity> updateModelProfile(
    String modelId,
    Map<String, dynamic> updates,
  ) async {
    final client = _requireClient;
    final updated = await client
        .from(_modelsTable)
        .update({
          ...updates,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', modelId)
        .select()
        .single()
        .timeout(_timeout);

    return ModelEntity.fromJson(updated);
  }

  Future<void> deleteModelProfile(String modelId) async {
    final client = _requireClient;

    final row = await client
        .from(_modelsTable)
        .select()
        .eq('id', modelId)
        .maybeSingle()
        .timeout(_timeout);

    final mediaItems = await fetchAdminMediaForModel(modelId);
    final keysToDelete = <String>{
      for (final m in mediaItems) ...[
        ?_extractR2Key(m.mediaUrl),
        ?_extractR2Key(m.thumbnailUrl),
      ],
    };

    if (row != null) {
      final model = ModelEntity.fromJson(row);
      final frontKey = _extractR2Key(model.coverFrontUrl);
      final backKey = _extractR2Key(model.coverBackUrl);
      if (frontKey != null) keysToDelete.add(frontKey);
      if (backKey != null) keysToDelete.add(backKey);
    }

    await _deleteKeysFromR2(keysToDelete.toList());
    await client.from(_modelsTable).delete().eq('id', modelId).timeout(_timeout);
  }

  Future<MediaItem> addMediaItem({
    required String modelId,
    required String mediaUrl,
    required String mediaType,
    String? thumbnailUrl,
    String? caption,
    String? category,
    String aspectRatio = '9:16',
  }) async {
    final client = _requireClient;
    final inserted = await client
        .from(_mediaTable)
        .insert({
          'model_id': modelId,
          'media_url': mediaUrl,
          'thumbnail_url':
              thumbnailUrl ?? (mediaType == 'photo' ? mediaUrl : null),
          'media_type': mediaType,
          if (category != null && category.isNotEmpty)
            'category': category.toLowerCase(),
          'caption': caption?.trim(),
          'aspect_ratio': aspectRatio,
          'is_published': true,
        })
        .select()
        .single()
        .timeout(_timeout);

    return MediaItem.fromJson(inserted);
  }

  Future<void> deleteMediaItem(MediaItem item) async {
    final client = _requireClient;
    await client.from(_mediaTable).delete().eq('id', item.id).timeout(_timeout);

    final keysToRemove = <String>{
      ?_extractR2Key(item.mediaUrl),
      ?_extractR2Key(item.thumbnailUrl),
    }.toList();

    await _deleteKeysFromR2(keysToRemove);
  }

  Future<AdminAnalyticsSummary> fetchAnalyticsSummary() async {
    final models = await fetchAllAdminModels();
    final totalMedia = models.fold<int>(0, (sum, m) => sum + m.mediaCount);

    final Map<String, int> dailyActivity = {};
    for (var i = 6; i >= 0; i--) {
      final day = DateTime.now().toUtc().subtract(Duration(days: i));
      final key = day.toIso8601String().substring(0, 10);
      dailyActivity[key] = 0;
    }

    final client = _client;
    if (client == null) {
      return AdminAnalyticsSummary(
        totalModels: 0,
        totalMedia: 0,
        totalProfileViews: 0,
        totalOutboundClicks: 0,
        dailyActivity: dailyActivity,
        topModels: const [],
      );
    }

    final since = DateTime.now().toUtc().subtract(const Duration(days: 7));
    final eventsResponse = await client
        .from(_analyticsTable)
        .select('event_type, model_id, created_at')
        .gte('created_at', since.toIso8601String())
        .timeout(_timeout);

    final events = (eventsResponse as List<dynamic>)
        .map((e) => e as Map<String, dynamic>)
        .toList();

    int profileViews = 0;
    int outboundClicks = 0;
    final Map<String, int> modelEventCounts = {};

    for (final ev in events) {
      final type = ev['event_type'] as String? ?? '';
      if (type == 'profile_view' ||
          type == 'photo_view' ||
          type == 'video_view') {
        profileViews++;
      }
      if (type == 'outbound_click' || type == 'onlyfans_click') {
        outboundClicks++;
      }

      final createdAt = ev['created_at'] as String?;
      if (createdAt != null && createdAt.length >= 10) {
        final dayKey = createdAt.substring(0, 10);
        if (dailyActivity.containsKey(dayKey)) {
          dailyActivity[dayKey] = (dailyActivity[dayKey] ?? 0) + 1;
        }
      }

      final mId = ev['model_id'] as String?;
      if (mId != null) {
        modelEventCounts[mId] = (modelEventCounts[mId] ?? 0) + 1;
      }
    }

    final topModels = models.map((m) {
      return <String, dynamic>{
        'id': m.id,
        'display_name': m.displayName,
        'handle': m.handle,
        'events': modelEventCounts[m.id] ?? 0,
        'media_count': m.mediaCount,
      };
    }).toList()
      ..sort((a, b) => (b['events'] as int).compareTo(a['events'] as int));

    return AdminAnalyticsSummary(
      totalModels: models.length,
      totalMedia: totalMedia,
      totalProfileViews: profileViews,
      totalOutboundClicks: outboundClicks,
      dailyActivity: dailyActivity,
      topModels: topModels.take(5).toList(),
    );
  }

  String _normalizeExtension(String rawExt, {required String fallback}) {
    final cleaned =
        rawExt.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return cleaned.isNotEmpty ? cleaned : fallback;
  }

  String _extractExtension(String fileName, {required String fallback}) {
    final dotIdx = fileName.lastIndexOf('.');
    if (dotIdx == -1 || dotIdx == fileName.length - 1) return fallback;
    return _normalizeExtension(fileName.substring(dotIdx + 1), fallback: fallback);
  }

  String _sanitizeBaseName(String fileName) {
    final dotIdx = fileName.lastIndexOf('.');
    final rawBase = dotIdx > 0 ? fileName.substring(0, dotIdx) : fileName;
    final sanitized = rawBase
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    return sanitized.isNotEmpty ? sanitized : 'media';
  }

  String _mimeFromExt(String ext, {String? mediaType}) {
    const mimeTypes = <String, String>{
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'jfif': 'image/jpeg',
      'pjpeg': 'image/jpeg',
      'pjp': 'image/jpeg',
      'png': 'image/png',
      'apng': 'image/apng',
      'webp': 'image/webp',
      'gif': 'image/gif',
      'avif': 'image/avif',
      'svg': 'image/svg+xml',
      'ico': 'image/x-icon',
      'bmp': 'image/bmp',
      'dib': 'image/bmp',
      'heic': 'image/heic',
      'heif': 'image/heif',
      'heics': 'image/heic-sequence',
      'heifs': 'image/heif-sequence',
      'tif': 'image/tiff',
      'tiff': 'image/tiff',
      'tga': 'image/x-tga',
      'psd': 'image/vnd.adobe.photoshop',
      'raw': 'image/x-raw',
      'dng': 'image/x-adobe-dng',
      'cr2': 'image/x-canon-cr2',
      'cr3': 'image/x-canon-cr3',
      'nef': 'image/x-nikon-nef',
      'arw': 'image/x-sony-arw',
      'orf': 'image/x-olympus-orf',
      'rw2': 'image/x-panasonic-rw2',
      'raf': 'image/x-fuji-raf',
      'mp4': 'video/mp4',
      'm4v': 'video/x-m4v',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
      'mkv': 'video/x-matroska',
      'avi': 'video/x-msvideo',
      'wmv': 'video/x-ms-wmv',
      'flv': 'video/x-flv',
      '3gp': 'video/3gpp',
      '3g2': 'video/3gpp2',
      'ogv': 'video/ogg',
      'ogg': 'video/ogg',
      'mpeg': 'video/mpeg',
      'mpg': 'video/mpeg',
      'ts': 'video/mp2t',
      'm2ts': 'video/mp2t',
      'mts': 'video/mp2t',
      'vob': 'video/dvd',
    };

    final clean = ext.toLowerCase().trim();
    if (mimeTypes.containsKey(clean)) {
      return mimeTypes[clean]!;
    }
    if (mediaType == 'video' && clean.isNotEmpty) {
      return 'video/$clean';
    }
    if (mediaType == 'photo' && clean.isNotEmpty) {
      return 'image/$clean';
    }
    return 'application/octet-stream';
  }

  String? _extractR2Key(String? publicUrl) {
    if (publicUrl == null || publicUrl.isEmpty) return null;
    final base = SupabaseConfig.r2PublicBaseUrl.replaceAll(RegExp(r'/+$'), '');
    if (!publicUrl.startsWith('$base/')) return null;

    var rawPath = publicUrl.substring(base.length + 1);
    final queryIdx = rawPath.indexOf('?');
    if (queryIdx != -1) {
      rawPath = rawPath.substring(0, queryIdx);
    }
    try {
      return Uri.decodeComponent(rawPath);
    } catch (_) {
      return rawPath;
    }
  }
}