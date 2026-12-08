# app_ui

모든 앱이 공유하는 디자인 시스템. 앱은 **브랜드색(seed) 하나만** 정하고 나머지는 여기서 가져다 쓴다.

- `AppTheme.light(seedColor: ...)` — 앱 전체 테마
- `AppColors`, `AppSpacing`, `AppRadius`, `AppSize`, `AppTypography` — 색·간격·크기·글꼴 규칙
- `AppButton`, `AppCard`, `EmptyState` — 공통 위젯

새 공통 위젯은 `lib/src/widgets/`에 만들고 `lib/app_ui.dart`에서 export 한다. 한 앱에서만 쓰는 위젯은 그 앱 안에 둔다.
