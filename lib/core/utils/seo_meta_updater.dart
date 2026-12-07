import 'dart:convert';
import 'package:web/web.dart' as web;

class SeoMetaUpdater {
  static void updatePageMeta({
    required String title,
    required String description,
    required String canonicalPath,
    String? imageUrl,
    Map<String, dynamic>? jsonLd,
  }) {
    final doc = web.document;
    doc.title = title;

    _setMeta('description', description);
    _setMeta('robots', 'index, follow, max-image-preview:large');
    _setPropertyMeta('og:title', title);
    _setPropertyMeta('og:description', description);
    _setPropertyMeta('og:url', 'https://onlycatalogue.com$canonicalPath');
    if (imageUrl != null && imageUrl.isNotEmpty) {
      _setPropertyMeta('og:image', imageUrl);
    }

    // Update canonical <link>
    var canonical =
        doc.querySelector('link[rel="canonical"]') as web.HTMLLinkElement?;
    if (canonical == null) {
      canonical = doc.createElement('link') as web.HTMLLinkElement
        ..rel = 'canonical';
      doc.head?.appendChild(canonical);
    }
    canonical.href = 'https://onlycatalogue.com$canonicalPath';

    // Inject Schema.org JSON-LD for Google Rich Results
    if (jsonLd != null) {
      const scriptId = 'oc-json-ld';
      doc.getElementById(scriptId)?.remove();
      final script = doc.createElement('script') as web.HTMLScriptElement
        ..id = scriptId
        ..type = 'application/ld+json'
        ..text = jsonEncode(jsonLd);
      doc.head?.appendChild(script);
    }
  }

  static void _setMeta(String name, String content) {
    final doc = web.document;
    var tag = doc.querySelector('meta[name="$name"]') as web.HTMLMetaElement?;
    if (tag == null) {
      tag = doc.createElement('meta') as web.HTMLMetaElement..name = name;
      doc.head?.appendChild(tag);
    }
    tag.content = content;
  }

  static void _setPropertyMeta(String property, String content) {
    final doc = web.document;
    var tag =
        doc.querySelector('meta[property="$property"]') as web.HTMLMetaElement?;
    if (tag == null) {
      tag = doc.createElement('meta') as web.HTMLMetaElement
        ..setAttribute('property', property);
      doc.head?.appendChild(tag);
    }
    tag.content = content;
  }
}