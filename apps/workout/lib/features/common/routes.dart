import 'package:app_core/app_core.dart';

/// 화면 주소 모음. 화면에서는 문자열을 직접 쓰지 않고 이 함수를 쓴다.
abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const signup = '/signup';
  static const home = '/home';
  static const history = '/history';
  static const stats = '/stats';
  static const settings = '/settings';
  static const myExercises = '/settings/exercises';

  /// S5. [pick]이면 열자마자 종목 선택(S6)을 띄운다.
  static String workout(DateTime date, {bool pick = false}) =>
      '/workout/${DateUtil.toDateKey(date)}${pick ? '?pick=1' : ''}';

  /// S6.
  static String pick(DateTime date) =>
      '/workout/${DateUtil.toDateKey(date)}/pick';

  /// S7. [returnToWorkout]이면 S5에서 연 것이라 불러온 뒤 그냥 닫는다.
  static String importWorkout(DateTime date, {bool returnToWorkout = false}) =>
      '/workout/${DateUtil.toDateKey(date)}/import'
      '${returnToWorkout ? '?return=1' : ''}';

  /// S9.
  static String exerciseProgress(String exerciseId) =>
      '/stats/exercise/$exerciseId';
}
