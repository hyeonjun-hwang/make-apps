import 'package:app_ui/app_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: Center(child: child)),
);

/// [onPressed]에 BuildContext를 넘겨주는 버튼.
Widget _launcher(void Function(BuildContext) onPressed) => _wrap(
  Builder(
    builder: (context) => TextButton(
      onPressed: () => onPressed(context),
      child: const Text('열기'),
    ),
  ),
);

void main() {
  group('showConfirmDialog', () {
    testWidgets('확인을 누르면 true', (tester) async {
      bool? result;
      await tester.pumpWidget(
        _launcher((context) async {
          result = await showConfirmDialog(
            context,
            title: '삭제할까요?',
            message: '되돌릴 수 없어요',
            confirmLabel: '삭제',
            destructive: true,
          );
        }),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      expect(find.text('삭제할까요?'), findsOneWidget);
      expect(find.text('되돌릴 수 없어요'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final context = tester.element(find.byType(FilledButton));
      expect(
        button.style?.backgroundColor?.resolve({}),
        Theme.of(context).colorScheme.error,
      );

      await tester.tap(find.text('삭제'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(find.text('삭제할까요?'), findsNothing);
    });

    testWidgets('취소나 바깥을 누르면 false', (tester) async {
      final results = <bool>[];
      await tester.pumpWidget(
        _launcher((context) async {
          results.add(await showConfirmDialog(context, title: '나갈까요?'));
        }),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(results, [false, false]);
    });
  });

  testWidgets('showUndoSnackBar는 실행 취소를 부르고 시간이 지나면 닫힌다', (tester) async {
    var undone = 0;
    await tester.pumpWidget(
      _launcher(
        (context) => showUndoSnackBar(
          context,
          message: '세트를 삭제했어요',
          onUndo: () => undone++,
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('세트를 삭제했어요'), findsOneWidget);
    await tester.tap(find.text('실행 취소'));
    await tester.pumpAndSettle();
    expect(undone, 1);

    // 다시 띄우고 가만히 두면 5초 뒤 닫힌다.
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('세트를 삭제했어요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('세트를 삭제했어요'), findsNothing);
  });

  testWidgets('LoadingView는 진행 표시를 보여 준다', (tester) async {
    await tester.pumpWidget(_wrap(const LoadingView()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('ErrorView는 문구와 다시 시도 버튼을 보여 준다', (tester) async {
    var retried = false;
    await tester.pumpWidget(
      _wrap(ErrorView(message: '불러오지 못했어요', onRetry: () => retried = true)),
    );
    expect(find.text('불러오지 못했어요'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    expect(retried, isTrue);

    await tester.pumpWidget(_wrap(const ErrorView(message: '오류')));
    expect(find.text('다시 시도'), findsNothing);
  });

  testWidgets('SectionHeader는 제목과 trailing을 보여 준다', (tester) async {
    await tester.pumpWidget(
      _wrap(
        SectionHeader(
          title: '이번 달',
          trailing: TextButton(onPressed: () {}, child: const Text('전체')),
        ),
      ),
    );
    expect(find.text('이번 달'), findsOneWidget);
    expect(find.text('전체'), findsOneWidget);
  });
}
