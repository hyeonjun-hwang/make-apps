import 'package:app_core/app_core.dart';
import 'package:uuid/uuid.dart';

/// workout id(UUID v5) 고정 네임스페이스. 절대 바꾸지 않는다.
const workoutIdNamespace = 'a3c1e6f0-7d2b-4e59-8b1a-0c9d4e2f6a71';

/// 사용자·날짜당 workout id. 두 기기가 같은 날짜를 따로 만들어도 같은 id가 된다.
String workoutIdFor(String userId, DateTime date) =>
    const Uuid().v5(workoutIdNamespace, '$userId|${DateUtil.toDateKey(date)}');
