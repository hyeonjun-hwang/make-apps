import 'package:app_core/app_core.dart';
import 'package:app_data/app_data.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'domain/domain.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/signup_screen.dart';
import 'features/common/routes.dart';
import 'features/exercise_picker/exercise_picker_screen.dart';
import 'features/history/history_screen.dart';
import 'features/home/home_screen.dart';
import 'features/import/import_workout_screen.dart';
import 'features/settings/my_exercises_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/shell/main_shell.dart';
import 'features/splash/splash_screen.dart';
import 'features/stats/exercise_progress_screen.dart';
import 'features/stats/stats_screen.dart';
import 'features/workout/workout_screen.dart';

/// 앱 전체 화면 이동. 로그인 상태가 바뀌면 자동으로 알맞은 화면으로 보낸다.
final routerProvider = Provider<GoRouter>((ref) {
  final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final authChanges = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => authChanges.value++);

  DateTime? parseDate(GoRouterState state) {
    final raw = state.pathParameters['date'];
    if (raw == null) return null;
    try {
      return DateUtil.parseDateKey(raw);
    } on FormatException {
      return null;
    }
  }

  /// 날짜가 틀렸거나 미래면 홈으로.
  String? guardDate(BuildContext context, GoRouterState state) {
    final date = parseDate(state);
    if (date == null) return AppRoutes.home;
    if (DateUtil.isAfterDay(date, ref.read(todayProvider))) {
      return AppRoutes.home;
    }
    return null;
  }

  final router = GoRouter(
    navigatorKey: rootKey,
    initialLocation: AppRoutes.splash,
    refreshListenable: authChanges,
    redirect: (context, state) =>
        authRedirect(ref.read(authControllerProvider), state.matchedLocation),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.signup,
        builder: (context, state) => const SignupScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.history,
                builder: (context, state) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.stats,
                builder: (context, state) => const StatsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      // 아래는 탭 위로 쌓이는 화면(루트 네비게이터).
      GoRoute(
        path: '/workout/:date',
        redirect: guardDate,
        builder: (context, state) => WorkoutScreen(
          date: parseDate(state)!,
          openPicker: state.uri.queryParameters['pick'] == '1',
        ),
      ),
      GoRoute(
        path: '/workout/:date/pick',
        redirect: guardDate,
        builder: (context, state) =>
            ExercisePickerScreen(date: parseDate(state)!),
      ),
      GoRoute(
        path: '/workout/:date/import',
        redirect: guardDate,
        builder: (context, state) => ImportWorkoutScreen(
          targetDate: parseDate(state)!,
          returnToWorkout: state.uri.queryParameters['return'] == '1',
        ),
      ),
      GoRoute(
        path: '/stats/exercise/:exerciseId',
        builder: (context, state) => ExerciseProgressScreen(
          exerciseId: state.pathParameters['exerciseId']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.myExercises,
        builder: (context, state) => const MyExercisesScreen(),
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    authChanges.dispose();
  });
  return router;
});

/// 로그인 상태에 따른 이동 규칙.
/// - 처음 불러오는 중: 시작 화면(로그인·가입 화면에 있으면 그대로 둔다)
/// - 로그인 안 됨: 로그인·가입 화면만
/// - 로그인 됨: 시작·로그인·가입 화면에서 홈으로
@visibleForTesting
String? authRedirect(AsyncValue<AuthUser?> auth, String location) {
  const authPages = {AppRoutes.login, AppRoutes.signup};
  if (auth.isLoading && !auth.hasValue) {
    if (authPages.contains(location) || location == AppRoutes.splash) {
      return null;
    }
    return AppRoutes.splash;
  }
  final signedIn = auth.hasValue && auth.value != null;
  if (!signedIn) {
    return authPages.contains(location) ? null : AppRoutes.login;
  }
  if (authPages.contains(location) || location == AppRoutes.splash) {
    return AppRoutes.home;
  }
  return null;
}
