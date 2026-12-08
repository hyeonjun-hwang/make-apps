/// 앱 전체에서 쓰는 공통 에러. 화면은 이 타입만 보고 메시지를 고른다.
sealed class AppException implements Exception {
  const AppException(this.message, {this.cause});

  /// 사용자에게 보여 줘도 되는 한국어 메시지.
  final String message;

  /// 원래 발생한 에러(로그용).
  final Object? cause;

  @override
  String toString() =>
      '$runtimeType: $message${cause == null ? '' : ' ($cause)'}';
}

/// 인터넷 연결 문제 또는 서버에 닿지 못함.
class NetworkException extends AppException {
  const NetworkException({super.cause}) : super('인터넷 연결을 확인해 주세요');
}

/// 로그인이 필요하거나 세션이 만료됨 (HTTP 401).
class UnauthorizedException extends AppException {
  const UnauthorizedException({super.cause}) : super('다시 로그인해 주세요');
}

/// 입력값이 잘못됨 (HTTP 400/409/422 등).
class ValidationException extends AppException {
  const ValidationException(super.message, {super.cause});
}

/// 서버 오류 (HTTP 5xx 등).
class ServerException extends AppException {
  const ServerException({this.statusCode, super.cause})
    : super('잠시 후 다시 시도해 주세요');

  final int? statusCode;
}

/// 분류되지 않은 에러.
class UnknownException extends AppException {
  const UnknownException({super.cause}) : super('알 수 없는 오류가 발생했어요');
}
