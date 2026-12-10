enum PhotoJobStatus { waiting, processing, done, review, failed }

class PhotoJob {
  PhotoJob({required this.inputPath, required this.fileName, this.relativeFolder = ''});
  final String inputPath;
  final String fileName;
  final String relativeFolder;
  PhotoJobStatus status = PhotoJobStatus.waiting;
  String? outputPath;
  String? error;
  double? manualCenterX;
  double? manualEyeLine;
  double? manualHeadHeight;
}
