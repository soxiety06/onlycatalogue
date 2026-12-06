class ModelEntity {
  final String id;
  final String name;
  final String slug;
  final String bio;
  final String coverImageUrl;
  final String hoverImageUrl;
  final String onlyfansUrl;
  final Map<String, String> socialLinks;
  final Map<String, String> categoryCoverUrls;
  final Map<String, String> categoryHoverUrls;
  final bool isModelOfTheWeek;
  final int mediaCount;
  final List<String> categories;

  const ModelEntity({
    required this.id,
    required this.name,
    required this.slug,
    this.bio = '',
    required this.coverImageUrl,
    this.hoverImageUrl = '',
    this.onlyfansUrl = '',
    this.socialLinks = const {},
    this.categoryCoverUrls = const {},
    this.categoryHoverUrls = const {},
    this.isModelOfTheWeek = false,
    required this.mediaCount,
    this.categories = const ['lifestyle', 'tiktok', 'lingerie'],
  });

  factory ModelEntity.fromMap(Map<String, dynamic> map) {
    Map<String, String> parseStringMap(dynamic raw) {
      final result = <String, String>{};
      if (raw is Map) {
        raw.forEach((key, value) {
          if (key != null && value != null) {
            result[key.toString()] = value.toString();
          }
        });
      }
      return result;
    }

    return ModelEntity(
      id: map['id'] as String,
      name: map['name'] as String,
      slug: map['slug'] as String,
      bio: (map['bio'] as String?) ?? '',
      coverImageUrl: (map['cover_image_url'] as String?) ?? '',
      hoverImageUrl: (map['hover_image_url'] as String?) ?? '',
      onlyfansUrl: (map['onlyfans_url'] as String?) ?? '',
      socialLinks: parseStringMap(map['social_links']),
      categoryCoverUrls: parseStringMap(map['category_cover_urls']),
      categoryHoverUrls: parseStringMap(map['category_hover_urls']),
      isModelOfTheWeek: (map['is_featured'] as bool?) ?? false,
      mediaCount: (map['media_count'] as int?) ?? 0,
      categories: (map['categories'] as List<dynamic>?)
              ?.map((e) => e.toString().toLowerCase())
              .toList() ??
          const ['lifestyle', 'tiktok', 'lingerie'],
    );
  }
}