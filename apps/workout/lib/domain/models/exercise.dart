import 'enums.dart';

/// 운동 종목(기본 종목 또는 내가 만든 종목).
class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.bodyPart,
    required this.recordType,
    required this.isCustom,
    this.isHidden = false,
  });

  final String id;
  final String name;
  final BodyPart bodyPart;
  final RecordType recordType;

  /// 내가 만든 종목("내 종목" 표시)
  final bool isCustom;
  final bool isHidden;

  @override
  bool operator ==(Object other) =>
      other is Exercise &&
      other.id == id &&
      other.name == name &&
      other.bodyPart == bodyPart &&
      other.recordType == recordType &&
      other.isCustom == isCustom &&
      other.isHidden == isHidden;

  @override
  int get hashCode =>
      Object.hash(id, name, bodyPart, recordType, isCustom, isHidden);

  @override
  String toString() => 'Exercise($name, ${bodyPart.wire}, ${recordType.wire})';
}
