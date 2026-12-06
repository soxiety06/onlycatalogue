import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_hub/features/admin/data/admin_repository.dart';

import '../domain/model_entity.dart';

class RepositoryException implements Exception {
  final String message;
  final Object? cause;

  const RepositoryException(this.message, [this.cause]);

  @override
  String toString() => message;
}

class ModelRepository {
  static const Duration _requestTimeout = Duration(seconds: 10);

  /// Sanitizes user-entered search strings to strip control characters
  /// and enforce a safe max length before filtering or querying Postgres.
  static String sanitizeQuery(String raw) {
    final trimmed = raw.trim();
    final cleaned = trimmed.replaceAll(RegExp(r'[^\w\s\-@.]'), '');
    return cleaned.length > 60 ? cleaned.substring(0, 60) : cleaned;
  }

  /// Validates that a route modelId only contains safe slug/UUID characters.
  static bool isValidModelId(String id) {
    return RegExp(r'^[a-zA-Z0-9\-_]{1,64}$').hasMatch(id);
  }

  /// Validates that a category parameter is one of the 3 allowed values.
  static bool isValidCategory(String category) {
    return const {'lifestyle', 'tiktok', 'lingerie'}.contains(category);
  }

  /// Ensures external links (OnlyFans & socials) use strict HTTPS URLs.
  static Uri? parseSafeHttpsUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  Future<List<ModelEntity>> fetchModels() async {
    try {
      return await Future<List<ModelEntity>>.delayed(
        const Duration(milliseconds: 200),
        () => const [
          ModelEntity(
            id: '1',
            name: 'Model Name 1',
            slug: 'model-1',
            bio: 'Lifestyle creator & daily short-form videos. Exclusive sets below.',
            coverImageUrl: '',
            onlyfansUrl: 'https://onlyfans.com/',
            socialLinks: {
              'Instagram': 'https://instagram.com/',
              'TikTok': 'https://tiktok.com/',
              'X': 'https://x.com/',
            },
            isModelOfTheWeek: true,
            mediaCount: 42,
            categories: ['lifestyle', 'tiktok', 'lingerie'],
          ),
          ModelEntity(
            id: '2',
            name: 'Model Name 2',
            slug: 'model-2',
            bio: 'Travel, fitness, and behind-the-scenes clips.',
            coverImageUrl: '',
            onlyfansUrl: 'https://onlyfans.com/',
            socialLinks: {
              'Instagram': 'https://instagram.com/',
              'TikTok': 'https://tiktok.com/',
            },
            mediaCount: 28,
            categories: ['lifestyle', 'tiktok'],
          ),
          ModelEntity(
            id: '3',
            name: 'Model Name 3',
            slug: 'model-3',
            bio: 'Studio lookbooks and exclusive gallery drops.',
            coverImageUrl: '',
            onlyfansUrl: 'https://onlyfans.com/',
            socialLinks: {'Instagram': 'https://instagram.com/'},
            mediaCount: 35,
            categories: ['tiktok', 'lingerie'],
          ),
          ModelEntity(
            id: '4',
            name: 'Model Name 4',
            slug: 'model-4',
            bio: 'Model & digital creator.',
            coverImageUrl: '',
            onlyfansUrl: 'https://onlyfans.com/',
            socialLinks: {'TikTok': 'https://tiktok.com/'},
            mediaCount: 19,
            categories: ['lifestyle', 'lingerie'],
          ),
          ModelEntity(
            id: '5',
            name: 'Model Name 5',
            slug: 'model-5',
            bio: 'New photo sets and reels every week.',
            coverImageUrl: '',
            onlyfansUrl: 'https://onlyfans.com/',
            socialLinks: {
              'Instagram': 'https://instagram.com/',
              'X': 'https://x.com/',
            },
            mediaCount: 51,
            categories: ['lifestyle', 'tiktok', 'lingerie'],
          ),
        ],
      ).timeout(_requestTimeout);
    } on TimeoutException catch (e) {
      throw RepositoryException('Request timed out. Please try again.', e);
    } catch (e) {
      throw RepositoryException('Unable to load catalogue right now.', e);
    }
  }

  Future<ModelEntity> fetchModelById(String modelId) async {
    if (!isValidModelId(modelId)) {
      throw const RepositoryException('Invalid model ID.');
    }
    final models = await fetchModels();
    try {
      return models.firstWhere((m) => m.id == modelId);
    } catch (_) {
      throw const RepositoryException('Model profile not found.');
    }
  }
}

final modelRepositoryProvider = Provider<ModelRepository>((ref) {
  return ModelRepository();
});

final modelsListProvider = FutureProvider<List<ModelEntity>>((ref) async {
  final adminModels = ref.watch(adminStateProvider).models;
  if (adminModels.isNotEmpty) {
    return adminModels;
  }
  final repo = ref.read(modelRepositoryProvider);
  return await repo.fetchModels();
});

final modelByIdProvider = FutureProvider.family<ModelEntity, String>((
  ref,
  modelId,
) async {
  if (!ModelRepository.isValidModelId(modelId)) {
    throw const RepositoryException('Invalid model ID.');
  }
  final models = await ref.watch(modelsListProvider.future);
  try {
    return models.firstWhere((m) => m.id == modelId);
  } catch (_) {
    throw const RepositoryException('Model profile not found.');
  }
});

class AgeVerifiedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void verify() => state = true;
  void reset() => state = false;
}

final ageVerifiedProvider = NotifierProvider<AgeVerifiedNotifier, bool>(
  AgeVerifiedNotifier.new,
);
