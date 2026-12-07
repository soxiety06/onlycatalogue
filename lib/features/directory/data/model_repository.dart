import 'dart:math';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../domain/model_entity.dart';

class RepositoryException implements Exception {
  const RepositoryException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

final modelRepositoryProvider = Provider<ModelRepository>((ref) {
  return ModelRepository(SupabaseConfig.clientOrNull);
});

final modelsListProvider = FutureProvider<List<ModelEntity>>((ref) async {
  return ref.watch(modelRepositoryProvider).fetchAllModels();
});

final modelsStreamProvider = FutureProvider<List<ModelEntity>>((ref) async {
  return ref.watch(modelsListProvider.future);
});

final spotlightModelsProvider = FutureProvider<List<ModelEntity>>((ref) async {
  return ref.watch(modelRepositoryProvider).fetchSpotlightModels();
});

final modelBySlugProvider =
    FutureProvider.family<ModelEntity?, String>((ref, slugOrId) async {
  return ref.watch(modelRepositoryProvider).fetchModelByIdOrSlug(slugOrId);
});

final modelByIdProvider =
    FutureProvider.family<ModelEntity?, String>((ref, idOrSlug) async {
  return ref.watch(modelRepositoryProvider).fetchModelByIdOrSlug(idOrSlug);
});

class ModelRepository {
  ModelRepository(this._client);

  final SupabaseClient? _client;

  static const String _table = 'models';
  static const String _analyticsTable = 'analytics_events';
  static const Duration _requestTimeout = Duration(seconds: 12);

  static final String _sessionToken =
      '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-${Random().nextInt(999999).toRadixString(36)}';

  // Excludes exclusive_url from public queries so crawlers cannot scrape links
  static const String _publicColumns =
      'id, display_name, handle, bio, categories, blocked_countries, '
      'cover_front_url, cover_back_url, social_links, category_covers, '
      'category_hovers, media_count, rating_avg, rating_count, view_count, '
      'is_featured, is_active, created_at, updated_at';

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static final RegExp _slugPattern = RegExp(r'^@?[a-zA-Z0-9._-]{1,64}$');

  static bool isUuid(String value) => _uuidPattern.hasMatch(value.trim());

  static bool isValidModelId(String value) {
    final trimmed = value.trim();
    return _uuidPattern.hasMatch(trimmed) || _slugPattern.hasMatch(trimmed);
  }

  static String sanitizeQuery(String raw) {
    return raw
        .replaceAll(RegExp(r'[%_\\(),]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Uri? parseSafeHttpsUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  static String detectDeviceType() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.android:
        return 'Mobile';
      default:
        return 'Desktop';
    }
  }

  Future<List<ModelEntity>> fetchAllModels({
    String? searchQuery,
  }) async {
    final client = _client;
    if (client == null) {
      throw const RepositoryException(
        'Backend configuration missing. Rebuild with --dart-define-from-file=env.local.json.',
      );
    }

    var query = client.from(_table).select(_publicColumns).eq('is_active', true);

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final term = sanitizeQuery(searchQuery);
      if (term.isNotEmpty) {
        query = query.or(
          'display_name.ilike.%$term%,handle.ilike.%$term%,bio.ilike.%$term%',
        );
      }
    }

    final response = await query
        .order('is_featured', ascending: false)
        .order('created_at', ascending: false)
        .timeout(_requestTimeout);

    return (response as List<dynamic>)
        .map((row) => ModelEntity.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<List<ModelEntity>> fetchSpotlightModels({int limit = 5}) async {
    final client = _client;
    if (client == null) return const [];

    final response = await client
        .from(_table)
        .select(_publicColumns)
        .eq('is_active', true)
        .eq('is_featured', true)
        .order('updated_at', ascending: false)
        .limit(limit)
        .timeout(_requestTimeout);

    return (response as List<dynamic>)
        .map((row) => ModelEntity.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<ModelEntity?> fetchModelByIdOrSlug(String idOrSlug) async {
    final client = _client;
    if (client == null) {
      throw const RepositoryException(
        'Backend configuration missing. Rebuild with --dart-define-from-file=env.local.json.',
      );
    }

    final trimmed = idOrSlug.trim();
    if (trimmed.isEmpty) return null;

    final baseQuery =
        client.from(_table).select(_publicColumns).eq('is_active', true);

    if (isUuid(trimmed)) {
      final response =
          await baseQuery.eq('id', trimmed).maybeSingle().timeout(_requestTimeout);
      return response == null ? null : ModelEntity.fromJson(response);
    }

    final cleanHandle =
        trimmed.startsWith('@') ? trimmed.substring(1) : trimmed;
    final response = await baseQuery
        .ilike('handle', cleanHandle)
        .maybeSingle()
        .timeout(_requestTimeout);

    return response == null ? null : ModelEntity.fromJson(response);
  }

  /// Resolves a creator slug (`katyasun`) or UUID to the canonical UUID (`models.id`).
  Future<String?> resolveModelUuid(String idOrSlug) async {
    final trimmed = idOrSlug.trim();
    if (trimmed.isEmpty) return null;
    if (isUuid(trimmed)) return trimmed;

    final model = await fetchModelByIdOrSlug(trimmed);
    return model?.id;
  }

  Future<void> logAnalyticsEvent({
    required String eventType,
    String? modelId,
    String? mediaId,
    Map<String, dynamic>? metadata,
  }) async {
    final client = _client;
    if (client == null) return;

    final resolvedModelId =
        modelId == null ? null : await resolveModelUuid(modelId);

    final enrichedMetadata = <String, dynamic>{
      'device': detectDeviceType(),
      'session_id': _sessionToken,
      ...?metadata,
    };

    try {
      await client.from(_analyticsTable).insert({
        'event_type': eventType,
        'model_id': resolvedModelId,
        'media_id': mediaId,
        'metadata': enrichedMetadata,
      });
    } catch (_) {}
  }
}