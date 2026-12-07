import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../directory/data/model_repository.dart';

enum MediaType { photo, video }

class MediaItem {
  final String id;
  final String modelId;
  final MediaType mediaType;
  final String title;
  final String mediaUrl;
  final String thumbnailUrl;
  final double aspectRatio;
  final int sortOrder;
  final bool isPublished;

  const MediaItem({
    required this.id,
    required this.modelId,
    required this.mediaType,
    required this.title,
    required this.mediaUrl,
    required this.thumbnailUrl,
    required this.aspectRatio,
    required this.sortOrder,
    required this.isPublished,
  });

  factory MediaItem.fromMap(Map<String, dynamic> map) {
    final rawType = (map['media_type'] as String? ?? 'photo').toLowerCase();
    final parsedType =
        rawType == 'video' ? MediaType.video : MediaType.photo;

    final rawMediaUrl = (map['media_url'] as String? ?? '').trim();
    final rawThumbUrl = (map['thumbnail_url'] as String? ?? '').trim();

    return MediaItem(
      id: map['id']?.toString() ?? '',
      modelId: map['model_id']?.toString() ?? '',
      mediaType: parsedType,
      title: (map['title'] as String? ?? '').trim(),
      mediaUrl: rawMediaUrl,
      thumbnailUrl: rawThumbUrl.isNotEmpty ? rawThumbUrl : rawMediaUrl,
      aspectRatio: _parseAspectRatio(map['aspect_ratio'], parsedType),
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      isPublished: map['is_published'] as bool? ?? true,
    );
  }

  static double _parseAspectRatio(dynamic raw, MediaType type) {
    if (raw is num && raw > 0) {
      return raw.toDouble();
    }
    if (raw is String && raw.contains(':')) {
      final parts = raw.split(':');
      if (parts.length == 2) {
        final w = double.tryParse(parts[0].trim());
        final h = double.tryParse(parts[1].trim());
        if (w != null && h != null && h > 0) {
          return w / h;
        }
      }
    }
    return type == MediaType.video ? (9 / 16) : (4 / 5);
  }
}

class MediaRepository {
  final SupabaseClient _client;

  MediaRepository(this._client);

  /// Fetches all published media items for a creator filtered only by [mediaType],
  /// ignoring legacy categories (`lifestyle`, `tiktok`, `lingerie`, `all`, etc.).
  Future<List<MediaItem>> fetchMediaByModel({
    required String modelId,
    required MediaType mediaType,
  }) async {
    if (!ModelRepository.isValidModelId(modelId)) {
      throw const FormatException('Invalid creator identifier.');
    }

    final typeString = mediaType == MediaType.video ? 'video' : 'photo';

    final response = await _client
        .from('media_items')
        .select(
          'id, model_id, media_type, title, media_url, thumbnail_url, aspect_ratio, sort_order, is_published, created_at',
        )
        .eq('model_id', modelId)
        .eq('media_type', typeString)
        .eq('is_published', true)
        .order('sort_order', ascending: true)
        .order('created_at', ascending: false);

    return (response as List<dynamic>)
        .map((row) => MediaItem.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// Logs visitor telemetry (`photo_view`, `video_view`, `exclusive_click`)
  /// without attaching category labels.
  Future<void> logEvent({
    required String modelId,
    String? mediaId,
    String? category,
    required String eventType,
  }) async {
    if (!ModelRepository.isValidModelId(modelId)) return;

    try {
      await _client.from('analytics_events').insert({
        'model_id': modelId,
        if (mediaId != null && mediaId.isNotEmpty) 'media_id': mediaId,
        'event_type': eventType,
      });
    } catch (_) {
      // Telemetry failures should never disrupt media playback or gallery browsing.
    }
  }
}

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  return MediaRepository(Supabase.instance.client);
});

typedef MediaQueryParams = ({
  String modelId,
  String category,
  MediaType mediaType,
});

final mediaListProvider =
    FutureProvider.family<List<MediaItem>, MediaQueryParams>(
        (ref, params) async {
  return ref.watch(mediaRepositoryProvider).fetchMediaByModel(
        modelId: params.modelId,
        mediaType: params.mediaType,
      );
});