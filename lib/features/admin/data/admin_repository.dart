import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../directory/data/model_repository.dart';
import '../../directory/domain/model_entity.dart';

class AdminMediaAsset {
  final String id;
  final String modelId;
  final String category; // 'lifestyle' | 'tiktok' | 'lingerie'
  final Object mediaType;
  final String title;
  final Uint8List? localBytes; // Cropped image bytes for instant preview/upload
  final String remoteUrl;
  final double aspectRatio;

  const AdminMediaAsset({
    required this.id,
    required this.modelId,
    required this.category,
    required this.mediaType,
    required this.title,
    this.localBytes,
    this.remoteUrl = '',
    this.aspectRatio = 3 / 4,
  });
}

class AdminState {
  final List<ModelEntity> models;
  final List<AdminMediaAsset> assets;
  // Stores cropped local bytes for each model's Featured (Front) and Hover (Back) card photo
  final Map<String, Uint8List> featuredPhotoBytes;
  final Map<String, Uint8List> hoverPhotoBytes;
  // Tracks which AdminMediaAsset ID is currently assigned as Front or Hover per model
  final Map<String, String> featuredAssetIdByModel;
  final Map<String, String> hoverAssetIdByModel;

  const AdminState({
    required this.models,
    required this.assets,
    this.featuredPhotoBytes = const {},
    this.hoverPhotoBytes = const {},
    this.featuredAssetIdByModel = const {},
    this.hoverAssetIdByModel = const {},
  });

  AdminState copyWith({
    List<ModelEntity>? models,
    List<AdminMediaAsset>? assets,
    Map<String, Uint8List>? featuredPhotoBytes,
    Map<String, Uint8List>? hoverPhotoBytes,
    Map<String, String>? featuredAssetIdByModel,
    Map<String, String>? hoverAssetIdByModel,
  }) {
    return AdminState(
      models: models ?? this.models,
      assets: assets ?? this.assets,
      featuredPhotoBytes: featuredPhotoBytes ?? this.featuredPhotoBytes,
      hoverPhotoBytes: hoverPhotoBytes ?? this.hoverPhotoBytes,
      featuredAssetIdByModel:
          featuredAssetIdByModel ?? this.featuredAssetIdByModel,
      hoverAssetIdByModel: hoverAssetIdByModel ?? this.hoverAssetIdByModel,
    );
  }
}

