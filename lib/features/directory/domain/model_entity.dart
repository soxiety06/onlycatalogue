class ModelEntity {
  const ModelEntity({
    required this.id,
    required this.name,
    required this.handle,
    required this.bio,
    this.categories = const <String>['all'],
    this.blockedCountries = const <String>[],
    this.exclusiveUrl = '',
    this.coverFrontUrl = '',
    this.coverBackUrl = '',
    this.socialLinks = const <String, String>{},
    this.categoryCovers = const <String, String>{},
    this.categoryHovers = const <String, String>{},
    this.mediaCount = 0,
    this.ratingAvg = 0.0,
    this.ratingCount = 0,
    this.viewCount = 0,
    this.isFeatured = false,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String handle;
  final String bio;
  final List<String> categories;
  final List<String> blockedCountries;
  final String exclusiveUrl;
  final String coverFrontUrl;
  final String coverBackUrl;
  final Map<String, String> socialLinks;
  final Map<String, String> categoryCovers;
  final Map<String, String> categoryHovers;
  final int mediaCount;
  final double ratingAvg;
  final int ratingCount;
  final int viewCount;
  final bool isFeatured;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  // Aliases consumed across UI screens and AdminRepository
  String get displayName => name;
  String get onlyFansUrl => exclusiveUrl;
  String get onlyfansUrl => exclusiveUrl;
  String get link => exclusiveUrl;
  String get frontImageUrl => coverFrontUrl;
  String get coverImageUrl => coverFrontUrl;
  String get backImageUrl =>
      coverBackUrl.isNotEmpty ? coverBackUrl : coverFrontUrl;
  String get hoverImageUrl => backImageUrl;
  bool get isModelOfTheWeek => isFeatured;

  String categoryCoverUrls(String category) {
    final key = category.toLowerCase();
    return categoryCovers[key] ?? coverFrontUrl;
  }

  String categoryHoverUrls(String category) {
    final key = category.toLowerCase();
    return categoryHovers[key] ?? categoryCovers[key] ?? backImageUrl;
  }

  factory ModelEntity.fromJson(Map<String, dynamic> json) {
    final rawCategories = json['categories'];
    final list = rawCategories is List
        ? rawCategories
            .map((e) => e.toString().trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];
    final parsedCategories = list.isNotEmpty ? list : <String>['all'];

    final rawBlocked = json['blocked_countries'];
    final parsedBlocked = rawBlocked is List
        ? rawBlocked
            .map((e) => e.toString().trim().toUpperCase())
            .where((e) => e.length == 2)
            .toList()
        : const <String>[];

    Map<String, String> parseStringMap(dynamic raw) {
      if (raw is Map) {
        return raw.map(
          (k, v) => MapEntry(k.toString().toLowerCase(), v.toString()),
        );
      }
      return const <String, String>{};
    }

    return ModelEntity(
      id: (json['id'] ?? '').toString(),
      name: (json['display_name'] ?? json['name'] ?? 'Creator').toString(),
      handle: (json['handle'] ?? '').toString(),
      bio: (json['bio'] ?? '').toString(),
      categories: parsedCategories,
      blockedCountries: parsedBlocked,
      exclusiveUrl:
          (json['exclusive_url'] ?? json['onlyfans_url'] ?? '').toString(),
      coverFrontUrl:
          (json['cover_front_url'] ?? json['front_image_url'] ?? '').toString(),
      coverBackUrl:
          (json['cover_back_url'] ?? json['back_image_url'] ?? '').toString(),
      socialLinks: parseStringMap(json['social_links']),
      categoryCovers: parseStringMap(json['category_covers']),
      categoryHovers: parseStringMap(json['category_hovers']),
      mediaCount: (json['media_count'] as num?)?.toInt() ?? 0,
      ratingAvg: (json['rating_avg'] as num?)?.toDouble() ?? 0.0,
      ratingCount: (json['rating_count'] as num?)?.toInt() ?? 0,
      viewCount: (json['view_count'] as num?)?.toInt() ?? 0,
      isFeatured: json['is_featured'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'display_name': name,
      'handle': handle,
      'bio': bio,
      'categories': categories,
      'blocked_countries': blockedCountries,
      'exclusive_url': exclusiveUrl,
      'cover_front_url': coverFrontUrl,
      'cover_back_url': coverBackUrl,
      'social_links': socialLinks,
      'category_covers': categoryCovers,
      'category_hovers': categoryHovers,
      'media_count': mediaCount,
      'rating_avg': ratingAvg,
      'rating_count': ratingCount,
      'view_count': viewCount,
      'is_featured': isFeatured,
      'is_active': isActive,
    };
  }
}