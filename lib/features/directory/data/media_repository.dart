import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../directory/data/model_repository.dart';
import '../../directory/domain/media_item.dart';

export '../../directory/domain/media_item.dart'
    show AnalyticsEventRecord, MediaItem, MediaType;

class MediaRepository {
  MediaRepository(this._client);

  final SupabaseClient? _client;

  static const String _table = 'media_items';
  static const String _modelsTable = 'models';
  static const String _analyticsTable = 'analytics_events';
  static const Duration _requestTimeout = Duration(seconds: 10);

  final List<AnalyticsEventRecord> _sessionEvents = [];
  final Map<String, String> _slugToUuidCache = {};

  List<AnalyticsEventRecord> get sessionEvents =>
      List.unmodifiable(_sessionEvents);

  Future<String?> _resolveModelUuid(String idOrSlug) async {
    final trimmed = idOrSlug.trim();
    if (trimmed.isEmpty) return null;
    if (ModelRepository.isUuid(trimmed)) return trimmed;

    final cleanHandle =
        (trimmed.startsWith('@') ? trimmed.substring(1) : trimmed)
            .toLowerCase();
    if (cleanHandle.isEmpty) return null;

    final cached = _slugToUuidCache[cleanHandle];
    if (cached != null) return cached;

    final client = _client;
    if (client == null) return null;

    final row = await client
        .from(_modelsTable)
        .select('id')
        .eq('is_active', true)
        .ilike('handle', cleanHandle)
        .maybeSingle()
        .timeout(_requestTimeout);

    final uuid = row?['id']?.toString().trim();
    if (uuid != null && uuid.isNotEmpty) {
      _slugToUuidCache[cleanHandle] = uuid;
      return uuid;
    }
    return null;
  }

  Future<void> logEvent({
    required String modelId,
    String? mediaId,
    required String category,
    required String eventType,
  }) async {
    try {
      if (!ModelRepository.isValidModelId(modelId)) return;
      final resolvedModelId = await _resolveModelUuid(modelId);
      if (resolvedModelId == null) return;

      final normalizedCat = category.toLowerCase();
      _sessionEvents.add(
        AnalyticsEventRecord(
          modelId: resolvedModelId,
          mediaId: mediaId,
          category: normalizedCat,
          eventType: eventType,
          timestamp: DateTime.now().toUtc(),
        ),
      );

      final client = _client;
      if (client == null) return;

      await client.from(_analyticsTable).insert({
        'model_id': resolvedModelId,
        if (mediaId != null && mediaId.isNotEmpty) 'media_id': mediaId,
        'event_type': eventType,
        'metadata': {'category': normalizedCat},
      });
    } catch (e) {
      debugPrint('[Telemetry] skipped: $e');
    }
  }

  Future<List<MediaItem>> fetchMedia({
    required String modelId,
    required String category,
    required MediaType mediaType,
  }) async {
    if (!ModelRepository.isValidModelId(modelId)) {
      throw const RepositoryException('Invalid media request parameters.');
    }

    final client = _client;
    if (client == null) return const [];

    try {
      final resolvedModelId = await _resolveModelUuid(modelId);
      if (resolvedModelId == null) {
        return const [];
      }

      var query = client
          .from(_table)
          .select()
          .eq('model_id', resolvedModelId)
          .eq('media_type', mediaType.name)
          .eq('is_published', true);

      if (category.isNotEmpty && category.toLowerCase() != 'all') {
        query = query.eq('category', category.toLowerCase());
      }

      final response = await query
          .order('sort_order', ascending: true)
          .order('created_at', ascending: false)
          .timeout(_requestTimeout);

      return (response as List<dynamic>)
          .map((row) => MediaItem.fromJson(row as Map<String, dynamic>))
          .toList();
    } on TimeoutException catch (e) {
      throw RepositoryException('Media load timed out. Please retry.', e);
    } catch (e) {
      throw RepositoryException('Unable to load media gallery.', e);
    }
  }

  Future<List<MediaItem>> fetchMediaByModel(
    String modelId, {
    String? mediaType,
  }) async {
    final client = _client;
    if (client == null) return const [];

    final resolvedModelId = await _resolveModelUuid(modelId);
    if (resolvedModelId == null) return const [];

    var query = client
        .from(_table)
        .select()
        .eq('model_id', resolvedModelId)
        .eq('is_published', true);

    if (mediaType != null && mediaType.isNotEmpty) {
      query = query.eq('media_type', mediaType.toLowerCase());
    }

    final response = await query
        .order('sort_order', ascending: true)
        .order('created_at', ascending: false)
        .timeout(_requestTimeout);

    return (response as List<dynamic>)
        .map((row) => MediaItem.fromJson(row as Map<String, dynamic>))
        .toList();
  }
}

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  return MediaRepository(SupabaseConfig.clientOrNull);
});

final modelMediaProvider =
    FutureProvider.family<List<MediaItem>, String>((ref, modelId) async {
  return ref.watch(mediaRepositoryProvider).fetchMediaByModel(modelId);
});

typedef MediaQueryArgs = ({
  String modelId,
  String category,
  MediaType mediaType,
});

final mediaListProvider =
    FutureProvider.family<List<MediaItem>, MediaQueryArgs>((ref, args) async {
  final repo = ref.read(mediaRepositoryProvider);
  return repo.fetchMedia(
    modelId: args.modelId,
    category: args.category,
    mediaType: args.mediaType,
  );
});