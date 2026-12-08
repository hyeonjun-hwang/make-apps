import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/features/splash/splash_screen.dart';

void main() {
  testWidgets('AppLogo는 런처 아이콘 PNG를 둥근 사각형으로 보여 준다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: AppLogo())),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, AppLogo.asset);
    expect(find.byType(ClipRRect), findsOneWidget);
    expect(
      tester.getSize(find.byType(AppLogo)),
      const Size.square(AppLogo.size),
    );
    expect(find.bySemanticsLabel('헬스크크 로고'), findsOneWidget);
  });

  test('로고 PNG가 에셋으로 등록되어 있다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final data = await rootBundle.load(AppLogo.asset);
    expect(data.lengthInBytes, greaterThan(0));
  });
}
