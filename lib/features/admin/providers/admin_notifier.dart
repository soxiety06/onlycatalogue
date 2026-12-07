import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../directory/data/model_repository.dart';
import '../../directory/domain/media_item.dart';
import '../../directory/domain/model_entity.dart';
import '../../media/data/media_repository.dart' hide MediaItem, MediaType;
import '../data/admin_repository.dart';

class AdminState {
  final List<ModelEntity> models;
  final ModelEntity? selectedModel;
  final List<MediaItem> selectedModelMedia;
  final AdminAnalyticsSummary? analytics;
  final bool isBusy;
  final String? errorMessage;

  const AdminState({
    this.models = const [],
    this.selectedModel,
    this.selectedModelMedia = const [],
    this.analytics,
    this.isBusy = false,
    this.errorMessage,
  });

  AdminState copyWith({
    List<ModelEntity>? models,
    ModelEntity? selectedModel,
    bool clearSelectedModel = false,
    List<MediaItem>? selectedModelMedia,
    AdminAnalyticsSummary? analytics,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AdminState(
      models: models ?? this.models,
      selectedModel:
          clearSelectedModel ? null : (selectedModel ?? this.selectedModel),
      selectedModelMedia: selectedModelMedia ?? this.selectedModelMedia,
      analytics: analytics ?? this.analytics,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AdminNotifier extends AsyncNotifier<AdminState> {
  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  @override
  Future<AdminState> build() async {
    final models = await _repo.fetchAllAdminModels();
    final analytics = await _repo.fetchAnalyticsSummary();
    final initialSelected = models.isNotEmpty ? models.first : null;
    final initialMedia = initialSelected != null
        ? await _repo.fetchAdminMediaForModel(initialSelected.id)
        : <MediaItem>[];

    return AdminState(
      models: models,
      selectedModel: initialSelected,
      selectedModelMedia: initialMedia,
      analytics: analytics,
    );
  }

  Future<void> refreshAll() async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      final models = await _repo.fetchAllAdminModels();
      final analytics = await _repo.fetchAnalyticsSummary();

      ModelEntity? refreshedSelected;
      if (current.selectedModel != null) {
        final match =
            models.where((m) => m.id == current.selectedModel!.id).toList();
        refreshedSelected = match.isNotEmpty
            ? match.first
            : (models.isNotEmpty ? models.first : null);
      } else if (models.isNotEmpty) {
        refreshedSelected = models.first;
      }

      final media = refreshedSelected != null
          ? await _repo.fetchAdminMediaForModel(refreshedSelected.id)
          : <MediaItem>[];

      state = AsyncData(
        current.copyWith(
          models: models,
          selectedModel: refreshedSelected,
          clearSelectedModel: refreshedSelected == null,
          selectedModelMedia: media,
          analytics: analytics,
          isBusy: false,
        ),
      );
      _invalidatePublicProviders(refreshedSelected?.id);
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  Future<void> selectModel(ModelEntity model) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(
      current.copyWith(selectedModel: model, isBusy: true, clearError: true),
    );
    try {
      final media = await _repo.fetchAdminMediaForModel(model.id);
      state = AsyncData(
        current.copyWith(
          selectedModel: model,
          selectedModelMedia: media,
          isBusy: false,
        ),
      );
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  Future<void> createCreator({
    required String displayName,
    required String handle,
    required String bio,
    String? exclusiveUrl,
    bool isFeatured = false,
    Uint8List? frontCoverBytes,
    String frontExt = 'jpg',
    Uint8List? backCoverBytes,
    String backExt = 'jpg',
  }) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      final created = await _repo.createModelProfile(
        displayName: displayName,
        handle: handle,
        bio: bio,
        categories: const ['all'],
        exclusiveUrl: exclusiveUrl,
        isFeatured: isFeatured,
      );

      final updates = <String, dynamic>{};
      if (frontCoverBytes != null) {
        updates['cover_front_url'] = await _repo.uploadCoverImage(
          modelId: created.id,
          bytes: frontCoverBytes,
          slot: 'front',
          extension: frontExt,
        );
      }
      if (backCoverBytes != null) {
        updates['cover_back_url'] = await _repo.uploadCoverImage(
          modelId: created.id,
          bytes: backCoverBytes,
          slot: 'back',
          extension: backExt,
        );
      }
      if (updates.isNotEmpty) {
        await _repo.updateModelProfile(created.id, updates);
      }

      await refreshAll();
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  Future<void> updateCreator(
    String modelId,
    Map<String, dynamic> updates,
  ) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      await _repo.updateModelProfile(modelId, updates);
      await refreshAll();
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  Future<void> removeCreator(String modelId) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      await _repo.deleteModelProfile(modelId);
      await refreshAll();
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  Future<void> uploadCreatorMedia({
    required String modelId,
    required Uint8List bytes,
    required String fileName,
    required bool isVideo,
    String aspectRatio = '4:5',
  }) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      final mediaUrl = await _repo.uploadMediaFile(
        modelId: modelId,
        bytes: bytes,
        fileName: fileName,
      );
      await _repo.addMediaItem(
        modelId: modelId,
        mediaUrl: mediaUrl,
        mediaType: isVideo ? 'video' : 'photo',
        category: 'all',
        aspectRatio: isVideo ? '9:16' : aspectRatio,
      );
      await refreshAll();
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  Future<void> removeCreatorMedia(MediaItem item) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      await _repo.deleteMediaItem(item);
      await refreshAll();
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  void _invalidatePublicProviders(String? modelId) {
    ref.invalidate(modelsStreamProvider);
    ref.invalidate(modelsListProvider);
    ref.invalidate(spotlightModelsProvider);
    ref.invalidate(mediaListProvider);
    if (modelId != null) {
      ref.invalidate(modelByIdProvider(modelId));
      ref.invalidate(modelBySlugProvider(modelId));
    }
  }
}

final adminNotifierProvider =
    AsyncNotifierProvider<AdminNotifier, AdminState>(AdminNotifier.new);