# Bundled AI models

The application uses the local MediaPipe/LiteRT models distributed with the pinned
`face_detection_tflite` Flutter dependency.

The runtime loads models from the installed application package; no first-run
model download or remote inference request is required.

Models used by the current processing pipeline:
- BlazeFace face detector.
- Face landmark / mesh model for eye-line landmarks.
- MediaPipe selfie segmentation model for optional solid-background replacement.

The dependency's model documentation identifies the model files as Apache License 2.0.
See the package model cards and license before redistributing modified model assets:
https://pub.dev/packages/face_detection_tflite

This folder documents the bundled runtime assets. The binary model files are embedded
inside the APK and Windows application bundle by Flutter during release builds.
