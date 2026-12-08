/// 앱 실행 환경.
enum AppEnvironment { dev, prod }

/// 빌드 시점에 주입되는 환경변수.
///
/// 앱의 `.env` 파일을 `flutter run --dart-define-from-file=.env` 로 넘기면
/// [Env.fromEnvironment] 가 값을 읽는다. 앱 바이너리에 그대로 들어가므로
/// **비밀값(DB 주소, 비밀 키)은 절대 넣지 않는다.** 공개돼도 되는 주소만 둔다.
class Env {
  const Env({
    required this.environment,
    required this.neonAuthUrl,
    this.dataApiUrl = '',
    this.apiBaseUrl = '',
    this.privacyPolicyUrl = '',
  });

  /// `--dart-define-from-file` 로 주입된 값을 읽는다.
  factory Env.fromEnvironment() {
    const rawEnv = String.fromEnvironment('APP_ENV', defaultValue: 'dev');
    return Env(
      environment: AppEnvironment.values.firstWhere(
        (e) => e.name == rawEnv,
        orElse: () => AppEnvironment.dev,
      ),
      neonAuthUrl: const String.fromEnvironment('NEON_AUTH_URL'),
      dataApiUrl: const String.fromEnvironment('DATA_API_URL'),
      apiBaseUrl: const String.fromEnvironment('API_BASE_URL'),
      privacyPolicyUrl: const String.fromEnvironment('PRIVACY_POLICY_URL'),
    );
  }

  final AppEnvironment environment;

  /// Neon Auth 주소. 예: `https://ep-xxx.neonauth.<region>.aws.neon.tech/neondb/auth`
  final String neonAuthUrl;

  /// Neon Data API(PostgREST 호환) 주소.
  /// 예: `https://<ep>.apirest.c-3.ap-southeast-1.aws.neon.tech/neondb/rest/v1`
  final String dataApiUrl;

  /// 공용 백엔드 주소. **지금은 사용 안 함**(별도 서버 보류). 선택값으로 남겨 둔다.
  final String apiBaseUrl;

  /// 개인정보처리방침 주소(Notion·GitHub Pages 등 공개 페이지).
  /// 비어 있으면 설정 화면에서 링크를 숨긴다(필수 값 아님 → [missingKeys]에 넣지 않음).
  final String privacyPolicyUrl;

  bool get isProd => environment == AppEnvironment.prod;

  /// 비어 있는 필수 값의 이름 목록. 앱 시작 시 확인용.
  List<String> get missingKeys => [
    if (dataApiUrl.isEmpty) 'DATA_API_URL',
    if (neonAuthUrl.isEmpty) 'NEON_AUTH_URL',
  ];
}
