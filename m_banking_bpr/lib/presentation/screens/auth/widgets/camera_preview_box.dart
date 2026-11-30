import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// Renders [CameraPreview] with `BoxFit.cover` while preserving the camera's
/// true portrait aspect ratio so faces and e-KTP cards never appear stretched.
class AspectPreservingCameraPreview extends StatelessWidget {
  const AspectPreservingCameraPreview({
    super.key,
    required this.controller,
  });

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final previewSize = controller.value.previewSize;
    // Camera sensor reports landscape dimensions (width > height); swap for portrait.
    final double width = previewSize != null ? previewSize.height : 720;
    final double height = previewSize != null ? previewSize.width : 1280;

    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: width,
          height: height,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}
