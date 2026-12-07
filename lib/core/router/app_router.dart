import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/admin/data/admin_repository.dart';
import '../../features/admin/presentation/admin_login_screen.dart';
import '../../features/admin/presentation/admin_shell_screen.dart';
import '../../features/directory/presentation/category_hub_screen.dart';
import '../../features/directory/presentation/home_screen.dart';
import '../../features/directory/presentation/model_profile_screen.dart';
import '../../features/media/presentation/photo_gallery_screen.dart';
import '../../features/media/presentation/video_player_screen.dart';

class AgeVerifiedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void verify() => state = true;
}

final ageVerifiedProvider =
    NotifierProvider<AgeVerifiedNotifier, bool>(AgeVerifiedNotifier.new);

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<bool>(adminAuthProvider, (_, _) => notifyListeners());
    ref.listen<bool>(ageVerifiedProvider, (_, _) => notifyListeners());
  }
}

CustomTransitionPage<void> _buildSmoothPage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.025),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final location = state.matchedLocation;

      // Protect /only-admin behind live Supabase admin authentication
      if (location == '/only-admin') {
        final isAdminAuthed = ref.read(adminAuthProvider);
        if (!isAdminAuthed) {
          return '/only-admin/login';
        }
      } else if (location == '/only-admin/login') {
        final isAdminAuthed = ref.read(adminAuthProvider);
        if (isAdminAuthed) {
          return '/only-admin';
        }
      }

      if (location.startsWith('/model/')) {
        final isVerified = ref.read(ageVerifiedProvider);
        if (!isVerified) {
          return '/';
        }

        final modelId = state.pathParameters['modelId']?.trim() ?? '';
        if (modelId.isEmpty) {
          return '/';
        }

        final category = state.pathParameters['category'];
        if (category != null && category.trim().isEmpty) {
          return '/model/${Uri.encodeComponent(modelId)}';
        }
      }

      return null;
    },
    errorBuilder: (context, state) => const HomeScreen(),
    routes: [
      GoRoute(
        path: '/only-admin',
        pageBuilder: (context, state) =>
            _buildSmoothPage(state: state, child: const AdminShellScreen()),
      ),
      GoRoute(
        path: '/only-admin/login',
        pageBuilder: (context, state) =>
            _buildSmoothPage(state: state, child: const AdminLoginScreen()),
      ),
      GoRoute(
        path: '/',
        pageBuilder: (context, state) =>
            _buildSmoothPage(state: state, child: const HomeScreen()),
      ),
      GoRoute(
        path: '/model/:modelId',
        pageBuilder: (context, state) {
          final modelId = state.pathParameters['modelId'] ?? '';
          return _buildSmoothPage(
            state: state,
            child: ModelProfileScreen(modelId: modelId),
          );
        },
      ),
      GoRoute(
        path: '/model/:modelId/:category',
        pageBuilder: (context, state) {
          final modelId = state.pathParameters['modelId'] ?? '';
          final category = state.pathParameters['category'] ?? 'lifestyle';
          return _buildSmoothPage(
            state: state,
            child: CategoryHubScreen(modelId: modelId, category: category),
          );
        },
      ),
      GoRoute(
        path: '/model/:modelId/:category/photos',
        pageBuilder: (context, state) {
          final modelId = state.pathParameters['modelId'] ?? '';
          final category = state.pathParameters['category'] ?? 'lifestyle';
          return _buildSmoothPage(
            state: state,
            child: PhotoGalleryScreen(modelId: modelId, category: category),
          );
        },
      ),
      GoRoute(
        path: '/model/:modelId/:category/videos',
        pageBuilder: (context, state) {
          final modelId = state.pathParameters['modelId'] ?? '';
          final category = state.pathParameters['category'] ?? 'lifestyle';
          return _buildSmoothPage(
            state: state,
            child: VideoPlayerScreen(modelId: modelId, category: category),
          );
        },
      ),
    ],
  );
});