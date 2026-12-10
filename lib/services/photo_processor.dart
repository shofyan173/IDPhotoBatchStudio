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
    final originalBytes = await File(job.inputPath).readAsBytes();
    final decoded = img.decodeImage(originalBytes);
    if (decoded == null) {
      throw const FormatException('Format gambar tidak dapat dibaca.');
    }

    // Normalize EXIF rotation before detection so detector and crop coordinates
    // always refer to exactly the same pixel orientation.
    var source = img.bakeOrientation(decoded);
    final normalizedBytes = Uint8List.fromList(img.encodeJpg(source, quality: 98));
    final detector = _detector!;
    final manual = job.manualFaceCenterX != null &&
        job.manualEyeY != null &&
        job.manualFaceHeight != null;

    double faceCenterX;
    double eyeY;
    double faceHeight;

    if (manual) {
      faceCenterX = job.manualFaceCenterX!.clamp(0.0, 1.0) * source.width;
      eyeY = job.manualEyeY!.clamp(0.0, 1.0) * source.height;
      faceHeight = job.manualFaceHeight!.clamp(0.05, 0.95) * source.height;
    } else {
      final faces = await detector.detectFacesFromBytes(
        normalizedBytes,
        mode: FaceDetectionMode.standard,
      );
      if (faces.isEmpty) {
        throw const FormatException(
          'Wajah tidak terdeteksi. Buka Batch Review untuk mengatur crop manual.',
        );
      }
      faces.sort((a, b) => (b.boundingBox.width * b.boundingBox.height)
          .compareTo(a.boundingBox.width * a.boundingBox.height));
      final box = faces.first.boundingBox;
      final leftEye = faces.first.landmarks.leftEye;
      final rightEye = faces.first.landmarks.rightEye;
      faceCenterX = box.topLeft.x + box.width / 2;
      faceHeight = box.height;
      eyeY = leftEye != null && rightEye != null
          ? (leftEye.y + rightEye.y) / 2
          : box.topLeft.y + box.height * 0.42;
    }

    if (template.replaceBackground) {
      source = await _replaceBackground(
        source,
        normalizedBytes,
        detector,
        template.backgroundColor,
      );
    }

    final aspect = template.widthCm / template.heightCm;
    final headFraction = template.headHeightFraction
        .clamp(0.35, 0.78)
        .toDouble();
    final eyeFraction = template.eyeLineFraction
        .clamp(0.20, 0.60)
        .toDouble();
    final centerFraction = template.centerXFraction
        .clamp(0.20, 0.80)
        .toDouble();

    var cropHeight = (faceHeight / headFraction).round();
    cropHeight = cropHeight.clamp(1, source.height).toInt();
    var cropWidth = (cropHeight * aspect).round();
    if (cropWidth > source.width) {
      cropWidth = source.width;
      cropHeight = (cropWidth / aspect)
          .round()
          .clamp(1, source.height)
          .toInt();
    }

    final desiredCenterX =
        faceCenterX + (centerFraction - 0.5) * cropWidth;
    final cropX = (desiredCenterX - cropWidth / 2)
        .round()
        .clamp(0, source.width - cropWidth)
        .toInt();
    final cropY = (eyeY - eyeFraction * cropHeight)
        .round()
        .clamp(0, source.height - cropHeight)
        .toInt();

    final cropped = img.copyCrop(
      source,
      x: cropX,
      y: cropY,
      width: cropWidth,
      height: cropHeight,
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
    final format = template.outputFormat.toLowerCase() == 'png' ? 'png' : 'jpg';
    final target = await _uniquePath(
      folder,
      p.basenameWithoutExtension(job.fileName),
      format,
    );
    final encoded = format == 'png'
        ? img.encodePng(resized)
        : img.encodeJpg(resized, quality: 95);
    await File(target).writeAsBytes(encoded, flush: true);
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
    final out = img.Image(
      width: source.width,
      height: source.height,
      numChannels: 3,
    );
    final bgR = (color >> 16) & 0xFF;
    final bgG = (color >> 8) & 0xFF;
    final bgB = color & 0xFF;

    for (var y = 0; y < source.height; y++) {
      final my = (y * fullMask.height / source.height)
          .floor()
          .clamp(0, fullMask.height - 1)
          .toInt();
      for (var x = 0; x < source.width; x++) {
        final mx = (x * fullMask.width / source.width)
            .floor()
            .clamp(0, fullMask.width - 1)
            .toInt();
        final foreground =
            fullMask.at(mx, my).clamp(0.0, 1.0).toDouble();
        final pixel = source.getPixel(x, y);
        final r = (pixel.r * foreground + bgR * (1 - foreground)).round();
        final g = (pixel.g * foreground + bgG * (1 - foreground)).round();
        final b = (pixel.b * foreground + bgB * (1 - foreground)).round();
        out.setPixelRgb(x, y, r, g, b);
      }
    }
    return out;
  }

  Future<String> _uniquePath(
      String folder, String base, String extension) async {
    var candidate = p.join(folder, '$base.$extension');
    var suffix = 2;
    while (await File(candidate).exists()) {
      candidate = p.join(
        folder,
        '${base}_${suffix.toString().padLeft(2, '0')}.$extension',
      );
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
    if (decoded == null) {
      throw const FormatException('Foto referensi tidak valid.');
    }
    final normalized = img.bakeOrientation(decoded);
    final normalizedBytes =
        Uint8List.fromList(img.encodeJpg(normalized, quality: 98));
    final faces = await _detector!.detectFacesFromBytes(
      normalizedBytes,
      mode: FaceDetectionMode.standard,
    );
    if (faces.isEmpty) {
      throw const FormatException(
        'Wajah pada foto referensi tidak terdeteksi.',
      );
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
          (face.boundingBox.height / normalized.height)
              .clamp(0.35, 0.78)
              .toDouble(),
      eyeLineFraction:
          (eyeY / normalized.height).clamp(0.20, 0.60).toDouble(),
      centerXFraction:
          ((face.boundingBox.topLeft.x + face.boundingBox.width / 2) /
                  normalized.width)
              .clamp(0.20, 0.80)
              .toDouble(),
    );
  }
}
