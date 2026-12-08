/// 운동 부위.
enum BodyPart {
  chest('chest', '가슴'),
  back('back', '등'),
  legs('legs', '하체'),
  shoulders('shoulders', '어깨'),
  arms('arms', '팔'),
  abs('abs', '복근'),
  other('other', '기타');

  const BodyPart(this.wire, this.label);

  /// 서버 값
  final String wire;

  /// 화면 문구
  final String label;

  /// 모르는 값은 [other].
  static BodyPart fromWire(String value) => BodyPart.values.firstWhere(
    (e) => e.wire == value,
    orElse: () => BodyPart.other,
  );
}

/// 기록 방식.
enum RecordType {
  weightReps('weight_reps', '무게 × 횟수'),
  repsOnly('reps_only', '횟수만');

  const RecordType(this.wire, this.label);

  final String wire;
  final String label;

  /// 모르는 값은 [weightReps].
  static RecordType fromWire(String value) => RecordType.values.firstWhere(
    (e) => e.wire == value,
    orElse: () => RecordType.weightReps,
  );
}
