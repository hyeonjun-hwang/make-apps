/// 로그인·회원가입 입력 검사. 문구는 화면에 그대로 보여 준다.
abstract final class AuthValidators {
  static const minPasswordLength = 8;
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static bool isValidEmail(String value) => _email.hasMatch(value.trim());

  static bool isValidPassword(String value) =>
      value.length >= minPasswordLength;

  /// 비어 있으면 아직 입력 전이라 오류를 보여 주지 않는다.
  static String? emailError(String value) =>
      value.trim().isEmpty || isValidEmail(value) ? null : '이메일 형식을 확인해 주세요';

  static String? passwordError(String value) =>
      value.isEmpty || isValidPassword(value) ? null : '비밀번호는 8자 이상이어야 해요';

  static String? confirmError(String password, String confirm) =>
      confirm.isEmpty || confirm == password ? null : '비밀번호가 일치하지 않아요';

  static bool canSignUp({
    required String email,
    required String password,
    required String confirm,
  }) => isValidEmail(email) && isValidPassword(password) && password == confirm;
}
