import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/admin/data/admin_repository.dart';
import '../../features/admin/presentation/admin_login_screen.dart';
import '../../features/directory/data/model_repository.dart';
import '../../features/directory/presentation/category_hub_screen.dart';
import '../../features/directory/presentation/home_screen.dart';
import '../../features/directory/presentation/model_profile_screen.dart';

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
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final location = state.matchedLocation;

      // Protect /only-admin behind admin authentication
      if (location == '/only-admin') {
        final isAdminAuthed = ref.read(adminAuthProvider).isAuthenticated;
        if (!isAdminAuthed) {
          return '/only-admin/login';
        }
      } else if (location == '/only-admin/login') {
        final isAdminAuthed = ref.read(adminAuthProvider).isAuthenticated;
        if (isAdminAuthed) {
          return '/only-admin';
        }
      }

      if (location.startsWith('/model/')) {
        final isVerified = ref.read(ageVerifiedProvider);
        if (!isVerified) {
          return '/';
        }
        final modelId = state.pathParameters['modelId'] ?? '';
        if (!ModelRepository.isValidModelId(modelId)) {
          return '/';
        }
        final category = state.pathParameters['category'];
        if (category != null && !ModelRepository.isValidCategory(category)) {
          return '/model/${Uri.encodeComponent(modelId)}';
        }
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/only-admin',
        pageBuilder: (context, state) =>
            _buildSmoothPage(
              state: state,
              child: Scaffold(
                appBar: AppBar(title: const Text('Admin')),
                body: const Center(child: Text('Admin dashboard')),
              ),
            ),
      ),
      GoRoute(
        path: '/only-admin/login',
        pageBuilder: (context, state) =>
            _buildSmoothPage(state: state, child: const AdminLoginScreen()),
      ),
      GoRoute(
        path: '/only-admin',
        pageBuilder: (context, state) =>
            _buildSmoothPage(
              state: state,
              child: Scaffold(
                appBar: AppBar(title: const Text('Admin')),
                body: const Center(child: Text('Admin dashboard')),
              ),
            ),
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
          final category = state.pathParameters['category'] ?? '';
          return _buildSmoothPage(
            state: state,
            child: Scaffold(
              appBar: AppBar(title: Text('Photos ($category)')),
              body: Center(
                child: Text('Photo Gallery for $modelId - $category'),
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '/model/:modelId/:category/videos',
        pageBuilder: (context, state) {
          final modelId = state.pathParameters['modelId'] ?? '';
          final category = state.pathParameters['category'] ?? '';
          return _buildSmoothPage(
            state: state,
            child: Scaffold(
              appBar: AppBar(title: Text('Videos ($category)')),
              body: Center(
                child: Text('Video Player for $modelId - $category'),
              ),
            ),
          );
        },
      ),
    ],
  );
});
