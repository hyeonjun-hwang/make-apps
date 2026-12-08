// 선택적 구현 증빙: --dart-define=IMPL_SHOTS=<출력 폴더>
// 실제 앱/라우터를 가짜 데이터로 렌더링한다. PNG는 저장소 밖에만 저장한다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout/app.dart';
import 'package:workout/domain/domain.dart';

import '../fakes/test_harness.dart';

void main() {
  const output = String.fromEnvironment('IMPL_SHOTS');
  if (output.isEmpty) return;
  for (final state in [
    's8-today',
    's8-yesterday',
    's8-zero',
    's8-empty',
    's9-value',
    's9-hidden',
    's9-info',
  ]) {
    testWidgets('구현 캡처 $state', (tester) async {
      // Flutter test의 Ahem 대신 실제 한글 글꼴. 제품 폰트 설정은 바꾸지 않는다.
      await tester.runAsync(() async {
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
        final bytes = await File('/System/Library/Fonts/AppleSDGothicNeo.ttc')
            .readAsBytes();
        for (final family in ['Roboto', 'Ahem']) {
          final loader = FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(bytes)));
          await loader.load();
        }
      });
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final deps = TestDeps(now: DateTime(2026, 12, 8, 9, 41));
      final empty = state == 's8-empty';
      deps.stats.streak = StreakStats(
        streakDays: switch (state) {
          's8-today' => 5,
          's8-yesterday' => 4,
          _ => 0,
        },
        workedToday: state == 's8-today',
        hasAnyWorkout: !empty,
      );
      deps.stats.weekStats = WeekStats(
        weekStart: DateTime(2026, 12, 7),
        workoutDays: empty ? 0 : 3,
        totalVolumeKg: empty ? 0 : 14545,
        previousWeekVolumeKg: empty ? 0 : 13345,
      );
      if (!empty) {
        deps.stats.statsList = [
          ExerciseStatsItem(
            exercise: TestExercises.bench,
            lastDate: DateTime(2026, 12, 8),
            bestWeightKg: 60,
          ),
        ];
        deps.stats.weeklyCounts = [
          for (var i = 0; i < 8; i++)
            WeeklyCount(
              weekStart: DateTime(2026, 10, 19 + i * 7),
              workoutDays: [2, 3, 2, 4, 3, 3, 5, 3][i],
            ),
        ];
      }
      deps.stats.progress = (query) {
        if (state == 's9-hidden') {
          // 모든 완료 세트가 13회: 실제 계산 경로에서도 1RM 후보가 없다.
          return StatsCalculator.exerciseProgress(
            [
              for (var i = 0; i < 4; i++)
                WorkoutDay(
                  id: 'w$i',
                  date: DateTime(2026, 11, 10 + i * 7),
                  entries: [
                    WorkoutExerciseEntry(
                      id: 'e$i',
                      position: 0,
                      exercise: TestExercises.bench,
                      sets: [
                        WorkoutSet(
                          id: 's$i',
                          position: 0,
                          weightKg: 45 + i * 5.0,
                          reps: 13,
                          isCompleted: true,
                        ),
                      ],
                    ),
                  ],
                ),
            ],
            TestExercises.bench,
            period: query.period,
            metric: query.metric,
            today: DateTime(2026, 12, 8),
          );
        }
        return ExerciseProgress(
          exercise: TestExercises.bench,
          points: [
            for (var i = 0; i < 4; i++)
              ProgressPoint(
                date: DateTime(2026, 11, 10 + i * 7),
                value: 45 + i * 5.0,
              ),
          ],
          history: [
            ExerciseHistoryItem(
              date: DateTime(2026, 12, 8),
              sets: const [
                WorkoutSet(
                  id: 's',
                  position: 0,
                  weightKg: 60,
                  reps: 5,
                  isCompleted: true,
                ),
              ],
            ),
          ],
          best: PersonalRecord(
            date: DateTime(2026, 12, 8),
            reps: 5,
            weightKg: 60,
          ),
          estimatedOneRepMax: EstimatedOneRepMax(
            valueKg: 57.5 * (1 + 8 / 30),
            weightKg: 57.5,
            reps: 8,
            date: DateTime(2026, 11, 28),
          ),
        );
      };
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: ProviderScope(
            overrides: deps.overrides,
            child: const WorkoutApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (state.startsWith('s8')) {
        await tester.tap(find.text('통계'));
      } else {
        router(tester).push('/stats/exercise/e-bench');
      }
      await tester.pumpAndSettle();
      if (state == 's9-hidden') {
        expect(find.byKey(const Key('orm-value')), findsNothing);
        expect(find.text('60kg×13'), findsOneWidget);
      }
      if (state == 's9-info') {
        await tester.tap(find.byTooltip('예상 최대 무게 설명 보기'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 3);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(output).create(recursive: true);
        await File('$output/$state.png')
            .writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
