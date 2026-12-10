import 'package:id_photo_batch_studio/models/photo_template.dart';

void main() {
  final photo34 = PhotoTemplate.presets[1];
  if (photo34.pixelWidth != 354 || photo34.pixelHeight != 472) {
    throw StateError('3x4 cm at 300 DPI must be 354x472 pixels.');
  }

  final custom = photo34.copyWith(widthCm: 5, heightCm: 7);
  if (custom.pixelWidth != 591 || custom.pixelHeight != 827) {
    throw StateError('Custom size conversion failed.');
  }

  print('Template sanity checks passed.');
}
