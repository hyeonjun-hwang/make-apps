import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/app.dart';

import 'fakes/test_harness.dart';

void main() {
  testWidgets('앱이 브랜드색 테마로 뜨고 로그인한 사용자는 홈 탭을 본다', (tester) async {
    await pumpApp(tester);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(
      app.theme!.colorScheme.primary,
      ColorScheme.fromSeed(seedColor: workoutBrandColor).primary,
    );
    expect(currentPath(tester), '/home');
    for (final tab in ['홈', '기록', '통계', '설정']) {
      expect(find.text(tab), findsOneWidget);
    }
  });

  testWidgets('하단 탭으로 화면을 옮겨 다닌다', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/history');

    await tester.tap(find.text('통계'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/stats');

    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/settings');

    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    expect(currentPath(tester), '/home');
  });
}
