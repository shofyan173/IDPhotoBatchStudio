import 'dart:io';
import 'dart:typed_data';

import 'package:face_detection_tflite/face_detection_tflite.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../models/photo_job.dart';
import '../models/photo_template.dart';

class PhotoProcessor {
  FaceDetector? _detector;

  Future<void> initialize() async {
    _detector ??= await FaceDetector.create(
      model: FaceDetectionModel.backCamera,
      withSegmentation: true,
      minScore: 0.65,
      minFacePresenceConfidence: 0.45,
    );
  }

  Future<void> dispose() async {
    await _detector?.dispose();
    _detector = null;
  }

  Future<String> process({
    required PhotoJob job,
    required PhotoTemplate template,
    required String outputDirectory,
  }) async {
    await initialize();
    final bytes = await File(job.inputPath).readAsBytes();
    final detector = _detector!;
    final faces = await detector.detectFacesFromBytes(
      bytes,
      mode: FaceDetectionMode.standard,
    );

    if (faces.isEmpty) {
      throw const FormatException('Wajah tidak terdeteksi. Periksa manual.');
    }
    faces.sort((a, b) => (b.boundingBox.width * b.boundingBox.height)
        .compareTo(a.boundingBox.width * a.boundingBox.height));

    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const FormatException('Format gambar tidak dapat dibaca.');
    }
    var source = img.bakeOrientation(decoded);
    if (template.replaceBackground) {
      source = await _replaceBackground(
        source, bytes, detector, template.backgroundColor,
      );
    }

    final faceBox = faces.first.boundingBox;
    final eyeLeft = faces.first.landmarks.leftEye;
    final eyeRight = faces.first.landmarks.rightEye;
    final eyeY = eyeLeft != null && eyeRight != null
        ? (eyeLeft.y + eyeRight.y) / 2
        : faceBox.topLeft.y + faceBox.height * 0.42;

    final aspect = template.widthCm / template.heightCm;
    final headFraction = (job.manualHeadHeight ??
            template.headHeightFraction).clamp(0.35, 0.78).toDouble();
    final eyeFraction = (job.manualEyeLine ??
            template.eyeLineFraction).clamp(0.20, 0.60).toDouble();
    final centerFraction = (job.manualCenterX ??
            template.centerXFraction).clamp(0.20, 0.80).toDouble();

    var cropHeight = (faceBox.height / headFraction).round();
    cropHeight = cropHeight.clamp(1, source.height).toInt();
    var cropWidth = (cropHeight * aspect).round();
    if (cropWidth > source.width) {
      cropWidth = source.width;
      cropHeight = (cropWidth / aspect).round().clamp(1, source.height).toInt();
    }

    final faceCenterX = faceBox.topLeft.x + faceBox.width / 2;
    final desiredCenterX = faceCenterX + (centerFraction - 0.5) * cropWidth;
    final cropX = (desiredCenterX - cropWidth / 2)
        .round().clamp(0, source.width - cropWidth).toInt();
    final cropY = (eyeY - eyeFraction * cropHeight)
        .round().clamp(0, source.height - cropHeight).toInt();

    final cropped = img.copyCrop(
      source, x: cropX, y: cropY, width: cropWidth, height: cropHeight,
    );
    final resized = img.copyResize(
      cropped,
      width: template.pixelWidth,
      height: template.pixelHeight,
      interpolation: img.Interpolation.average,
    );

    final folder = job.relativeFolder.isEmpty
        ? outputDirectory
        : p.join(outputDirectory, job.relativeFolder);
    await Directory(folder).create(recursive: true);
    final target = await _uniquePath(
      folder, p.basenameWithoutExtension(job.fileName), 'jpg',
    );
    await File(target).writeAsBytes(img.encodeJpg(resized, quality: 95));
    return target;
  }

  Future<img.Image> _replaceBackground(
    img.Image source,
    Uint8List encoded,
    FaceDetector detector,
    int color,
  ) async {
    final mask = await detector.getSegmentationMask(encoded);
    final fullMask = mask.upsample();
    final out = img.Image(width: source.width, height: source.height, numChannels: 3);
    final bgR = (color >> 16) & 0xFF;
    final bgG = (color >> 8) & 0xFF;
    final bgB = color & 0xFF;

    for (var y = 0; y < source.height; y++) {
      final my = (y * fullMask.height / source.height)
          .floor().clamp(0, fullMask.height - 1).toInt();
      for (var x = 0; x < source.width; x++) {
        final mx = (x * fullMask.width / source.width)
            .floor().clamp(0, fullMask.width - 1).toInt();
        final foreground = fullMask.at(mx, my).clamp(0.0, 1.0).toDouble();
        final pixel = source.getPixel(x, y);
        final r = (pixel.r * foreground + bgR * (1 - foreground)).round();
        final g = (pixel.g * foreground + bgG * (1 - foreground)).round();
        final b = (pixel.b * foreground + bgB * (1 - foreground)).round();
        out.setPixelRgb(x, y, r, g, b);
      }
    }
    return out;
  }

  Future<String> _uniquePath(String folder, String base, String extension) async {
    var candidate = p.join(folder, '$base.$extension');
    var suffix = 2;
    while (await File(candidate).exists()) {
      candidate = p.join(folder, '${base}_${suffix.toString().padLeft(2, '0')}.$extension');
      suffix++;
    }
    return candidate;
  }

  Future<PhotoTemplate> templateFromReference({
    required String imagePath,
    required PhotoTemplate current,
  }) async {
    await initialize();
    final bytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw const FormatException('Foto referensi tidak valid.');
    final faces = await _detector!.detectFacesFromBytes(
      bytes, mode: FaceDetectionMode.standard,
    );
    if (faces.isEmpty) {
      throw const FormatException('Wajah pada foto referensi tidak terdeteksi.');
    }
    faces.sort((a, b) => (b.boundingBox.width * b.boundingBox.height)
        .compareTo(a.boundingBox.width * a.boundingBox.height));
    final face = faces.first;
    final left = face.landmarks.leftEye;
    final right = face.landmarks.rightEye;
    final eyeY = left != null && right != null
        ? (left.y + right.y) / 2
        : face.boundingBox.topLeft.y + face.boundingBox.height * 0.42;
    return current.copyWith(
      headHeightFraction:
          (face.boundingBox.height / decoded.height).clamp(0.35, 0.78).toDouble(),
      eyeLineFraction: (eyeY / decoded.height).clamp(0.20, 0.60).toDouble(),
      centerXFraction:
          ((face.boundingBox.topLeft.x + face.boundingBox.width / 2) /
                  decoded.width).clamp(0.20, 0.80).toDouble(),
    );
  }
}
