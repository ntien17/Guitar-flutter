import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/domain/auth_guard.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/auth/screens/forgot_password_screen.dart';
import '../../features/auth/screens/reset_password_screen.dart';
import '../../features/auth/screens/auth_callback_screen.dart';

import '../../features/explore/presentation/explore_screen.dart';
import '../../features/favorites/screens/search_favorites_screen.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/profile/screens/edit_profile_screen.dart';
import '../../features/reminders/screens/reminder_settings_screen.dart';
import '../../features/learning/screens/lesson_list_screen.dart';
import '../../features/learning/screens/lesson_detail_screen.dart';
import '../../app/navigation/app_shell.dart';
import '../../features/learning/screens/learning_flow_screens.dart';
import '../../features/learning/screens/lesson_player_screen.dart';
import '../../features/progress/screens/progress_stats_screen.dart';
import '../../features/chords/screens/chord_library_screen.dart';
import '../../features/songs/screens/song_catalog_screen.dart';
import '../../features/practice/screens/practice_tools_screens.dart';
import '../../features/practice/screens/metronome_screen.dart';
import '../../features/practice/screens/guided_practice_screen.dart';
import '../../features/chords/models/chord_identity.dart';
import '../../features/learning/models/lesson_content.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  // Keep imperative feature pushes in browser URL/history as well.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final homeBranchKey = GlobalKey<NavigatorState>(debugLabel: 'branch-home');
  final exploreBranchKey =
      GlobalKey<NavigatorState>(debugLabel: 'branch-explore');
  final favoritesBranchKey =
      GlobalKey<NavigatorState>(debugLabel: 'branch-favorites');
  final profileBranchKey =
      GlobalKey<NavigatorState>(debugLabel: 'branch-profile');
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (previous, next) {
    refresh.value++;
  });
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(ref.read(authControllerProvider),
        state.uri.path, state.uri.queryParameters['next']),
    routes: [
      StatefulShellRoute.indexedStack(
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(navigatorKey: homeBranchKey, routes: [
            GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
          ]),
          StatefulShellBranch(navigatorKey: exploreBranchKey, routes: [
            GoRoute(
                path: '/explore',
                builder: (context, state) => const ExploreScreen())
          ]),
          StatefulShellBranch(navigatorKey: favoritesBranchKey, routes: [
            GoRoute(
                path: '/favorites',
                builder: (context, state) => const SearchFavoritesScreen())
          ]),
          StatefulShellBranch(navigatorKey: profileBranchKey, routes: [
            GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen())
          ]),
        ],
      ),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/login',
          builder: (context, state) =>
              LoginScreen(next: state.uri.queryParameters['next'])),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/register',
          builder: (context, state) =>
              RegisterScreen(next: state.uri.queryParameters['next'])),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/forgot-password',
          builder: (context, state) => const ForgotPasswordScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/reset-password',
          builder: (context, state) => const ResetPasswordScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/auth/callback',
          builder: (context, state) => const AuthCallbackScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/lessons/:id/learn',
          builder: (context, state) =>
              LessonLearningScreen(id: state.pathParameters['id']!)),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/profile/edit',
          builder: (context, state) => const EditProfileScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/reminders',
          builder: (context, state) => const ReminderSettingsScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/lessons',
          builder: (context, state) => const LessonListScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/lessons/:id',
          builder: (context, state) =>
              LessonDetailScreen(id: state.pathParameters['id']!)),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/chords',
          builder: (context, state) => ChordLibraryScreen(
              name: state.uri.queryParameters['name'] ?? '')),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/songs',
          builder: (context, state) => const SongCatalogScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/songs/:id',
          builder: (context, state) =>
              SongCatalogScreen(id: state.pathParameters['id'])),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/exercises',
          builder: (context, state) =>
              ExerciseScreen(lessonId: state.uri.queryParameters['lesson_id'])),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/statistics',
          builder: (context, state) => const ProgressStatsScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/statistics/history',
          builder: (context, state) =>
              const ProgressStatsScreen(historyOnly: true)),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/practice',
          builder: (context, state) => const PracticeSessionScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/practice/chords',
          builder: (context, state) => const GuidedChordPracticeScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/practice/scales',
          builder: (context, state) => const FretboardLibraryScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/metronome',
          builder: (context, state) {
            final q = state.uri.queryParameters, raw = q['chords'];
            final sequence =
                raw?.split(',').map((v) => v.trim()).toList() ?? <String>[];
            if (raw != null &&
                (sequence.length < 2 ||
                    sequence.length > 12 ||
                    sequence.any((n) => ChordIdentity.parse(n) == null))) {
              return Scaffold(
                  appBar: AppBar(title: const Text('Chuỗi hợp âm chưa hợp lệ')),
                  body: Center(
                      child: TextButton(
                          onPressed: () => context.go('/chords'),
                          child: const Text('Chọn lại hợp âm'))));
            }
            final beats = int.tryParse(q['beats'] ?? '');
            return MetronomeScreen(
                practiceMode: q['practice'] == 'true',
                initialSequence: sequence,
                initialBpm: int.tryParse(q['bpm'] ?? '')?.clamp(20, 300),
                initialBeatsPerChord:
                    [2, 4, 8, 16].contains(beats) ? beats : null,
                diagrams: state.extra is List<ChordLessonBlock>
                    ? state.extra as List<ChordLessonBlock>
                    : const []);
          }),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: '/tuner',
          builder: (context, state) => const TunerScreen()),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Không tìm thấy trang')),
      body: Center(
          child: FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Về trang chủ'))),
    ),
  );
  ref.onDispose(router.dispose);
  ref.onDispose(refresh.dispose);
  return router;
});
