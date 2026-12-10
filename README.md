# ID Photo Batch Studio

Offline-first batch ID-photo editor for Android and Windows.

## Core scope
- Local face detection, facial landmarks and person segmentation; no cloud AI API.
- Import multiple images or recursively import a class folder.
- 2×3, 3×4, 4×6 cm presets plus custom dimensions.
- 300-DPI pixel dimensions, configurable numeric composition and reference-photo analysis.
- Automatic face/eye-line crop with manual per-photo crop anchors.
- Optional solid-color background replacement using local person segmentation.
- Sequential batch processing with per-file success/review/failure states.
- Batch Review lets the operator adjust a missed or poorly positioned face and reprocess only that image.
- Preserve original filenames and class subfolders.
- Export JPG or PNG into a separate output folder; originals are never overwritten.
- Duplicate output names receive a numbered suffix.

## Build requirements
- Flutter 3.47.5 or newer (Dart 3.10+).
- Android minimum SDK 26.
- Windows build job runs on a Windows GitHub Actions host.
- Face detection and segmentation are provided by face_detection_tflite using local MediaPipe/LiteRT models. The model package and model cards declare Apache 2.0 licensing.

## Local build
1. Install Flutter 3.47.5 or newer.
2. Run flutter pub get and flutter test.
3. Generate platform runners with flutter create --platforms=android,windows --org com.shofyan173.idphotobatchstudio .
4. Set Android minSdk to 26.
5. Run flutter build apk --release and flutter build windows --release.

The Windows release folder includes required runtime DLLs; do not distribute the EXE alone. GitHub Actions builds both platforms and assembles them with the source into IDPhotoBatchStudio.zip.

## Quality notes
- A missing face detection is marked for review; manual crop anchors can be set before retrying.
- The batch worker processes one source image at a time to bound memory.
- Print-sheet layout, sharpening and color correction are optional follow-up modules, not part of the core processing path.
