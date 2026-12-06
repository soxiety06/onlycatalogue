import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../directory/data/model_repository.dart';
enum MediaType { photo, video }

class MediaItem {
  final String id;
  final String modelId;
  final String category;
  final MediaType mediaType;
  final String title;
  final String mediaUrl;
  final String thumbnailUrl;
  final double aspectRatio;
  final int sortOrder;

  const MediaItem({
    required this.id,
    required this.modelId,
    required this.category,
    required this.mediaType,
    required this.title,
    required this.mediaUrl,
    required this.thumbnailUrl,
    required this.aspectRatio,
    required this.sortOrder,
  });
}

class AnalyticsEventRecord {
  final String modelId;
  final String? mediaId;
  final String category;
  final String eventType; // 'photo_view', 'video_view', 'onlyfans_click'
  final DateTime timestamp;

  const AnalyticsEventRecord({
    required this.modelId,
    this.mediaId,
    required this.category,
    required this.eventType,
    required this.timestamp,
  });
}

class MediaRepository {
  static const Duration _requestTimeout = Duration(seconds: 10);
  final List<AnalyticsEventRecord> _sessionEvents = [];

  List<AnalyticsEventRecord> get sessionEvents =>
      List.unmodifiable(_sessionEvents);

  /// Fire-and-forget telemetry logger (queues locally now and inserts into
  /// Supabase `analytics_events` once live keys are wired).
  Future<void> logEvent({
    required String modelId,
    String? mediaId,
    required String category,
    required String eventType,
  }) async {
    try {
      if (!ModelRepository.isValidModelId(modelId)) return;
      final record = AnalyticsEventRecord(
        modelId: modelId,
        mediaId: mediaId,
        category: category.toLowerCase(),
        eventType: eventType,
        timestamp: DateTime.now().toUtc(),
      );
      _sessionEvents.add(record);
      debugPrint(
        '[Telemetry] ${record.eventType} | model=${record.modelId} '
        '| category=${record.category} | media=${record.mediaId ?? '-'}',
      );
    } catch (_) {
      // Telemetry must never interrupt user playback or navigation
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

    try {
      return await Future<List<MediaItem>>.delayed(
        const Duration(milliseconds: 180),
        () {
          if (mediaType == MediaType.photo) {
            return List.generate(
              6,
              (i) => MediaItem(
                id: 'photo-$modelId-$category-${i + 1}',
                modelId: modelId,
                category: category,
                mediaType: MediaType.photo,
                title: 'Set Preview #${i + 1}',
                mediaUrl: '',
                thumbnailUrl: '',
                aspectRatio: 3 / 4,
                sortOrder: i,
              ),
            );
          } else {
            // Mix of 9:16 vertical clips (default) and 16:9 widescreen
            return List.generate(
              5,
              (i) => MediaItem(
                id: 'video-$modelId-$category-${i + 1}',
                modelId: modelId,
                category: category,
                mediaType: MediaType.video,
                title: 'Clip #${i + 1}',
                // Public sample MP4 stream for testing muted autoplay
                mediaUrl: 'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
                thumbnailUrl: '',
                aspectRatio: i == 3 ? 16 / 9 : 9 / 16,
                sortOrder: i,
              ),
            );
          }
        },
      ).timeout(_requestTimeout);
    } on TimeoutException catch (e) {
      throw RepositoryException('Media load timed out. Please retry.', e);
    } catch (e) {
      throw RepositoryException('Unable to load media gallery.', e);
    }
  }
}

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  return MediaRepository();
});

typedef MediaQueryArgs = ({
  String modelId,
  String category,
  MediaType mediaType,
});

final mediaListProvider =
    FutureProvider.family<List<MediaItem>, MediaQueryArgs>((ref, args) async {
      final repo = ref.read(mediaRepositoryProvider);
      return await repo.fetchMedia(
        modelId: args.modelId,
        category: args.category,
        mediaType: args.mediaType,
      );
    });
