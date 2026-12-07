class SeoMetaUpdater {
  static void updatePageMeta({
    required String title,
    required String description,
    required String canonicalPath,
    String? imageUrl,
    Map<String, dynamic>? jsonLd,
  }) {
    // No-op on native mobile/desktop platforms
  }
}