import 'package:flutter_test/flutter_test.dart';
import 'package:id_photo_batch_studio/models/photo_template.dart';

void main() {
  test('3x4 cm at 300 DPI resolves to print pixels', () {
    final template = PhotoTemplate.presets[1];
    expect(template.pixelWidth, 354);
    expect(template.pixelHeight, 472);
  });

  test('copyWith keeps unchanged template values', () {
    final original = PhotoTemplate.presets[1];
    final changed = original.copyWith(eyeLineFraction: 0.4);
    expect(changed.widthCm, original.widthCm);
    expect(changed.heightCm, original.heightCm);
    expect(changed.eyeLineFraction, 0.4);
  });
}
