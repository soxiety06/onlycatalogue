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
  static const String _analyticsTable = 'analytics_events';
  static const Duration _requestTimeout = Duration(seconds: 10);
  static const int _maxSessionEvents = 200;

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final List<AnalyticsEventRecord> _sessionEvents = [];

  List<AnalyticsEventRecord> get sessionEvents =>
      List.unmodifiable(_sessionEvents);

  Future<String?> _resolveModelUuid(String modelIdOrSlug) async {
    final trimmed = modelIdOrSlug.trim();
    if (_uuidPattern.hasMatch(trimmed)) return trimmed;

    final client = _client;
    if (client == null) return null;

    final row = await client
        .from('models')
        .select('id')
        .eq('handle', trimmed.toLowerCase())
        .maybeSingle()
        .timeout(_requestTimeout);

    return row?['id']?.toString();
  }

  Future<void> logEvent({
    required String modelId,
    String? mediaId,
    required String category,
    required String eventType,
  }) async {
    try {
      if (!ModelRepository.isValidModelId(modelId)) return;
      final normalizedCat = category.toLowerCase();

      if (_sessionEvents.length >= _maxSessionEvents) {
        _sessionEvents.removeAt(0);
      }
      _sessionEvents.add(
        AnalyticsEventRecord(
          modelId: modelId,
          mediaId: mediaId,
          category: normalizedCat,
          eventType: eventType,
          timestamp: DateTime.now().toUtc(),
        ),
      );

      final client = _client;
      if (client == null) return;

      final resolvedModelId = await _resolveModelUuid(modelId);
      if (resolvedModelId == null) return;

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
    if (!ModelRepository.isValidModelId(modelId) ||
        !ModelRepository.isValidCategory(category)) {
      throw const RepositoryException('Invalid media request parameters.');
    }

    final client = _client;
    if (client == null) return const [];

    try {
      final resolvedModelId = await _resolveModelUuid(modelId);
      if (resolvedModelId == null) return const [];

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
    if (!ModelRepository.isValidModelId(modelId)) {
      throw const RepositoryException('Invalid model identifier.');
    }

    final client = _client;
    if (client == null) return const [];

    try {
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
    } on TimeoutException catch (e) {
      throw RepositoryException('Media load timed out. Please retry.', e);
    } catch (e) {
      throw RepositoryException('Unable to load creator media.', e);
    }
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
  return ref.watch(mediaRepositoryProvider).fetchMedia(
        modelId: args.modelId,
        category: args.category,
        mediaType: args.mediaType,
      );
});