enum MediaType { photo, video }

class MediaItem {
  const MediaItem({
    required this.id,
    required this.modelId,
    required this.category,
    required this.mediaType,
    required this.title,
    required this.mediaUrl,
    required this.thumbnailUrl,
    required this.aspectRatio,
    this.sortOrder = 0,
    this.isPublished = true,
  });

  final String id;
  final String modelId;
  final String category;
  final MediaType mediaType;
  final String title;
  final String mediaUrl;
  final String thumbnailUrl;
  final double aspectRatio;
  final int sortOrder;
  final bool isPublished;

  String get caption => title;

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    final rawType = (json['media_type'] ?? 'photo').toString().toLowerCase();
    final parsedType =
        rawType == 'video' ? MediaType.video : MediaType.photo;

    final rawRatio = json['aspect_ratio'];
    double parsedRatio = parsedType == MediaType.video ? 9 / 16 : 3 / 4;
    if (rawRatio is num && rawRatio > 0) {
      parsedRatio = rawRatio.toDouble();
    } else if (rawRatio is String && rawRatio.contains(':')) {
      final parts = rawRatio.split(':');
      final w = double.tryParse(parts[0].trim());
      final h = parts.length > 1 ? double.tryParse(parts[1].trim()) : null;
      if (w != null && h != null && h > 0) {
        parsedRatio = w / h;
      }
    }

    final url = (json['media_url'] ?? '').toString();
    final thumb = (json['thumbnail_url'] ?? '').toString();

    return MediaItem(
      id: (json['id'] ?? '').toString(),
      modelId: (json['model_id'] ?? '').toString(),
      category: (json['category'] ?? 'lifestyle').toString().toLowerCase(),
      mediaType: parsedType,
      title: (json['caption'] ?? json['title'] ?? '').toString(),
      mediaUrl: url,
      thumbnailUrl: thumb.isNotEmpty ? thumb : (parsedType == MediaType.photo ? url : ''),
      aspectRatio: parsedRatio,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      isPublished: json['is_published'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'model_id': modelId,
      'category': category,
      'media_type': mediaType.name,
      'caption': title,
      'media_url': mediaUrl,
      'thumbnail_url': thumbnailUrl,
      'aspect_ratio': aspectRatio,
      'sort_order': sortOrder,
      'is_published': isPublished,
    };
  }
}

class AnalyticsEventRecord {
  const AnalyticsEventRecord({
    required this.modelId,
    this.mediaId,
    required this.category,
    required this.eventType,
    required this.timestamp,
  });

  final String modelId;
  final String? mediaId;
  final String category;
  final String eventType;
  final DateTime timestamp;
}