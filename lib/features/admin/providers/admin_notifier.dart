import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../directory/data/model_repository.dart';
import '../../directory/domain/model_entity.dart';
import '../../media/data/media_repository.dart';
import '../data/admin_repository.dart';

class AdminState {
  const AdminState({
    this.models = const [],
    this.selectedModel,
    this.selectedModelMedia = const [],
    this.analytics,
    this.isBusy = false,
    this.errorMessage,
  });

  final List<ModelEntity> models;
  final ModelEntity? selectedModel;
  final List<MediaItem> selectedModelMedia;
  final AdminAnalyticsSummary? analytics;
  final bool isBusy;
  final String? errorMessage;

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

final adminNotifierProvider =
    AsyncNotifierProvider<AdminNotifier, AdminState>(AdminNotifier.new);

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
        refreshedSelected = models.cast<ModelEntity?>().firstWhere(
              (m) => m?.id == current.selectedModel!.id,
              orElse: () => models.isNotEmpty ? models.first : null,
            );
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

  Future<ModelEntity?> createCreator({
    required String displayName,
    required String handle,
    required String bio,
    required List<String> categories,
    String? exclusiveUrl,
    Uint8List? frontCoverBytes,
    Uint8List? backCoverBytes,
    bool isFeatured = false,
  }) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      var created = await _repo.createModelProfile(
        displayName: displayName,
        handle: handle,
        bio: bio,
        categories: categories,
        exclusiveUrl: exclusiveUrl,
        isFeatured: isFeatured,
      );

      final coverUpdates = <String, dynamic>{};
      if (frontCoverBytes != null) {
        coverUpdates['cover_front_url'] = await _repo.uploadCoverImage(
          modelId: created.id,
          bytes: frontCoverBytes,
          slot: 'front',
        );
      }
      if (backCoverBytes != null) {
        coverUpdates['cover_back_url'] = await _repo.uploadCoverImage(
          modelId: created.id,
          bytes: backCoverBytes,
          slot: 'back',
        );
      }

      if (coverUpdates.isNotEmpty) {
        created = await _repo.updateModelProfile(created.id, coverUpdates);
      }

      await refreshAll();
      await selectModel(created);
      return created;
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
      return null;
    }
  }

  Future<void> uploadAndAssignCover({
    required String modelId,
    required Uint8List croppedBytes,
    required bool isFrontCover,
  }) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      final url = await _repo.uploadCoverImage(
        modelId: modelId,
        bytes: croppedBytes,
        slot: isFrontCover ? 'front' : 'back',
      );

      await _repo.updateModelProfile(modelId, {
        isFrontCover ? 'cover_front_url' : 'cover_back_url': url,
      });

      await refreshAll();
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  Future<void> assignExistingMediaAsCover({
    required String modelId,
    required String imageUrl,
    required bool isFrontCover,
  }) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      await _repo.updateModelProfile(modelId, {
        isFrontCover ? 'cover_front_url' : 'cover_back_url': imageUrl,
      });
      await refreshAll();
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  Future<void> updateCreatorDetails({
    required String modelId,
    required Map<String, dynamic> updates,
  }) async {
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

  Future<void> uploadCreatorMedia({
    required String modelId,
    required Uint8List fileBytes,
    required String fileName,
    required String mediaType,
    String? caption,
    String? category,
    String aspectRatio = '9:16',
    Uint8List? videoThumbnailBytes,
  }) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      final mediaUrl = await _repo.uploadMediaFile(
        modelId: modelId,
        bytes: fileBytes,
        fileName: fileName,
      );

      String? thumbUrl;
      if (videoThumbnailBytes != null) {
        thumbUrl = await _repo.uploadMediaFile(
          modelId: modelId,
          bytes: videoThumbnailBytes,
          fileName: 'thumb_$fileName.jpg',
        );
      }

      await _repo.addMediaItem(
        modelId: modelId,
        mediaUrl: mediaUrl,
        mediaType: mediaType,
        thumbnailUrl: thumbUrl,
        caption: caption,
        category: category,
        aspectRatio: aspectRatio,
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

  Future<void> deleteCreator(String modelId) async {
    final current = state.value ?? const AdminState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));

    try {
      await _repo.deleteModelProfile(modelId);
      state = AsyncData(current.copyWith(clearSelectedModel: true));
      await refreshAll();
    } catch (e) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: e.toString()),
      );
    }
  }

  void _invalidatePublicProviders(String? modelId) {
    ref.invalidate(modelsStreamProvider);
    ref.invalidate(spotlightModelsProvider);
    ref.invalidate(mediaListProvider);
    if (modelId != null) {
      ref.invalidate(modelBySlugProvider(modelId));
      ref.invalidate(modelMediaProvider(modelId));
    }
  }
}