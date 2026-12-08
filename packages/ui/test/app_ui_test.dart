import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {Color seed = AppColors.defaultSeed}) => MaterialApp(
  theme: AppTheme.light(seedColor: seed),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  test('AppTheme은 브랜드색에서 색 체계를 만든다', () {
    final theme = AppTheme.light(seedColor: const Color(0xFFE8590C));
    expect(theme.useMaterial3, isTrue);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
    expect(
      theme.colorScheme.primary,
      isNot(AppTheme.light().colorScheme.primary),
    );
  });

  testWidgets('AppButton은 누르면 콜백을 부르고, 로딩 중엔 막는다', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(AppButton(label: '저장', onPressed: () => taps++)),
    );
    await tester.tap(find.text('저장'));
    expect(taps, 1);

    await tester.pumpWidget(
      _wrap(AppButton(label: '저장', onPressed: () => taps++, isLoading: true)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    expect(taps, 1);
  });

  testWidgets('EmptyState는 제목·설명·버튼을 보여 준다', (tester) async {
    await tester.pumpWidget(
      _wrap(
        EmptyState(
          icon: Icons.inbox_outlined,
          title: '아직 기록이 없어요',
          description: '첫 기록을 남겨 보세요',
          action: AppButton(label: '추가', onPressed: () {}),
        ),
      ),
    );
    expect(find.text('아직 기록이 없어요'), findsOneWidget);
    expect(find.text('첫 기록을 남겨 보세요'), findsOneWidget);
    expect(find.text('추가'), findsOneWidget);
  });

  testWidgets('AppCard는 onTap을 부른다', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(AppCard(onTap: () => tapped = true, child: const Text('카드'))),
    );
    await tester.tap(find.text('카드'));
    expect(tapped, isTrue);
  });
}