class AdminNotifier extends Notifier<AdminState> {
  @override
  AdminState build() {
    // Seed initial state from existing directory models
    const initialModels = [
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
        },
        isModelOfTheWeek: true,
        mediaCount: 42,
      ),
      ModelEntity(
        id: '2',
        name: 'Model Name 2',
        slug: 'model-2',
        bio: 'Travel, fitness, and behind-the-scenes clips.',
        coverImageUrl: '',
        onlyfansUrl: 'https://onlyfans.com/',
        socialLinks: {'Instagram': 'https://instagram.com/'},
        mediaCount: 28,
      ),
      ModelEntity(
        id: '3',
        name: 'Model Name 3',
        slug: 'model-3',
        bio: 'Studio lookbooks and exclusive gallery drops.',
        coverImageUrl: '',
        onlyfansUrl: 'https://onlyfans.com/',
        mediaCount: 35,
      ),
    ];

    return const AdminState(models: initialModels, assets: []);
  }

  String createModel({
    required String name,
    required String bio,
    required String onlyfansUrl,
    required Map<String, String> socialLinks,
    required bool isModelOfTheWeek,
  }) {
    final cleanName = ModelRepository.sanitizeQuery(name);
    final newId = DateTime.now().millisecondsSinceEpoch.toString();
    final slug = cleanName.toLowerCase().replaceAll(RegExp(r'\s+'), '-');

    final updatedModels = state.models.map((m) {
      if (isModelOfTheWeek && m.isModelOfTheWeek) {
        return ModelEntity(
          id: m.id,
          name: m.name,
          slug: m.slug,
          bio: m.bio,
          coverImageUrl: m.coverImageUrl,
          hoverImageUrl: m.hoverImageUrl,
          onlyfansUrl: m.onlyfansUrl,
          socialLinks: m.socialLinks,
          isModelOfTheWeek: false,
          mediaCount: m.mediaCount,
          categories: m.categories,
        );
      }
      return m;
    }).toList();

    updatedModels.add(
      ModelEntity(
        id: newId,
        name: cleanName.isEmpty ? 'Untitled Model' : cleanName,
        slug: slug.isEmpty ? 'model-$newId' : slug,
        bio: bio.trim(),
        coverImageUrl: '',
        onlyfansUrl: onlyfansUrl.trim(),
        socialLinks: socialLinks,
        isModelOfTheWeek: isModelOfTheWeek,
        mediaCount: 0,
      ),
    );

    state = state.copyWith(models: updatedModels);
    return newId;
  }

  void updateModel({
    required String modelId,
    required String name,
    required String bio,
    required String onlyfansUrl,
    required Map<String, String> socialLinks,
    required bool isModelOfTheWeek,
  }) {
    final cleanName = ModelRepository.sanitizeQuery(name);
    final updatedModels = state.models.map((m) {
      if (m.id == modelId) {
        return ModelEntity(
          id: m.id,
          name: cleanName.isEmpty ? m.name : cleanName,
          slug: m.slug,
          bio: bio.trim(),
          coverImageUrl: m.coverImageUrl,
          hoverImageUrl: m.hoverImageUrl,
          onlyfansUrl: onlyfansUrl.trim(),
          socialLinks: socialLinks,
          isModelOfTheWeek: isModelOfTheWeek,
          mediaCount: m.mediaCount,
          categories: m.categories,
        );
      }
      if (isModelOfTheWeek && m.isModelOfTheWeek) {
        return ModelEntity(
          id: m.id,
          name: m.name,
          slug: m.slug,
          bio: m.bio,
          coverImageUrl: m.coverImageUrl,
          hoverImageUrl: m.hoverImageUrl,
          onlyfansUrl: m.onlyfansUrl,
          socialLinks: m.socialLinks,
          isModelOfTheWeek: false,
          mediaCount: m.mediaCount,
          categories: m.categories,
        );
      }
      return m;
    }).toList();

    state = state.copyWith(models: updatedModels);
  }

  void deleteModel(String modelId) {
    final updatedModels = state.models.where((m) => m.id != modelId).toList();
    final updatedAssets = state.assets
        .where((a) => a.modelId != modelId)
        .toList();
    state = state.copyWith(models: updatedModels, assets: updatedAssets);
  }

  void addMediaAsset(AdminMediaAsset asset) {
    final updatedAssets = [asset, ...state.assets];
    final updatedModels = state.models.map((m) {
      if (m.id == asset.modelId) {
        return ModelEntity(
          id: m.id,
          name: m.name,
          slug: m.slug,
          bio: m.bio,
          coverImageUrl: m.coverImageUrl,
          hoverImageUrl: m.hoverImageUrl,
          onlyfansUrl: m.onlyfansUrl,
          socialLinks: m.socialLinks,
          isModelOfTheWeek: m.isModelOfTheWeek,
          mediaCount: m.mediaCount + 1,
          categories: m.categories,
        );
      }
      return m;
    }).toList();

    state = state.copyWith(assets: updatedAssets, models: updatedModels);
  }

  void deleteMediaAsset(String assetId) {
    final target = state.assets.where((a) => a.id == assetId).firstOrNull;
    final updatedAssets = state.assets.where((a) => a.id != assetId).toList();

    final nextFeaturedIds = Map<String, String>.from(
      state.featuredAssetIdByModel,
    );
    final nextHoverIds = Map<String, String>.from(state.hoverAssetIdByModel);

    if (target != null) {
      if (nextFeaturedIds[target.modelId] == assetId) {
        nextFeaturedIds.remove(target.modelId);
      }
      if (nextHoverIds[target.modelId] == assetId) {
        nextHoverIds.remove(target.modelId);
      }
    }

    state = state.copyWith(
      assets: updatedAssets,
      featuredAssetIdByModel: nextFeaturedIds,
      hoverAssetIdByModel: nextHoverIds,
    );
  }

  /// Sets a cropped photo (or uploaded media item) as the Featured (Front) card image
  void setFeaturedPhoto({
    required String modelId,
    required Uint8List bytes,
    String? assetId,
  }) {
    final nextFeatured = Map<String, Uint8List>.from(state.featuredPhotoBytes)
      ..[modelId] = bytes;
    final nextIds = Map<String, String>.from(state.featuredAssetIdByModel);
    if (assetId != null) {
      nextIds[modelId] = assetId;
    }
    state = state.copyWith(
      featuredPhotoBytes: nextFeatured,
      featuredAssetIdByModel: nextIds,
    );
  }

  /// Sets a cropped photo (or uploaded media item) as the Hover (Back) card image
  void setHoverPhoto({
    required String modelId,
    required Uint8List bytes,
    String? assetId,
  }) {
    final nextHover = Map<String, Uint8List>.from(state.hoverPhotoBytes)
      ..[modelId] = bytes;
    final nextIds = Map<String, String>.from(state.hoverAssetIdByModel);
    if (assetId != null) {
      nextIds[modelId] = assetId;
    }
    state = state.copyWith(
      hoverPhotoBytes: nextHover,
      hoverAssetIdByModel: nextIds,
    );
  }
}

