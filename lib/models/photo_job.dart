enum PhotoJobStatus { waiting, processing, done, review, failed }

class PhotoJob {
  PhotoJob({required this.inputPath, required this.fileName, this.relativeFolder = ''});
  final String inputPath;
  final String fileName;
  final String relativeFolder;
  PhotoJobStatus status = PhotoJobStatus.waiting;
  String? outputPath;
  String? error;

  // Manual crop anchors are fractions of the source image dimensions.
  // When set, these anchors can rescue a photo that automatic detection misses.
  double? manualFaceCenterX;
  double? manualEyeY;
  double? manualFaceHeight;
}
