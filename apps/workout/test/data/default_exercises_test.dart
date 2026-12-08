import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:workout/data/local/default_exercises.dart';
import 'package:workout/domain/domain.dart';

import 'test_helpers.dart';

void main() {
  test('기본 종목은 54개이고 id가 겹치지 않는다', () {
    expect(defaultExercises, hasLength(54));
    expect(defaultExercises.map((e) => e.id).toSet(), hasLength(54));
    expect(defaultExercises.every((e) => !e.isCustom), isTrue);
  });

  test('DB 시드 SQL(0001_workout.sql)과 id·이름·부위·기록 방식이 정확히 같다', () {
    // §9: 정본은 db/migrations(apps/backend 것을 바이트 그대로 복사). 아직 없으면 옛 위치.
    final file = [
      File('../../db/migrations/0001_workout.sql'),
      File('../backend/migrations/0001_workout.sql'),
    ].firstWhere((f) => f.existsSync());
    final sql = file.readAsStringSync();
    final rows = RegExp(
      r"\('(e0000000-[0-9a-f-]+)',\s*NULL,\s*'([^']+)',\s*'(\w+)',\s*'(\w+)'",
    ).allMatches(sql).toList();
    expect(rows, hasLength(54));
    for (var i = 0; i < rows.length; i++) {
      final m = rows[i];
      final e = defaultExercises[i];
      expect(
        (e.id, e.name, e.bodyPart.wire, e.recordType.wire),
        (m[1], m[2], m[3], m[4]),
        reason: '${i + 1}번째 종목',
      );
    }
  });

  test('새 폰 DB에 기본 종목 54개가 dirty 아님으로 들어간다', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    final rows = await db.select(db.exercises).get();
    expect(rows, hasLength(54));
    expect(
      rows.every((r) => !r.isCustom && !r.isDirty && !r.syncRejected),
      isTrue,
    );
    expect(
      rows.first.updatedAtMs,
      DateTime.utc(2026, 11, 2).millisecondsSinceEpoch,
    );
    final bench = rows.firstWhere((r) => r.id == benchId);
    expect(BodyPart.fromWire(bench.bodyPart), BodyPart.chest);
    expect((await db.readSyncState()).pullCursor, 0);
  });
}
