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
    this.title = '',
    required this.mediaUrl,
    required this.thumbnailUrl,
    this.aspectRatio = 3 / 4,
    this.sortOrder = 0,
  });

  factory MediaItem.fromMap(Map<String, dynamic> map) {
    final rawType = (map['media_type'] as String?)?.toLowerCase() ?? 'photo';
    final rawAspect =
        (map['aspect_ratio'] as num?)?.toDouble() ??
        (rawType == 'video' ? 9 / 16 : 3 / 4);

    return MediaItem(
      id: map['id'] as String,
      modelId: map['model_id'] as String,
      category: (map['category'] as String?)?.toLowerCase() ?? 'lifestyle',
      mediaType: rawType == 'video' ? MediaType.video : MediaType.photo,
      title: (map['title'] as String?) ?? '',
      mediaUrl: (map['media_url'] as String?) ?? '',
      thumbnailUrl:
          (map['thumbnail_url'] as String?) ??
          (map['media_url'] as String?) ??
          '',
      aspectRatio: rawAspect > 0 ? rawAspect : 3 / 4,
      sortOrder: (map['sort_order'] as int?) ?? 0,
    );
  }
}