final adminStateProvider = NotifierProvider<AdminNotifier, AdminState>(
  AdminNotifier.new,
);

class AdminAuthState {
  final bool isAuthenticated;
  final String? adminEmail;
  final int failedAttempts;
  final DateTime? lockoutUntil;

  const AdminAuthState({
    this.isAuthenticated = false,
    this.adminEmail,
    this.failedAttempts = 0,
    this.lockoutUntil,
  });

  bool get isLockedOut =>
      lockoutUntil != null && DateTime.now().isBefore(lockoutUntil!);

  AdminAuthState copyWith({
    bool? isAuthenticated,
    String? adminEmail,
    int? failedAttempts,
    DateTime? lockoutUntil,
    bool clearLockout = false,
  }) {
    return AdminAuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      adminEmail: adminEmail ?? this.adminEmail,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockoutUntil: clearLockout ? null : (lockoutUntil ?? this.lockoutUntil),
    );
  }
}

class AdminAuthNotifier extends Notifier<AdminAuthState> {
  static const int _maxAttempts = 5;
  static const Duration _lockoutDuration = Duration(minutes: 5);

  @override
  AdminAuthState build() {
    final client = SupabaseConfig.clientOrNull;
    final currentUser = client?.auth.currentUser;
    if (currentUser != null) {
      return AdminAuthState(
        isAuthenticated: true,
        adminEmail: currentUser.email,
      );
    }
    return const AdminAuthState();
  }

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    if (state.isLockedOut) {
      final remaining =
          state.lockoutUntil!.difference(DateTime.now()).inMinutes + 1;
      return 'Too many failed attempts. Try again in $remaining min.';
    }

    final cleanEmail = email.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
      return 'Enter a valid admin email address.';
    }
    if (password.length < 6) {
      return 'Password must be at least 6 characters.';
    }

    final client = SupabaseConfig.clientOrNull;

    // Live Supabase Auth when credentials are configured
    if (client != null) {
      try {
        final response = await client.auth.signInWithPassword(
          email: cleanEmail,
          password: password,
        );
        if (response.session != null && response.user != null) {
          state = state.copyWith(
            isAuthenticated: true,
            adminEmail: response.user!.email,
            failedAttempts: 0,
            clearLockout: true,
          );
          return null;
        }
        return _recordFailure('Invalid admin credentials.');
      } on AuthException catch (e) {
        return _recordFailure(e.message);
      } catch (_) {
        return 'Authentication failed. Check your connection and try again.';
      }
    }

    // Local preview authentication before Supabase credentials are connected
    if (cleanEmail == 'admin@onlycatalogue.com' && password == 'admin123') {
      state = state.copyWith(
        isAuthenticated: true,
        adminEmail: cleanEmail,
        failedAttempts: 0,
        clearLockout: true,
      );
      return null;
    }

    return _recordFailure(
      'Invalid credentials. (Local preview login: admin@onlycatalogue.com / admin123)',
    );
  }

  String _recordFailure(String message) {
    final nextAttempts = state.failedAttempts + 1;
    if (nextAttempts >= _maxAttempts) {
      state = state.copyWith(
        failedAttempts: nextAttempts,
        lockoutUntil: DateTime.now().add(_lockoutDuration),
      );
      return 'Account temporarily locked for 5 minutes after 5 failed attempts.';
    }
    state = state.copyWith(failedAttempts: nextAttempts);
    return '$message (${_maxAttempts - nextAttempts} attempts remaining)';
  }

  Future<void> signOut() async {
    final client = SupabaseConfig.clientOrNull;
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (_) {}
    }
    state = const AdminAuthState(isAuthenticated: false);
  }
}

final adminAuthProvider = NotifierProvider<AdminAuthNotifier, AdminAuthState>(
  AdminAuthNotifier.new,
);
