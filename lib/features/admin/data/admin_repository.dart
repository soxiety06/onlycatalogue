import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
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

typedef TopModelMetric = Map<String, dynamic>;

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
  static const String _coversBucket = 'model-covers';
  static const String _mediaBucket = 'model-media';
  static const Duration _timeout = Duration(seconds: 15);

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

  Future<String> uploadCoverImage({
    required String modelId,
    required Uint8List bytes,
    required String slot,
    String extension = 'jpg',
  }) async {
    final client = _requireClient;
    final cleanExt = extension.toLowerCase().replaceAll('.', '');
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final storagePath = '$modelId/${slot}_$timestamp.$cleanExt';

    await client.storage.from(_coversBucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(
            contentType: _mimeFromExt(cleanExt),
            upsert: true,
          ),
        );

    return client.storage.from(_coversBucket).getPublicUrl(storagePath);
  }

  Future<String> uploadMediaFile({
    required String modelId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final client = _requireClient;
    final dotIdx = fileName.lastIndexOf('.');
    final ext =
        dotIdx != -1 ? fileName.substring(dotIdx + 1).toLowerCase() : 'jpg';
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final storagePath = '$modelId/${timestamp}_$safeName';

    await client.storage.from(_mediaBucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(
            contentType: _mimeFromExt(ext),
            upsert: false,
          ),
        );

    return client.storage.from(_mediaBucket).getPublicUrl(storagePath);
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
    final mediaPaths = <String>{
      for (final m in mediaItems) ...[
        ?_extractBucketPath(m.mediaUrl, _mediaBucket),
        ?_extractBucketPath(m.thumbnailUrl, _mediaBucket),
      ],
    }.toList();
    if (mediaPaths.isNotEmpty) {
      await client.storage.from(_mediaBucket).remove(mediaPaths);
    }

    if (row != null) {
      final model = ModelEntity.fromJson(row);
      final coverPaths = <String>{
        ?_extractBucketPath(model.coverFrontUrl, _coversBucket),
        ?_extractBucketPath(model.coverBackUrl, _coversBucket),
      }.toList();
      if (coverPaths.isNotEmpty) {
        await client.storage.from(_coversBucket).remove(coverPaths);
      }
    }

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

    final pathsToRemove = <String>{
      ?_extractBucketPath(item.mediaUrl, _mediaBucket),
      ?_extractBucketPath(item.thumbnailUrl, _mediaBucket),
    }.toList();

    if (pathsToRemove.isNotEmpty) {
      await client.storage.from(_mediaBucket).remove(pathsToRemove);
    }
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

  String _mimeFromExt(String ext) {
    switch (ext.toLowerCase()) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      default:
        return 'image/jpeg';
    }
  }

  String? _extractBucketPath(String? publicUrl, String bucketName) {
    if (publicUrl == null || publicUrl.isEmpty) return null;
    final marker = '/object/public/$bucketName/';
    final idx = publicUrl.indexOf(marker);
    if (idx == -1) return null;
    var rawPath = publicUrl.substring(idx + marker.length);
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