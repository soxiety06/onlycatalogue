import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/data/admin_repository.dart';
import '../../features/admin/presentation/admin_login_screen.dart';
import '../../features/admin/presentation/admin_shell_screen.dart';
import '../../features/directory/presentation/home_screen.dart';
import '../../features/directory/presentation/model_profile_screen.dart';
import '../../features/media/presentation/photo_gallery_screen.dart';
import '../../features/media/presentation/video_player_screen.dart';
import '../widgets/visitor_presence_tracker.dart';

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
  String? trackedLabel,
  bool trackPresence = true,
}) {
  final wrappedChild = trackPresence
      ? VisitorPresenceTracker(
          currentPath: state.uri.path,
          pageLabel: trackedLabel,
          child: child,
        )
      : child;

  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: wrappedChild,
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
  GoRouter.optionURLReflectsImperativeAPIs = true;

  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final location = state.matchedLocation;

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

      if (location.startsWith('/creator/') || location.startsWith('/model/')) {
        final slug = (state.pathParameters['slug'] ??
                state.pathParameters['modelId'] ??
                '')
            .trim();
        if (slug.isEmpty) {
          return '/';
        }
      }

      return null;
    },
    errorBuilder: (context, state) => const HomeScreen(),
    routes: [
      GoRoute(
        path: '/only-admin',
        pageBuilder: (context, state) => _buildSmoothPage(
          state: state,
          trackPresence: false,
          child: const AdminShellScreen(),
        ),
      ),
      GoRoute(
        path: '/only-admin/login',
        pageBuilder: (context, state) => _buildSmoothPage(
          state: state,
          trackPresence: false,
          child: const AdminLoginScreen(),
        ),
      ),
      GoRoute(
        path: '/',
        name: 'directory',
        pageBuilder: (context, state) => _buildSmoothPage(
          state: state,
          trackedLabel: 'Creator Directory (Home)',
          child: const HomeScreen(),
        ),
      ),
      GoRoute(
        path: '/creator/:slug',
        name: 'creatorProfile',
        pageBuilder: (context, state) {
          final slug = state.pathParameters['slug'] ?? '';
          return _buildSmoothPage(
            state: state,
            trackedLabel: '@$slug • Profile',
            child: ModelProfileScreen(modelId: slug),
          );
        },
        routes: [
          GoRoute(
            path: 'photos',
            name: 'creatorPhotos',
            pageBuilder: (context, state) {
              final slug = state.pathParameters['slug'] ?? '';
              return _buildSmoothPage(
                state: state,
                trackedLabel: '@$slug • Photo Gallery',
                child: PhotoGalleryScreen(modelId: slug, category: 'all'),
              );
            },
          ),
          GoRoute(
            path: 'videos',
            name: 'creatorVideos',
            pageBuilder: (context, state) {
              final slug = state.pathParameters['slug'] ?? '';
              return _buildSmoothPage(
                state: state,
                trackedLabel: '@$slug • Video Player',
                child: VideoPlayerScreen(modelId: slug, category: 'all'),
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: '/model/:modelId',
        redirect: (context, state) {
          final id = state.pathParameters['modelId'] ?? '';
          return '/creator/${Uri.encodeComponent(id)}';
        },
      ),
      GoRoute(
        path: '/model/:modelId/:category/photos',
        redirect: (context, state) {
          final id = state.pathParameters['modelId'] ?? '';
          return '/creator/${Uri.encodeComponent(id)}/photos';
        },
      ),
      GoRoute(
        path: '/model/:modelId/:category/videos',
        redirect: (context, state) {
          final id = state.pathParameters['modelId'] ?? '';
          return '/creator/${Uri.encodeComponent(id)}/videos';
        },
      ),
    ],
  );
});