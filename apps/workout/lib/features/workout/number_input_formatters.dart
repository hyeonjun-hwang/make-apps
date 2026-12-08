import 'package:flutter/services.dart';

import '../../domain/domain.dart';

/// kg 입력칸: 숫자와 소수점 2자리까지, 0~999.75만 들어간다(음수·1000 이상은 입력 자체가 안 됨).
/// 0.25 단위 검사는 입력이 끝난 뒤([SetRules.isValidWeight])에 한다. 예: 42.2 → 42.25로 고치는 중일 수 있음.
class WeightInputFormatter extends TextInputFormatter {
  const WeightInputFormatter();

  static final _pattern = RegExp(r'^\d{0,3}(\.\d{0,2})?$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // 일부 키패드는 소수점으로 쉼표를 보낸다.
    final text = newValue.text.replaceAll(',', '.');
    if (text.isEmpty) return newValue.copyWith(text: text);
    if (!_pattern.hasMatch(text) || text == '.') return oldValue;
    final value = double.tryParse(text.endsWith('.') ? '${text}0' : text);
    if (value == null || value > SetRules.maxWeightKg) return oldValue;
    return newValue.copyWith(text: text);
  }
}

/// 횟수 입력칸: 1~999 정수만 들어간다.
class RepsInputFormatter extends TextInputFormatter {
  const RepsInputFormatter();

  static final _pattern = RegExp(r'^[1-9]\d{0,2}$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty || _pattern.hasMatch(newValue.text)) {
      return newValue;
    }
    return oldValue;
  }
}

/// 입력칸 글자 → kg. 비었으면 null.
double? parseWeightInput(String text) {
  final t = text.trim().replaceAll(',', '.');
  if (t.isEmpty || t == '.') return null;
  return double.tryParse(t.endsWith('.') ? '${t}0' : t);
}

/// 입력칸 글자 → 횟수. 비었으면 null.
int? parseRepsInput(String text) {
  final t = text.trim();
  return t.isEmpty ? null : int.tryParse(t);
}

/// kg → 입력칸 글자. `42.5` → `42.5`, `40.0` → `40`, null → ``.
String formatWeightInput(double? kg) {
  if (kg == null) return '';
  var text = kg.toStringAsFixed(2);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  if (text.endsWith('.')) text = text.substring(0, text.length - 1);
  return text;
}

String formatRepsInput(int? reps) => reps == null ? '' : '$reps';
