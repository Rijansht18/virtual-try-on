import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../model/galsses_model.dart';

class ImageGlassesOverlayPainter extends CustomPainter {
  final List<Face> faces;
  final Size imageSize;
  final CameraLensDirection cameraLensDirection;
  final GlassModel glasses;
  final ui.Image? glassesImage;

  // CALIBRATION FACTORS - ADJUST THESE FOR PERFECT FIT
  static const double GLASSES_WIDTH_FACTOR = 2.4;        // Width relative to eye distance
  static const double VERTICAL_POSITION_OFFSET = -0.3;   // Negative moves UP, positive moves DOWN
  static const double BRIDGE_ADJUSTMENT = 0.08;          // Fine-tune bridge position

  ImageGlassesOverlayPainter({
    super.repaint,
    required this.faces,
    required this.imageSize,
    required this.cameraLensDirection,
    required this.glasses,
    required this.glassesImage,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (glassesImage == null) return;
    if (faces.isEmpty) return;

    print("🎨 Painting glasses for ${faces.length} face(s)");
    print("📐 Screen size: $size, Image size: $imageSize");

    for (var face in faces) {
      final leftEye = face.landmarks[FaceLandmarkType.leftEye];
      final rightEye = face.landmarks[FaceLandmarkType.rightEye];
      final noseBase = face.landmarks[FaceLandmarkType.noseBase];
      final leftEar = face.landmarks[FaceLandmarkType.leftEar];
      final rightEar = face.landmarks[FaceLandmarkType.rightEar];

      if (leftEye == null || rightEye == null) {
        print("❌ Missing eye landmarks for face");
        continue;
      }

      // Get the raw landmark positions
      final leftEyePos = leftEye.position;
      final rightEyePos = rightEye.position;

      print("👁️ Raw landmarks - Left: $leftEyePos, Right: $rightEyePos");

      // Convert to screen coordinates
      final leftEyePoint = _landmarkToScreenPoint(leftEyePos, size);
      final rightEyePoint = _landmarkToScreenPoint(rightEyePos, size);

      print("📱 Screen points - Left: $leftEyePoint, Right: $rightEyePoint");

      // Calculate the center between eyes - THIS IS THE KEY POINT
      final eyesCenter = Offset(
        (leftEyePoint.dx + rightEyePoint.dx) / 2,
        (leftEyePoint.dy + rightEyePoint.dy) / 2,
      );

      // Calculate distance between eyes for scaling
      final eyeDistance = (leftEyePoint - rightEyePoint).distance;
      print("📏 Eye distance: $eyeDistance");

      // Calculate face width for better sizing (use ears if available, else estimate)
      double faceWidth = eyeDistance * 2.5; // Default estimation
      if (leftEar != null && rightEar != null) {
        final leftEarPoint = _landmarkToScreenPoint(leftEar.position, size);
        final rightEarPoint = _landmarkToScreenPoint(rightEar.position, size);
        faceWidth = (leftEarPoint - rightEarPoint).distance.abs();
      }

      // Calculate glasses size - PERFECTED
      final glassesWidth = eyeDistance * GLASSES_WIDTH_FACTOR;
      final aspectRatio = glassesImage!.height / glassesImage!.width;
      final glassesHeight = glassesWidth * aspectRatio;

      // CRITICAL FIX: Position glasses at EYE LEVEL
      // The glasses center should be at the eyes center, but adjusted for bridge height
      final glassesCenter = Offset(
        eyesCenter.dx,
        eyesCenter.dy + (eyeDistance * VERTICAL_POSITION_OFFSET), // MAIN ADJUSTMENT
      );

      print("👓 Glasses size: ${glassesWidth}x$glassesHeight at $glassesCenter");
      print("🎯 Eyes center: $eyesCenter");

      // Calculate rotation based on eye alignment
      var angle = math.atan2(
        rightEyePoint.dy - leftEyePoint.dy,
        rightEyePoint.dx - leftEyePoint.dx,
      );

      // Add 180 degrees to the angle for front camera
      if (cameraLensDirection == CameraLensDirection.front) {
        angle += math.pi; // Add 180 degrees
      }

      print("🔄 Rotation: ${angle * 180 / math.pi}°");

      canvas.save();

      // Move to glasses position
      canvas.translate(glassesCenter.dx, glassesCenter.dy);

      // Apply rotation
      canvas.rotate(angle);

      // Draw the glasses with high quality
      final srcRect = Rect.fromLTWH(0, 0, glassesImage!.width.toDouble(), glassesImage!.height.toDouble());
      final dstRect = Rect.fromCenter(
        center: Offset.zero,
        width: glassesWidth,
        height: glassesHeight,
      );

      canvas.drawImageRect(
        glassesImage!,
        srcRect,
        dstRect,
        Paint()
          ..filterQuality = FilterQuality.high
          ..isAntiAlias = true,
      );

      canvas.restore();

      // Draw debug information
      _drawDebugInfo(
        canvas,
        leftEyePoint,
        rightEyePoint,
        noseBase != null ? _landmarkToScreenPoint(noseBase.position, size) : eyesCenter,
        glassesCenter,
        size,
        glassesWidth,
        glassesHeight,
        eyesCenter,
      );
    }
  }

  Offset _landmarkToScreenPoint(math.Point<int> landmark, Size screenSize) {
    // Calculate the aspect ratios
    final imageAspect = imageSize.width / imageSize.height;
    final screenAspect = screenSize.width / screenSize.height;

    double x, y;

    if (cameraLensDirection == CameraLensDirection.front) {
      // Front camera - mirror horizontally for natural feel
      x = screenSize.width - (landmark.x / imageSize.width) * screenSize.width;
    } else {
      // Back camera - direct mapping
      x = (landmark.x / imageSize.width) * screenSize.width;
    }

    // Y coordinate - account for different aspect ratios
    if (imageAspect > screenAspect) {
      // Image is wider than screen - letterboxing on top/bottom
      final scale = screenSize.width / imageSize.width;
      final scaledHeight = imageSize.height * scale;
      final verticalOffset = (screenSize.height - scaledHeight) / 2;
      y = (landmark.y * scale) + verticalOffset;
    } else {
      // Image is taller than screen - letterboxing on sides
      final scale = screenSize.height / imageSize.height;
      final scaledWidth = imageSize.width * scale;
      final horizontalOffset = (screenSize.width - scaledWidth) / 2;
      x = (landmark.x * scale) + horizontalOffset;
      y = landmark.y * scale;
    }

    return Offset(x, y);
  }

  void _drawDebugInfo(
      Canvas canvas,
      Offset leftEye,
      Offset rightEye,
      Offset noseBase,
      Offset glassesCenter,
      Size screenSize,
      double glassesWidth,
      double glassesHeight,
      Offset eyesCenter,
      ) {
    final paint = Paint();

    // Draw coordinate system
    paint.color = Colors.white.withOpacity(0.2);
    paint.style = PaintingStyle.stroke;
    paint.strokeWidth = 1;

    // Draw center lines
    canvas.drawLine(Offset(screenSize.width / 2, 0), Offset(screenSize.width / 2, screenSize.height), paint);
    canvas.drawLine(Offset(0, screenSize.height / 2), Offset(screenSize.width, screenSize.height / 2), paint);

    // Draw glasses bounding box
    final glassesRect = Rect.fromCenter(
      center: glassesCenter,
      width: glassesWidth,
      height: glassesHeight,
    );
    paint
      ..color = Colors.green.withOpacity(0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRect(glassesRect, paint);
    _drawText(canvas, "GLASSES", Offset(glassesRect.left, glassesRect.top - 20), Colors.green);

    // Draw eye points and lines
    paint.style = PaintingStyle.fill;

    // Left eye (blue)
    paint.color = Colors.blue;
    canvas.drawCircle(leftEye, 8, paint);
    _drawText(canvas, "LEFT EYE", leftEye + Offset(20, -25), Colors.blue);

    // Right eye (blue)
    canvas.drawCircle(rightEye, 8, paint);
    _drawText(canvas, "RIGHT EYE", rightEye + Offset(20, -25), Colors.blue);

    // Eye line (yellow)
    paint
      ..color = Colors.yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawLine(leftEye, rightEye, paint);

    // Eyes center (cyan)
    paint
      ..color = Colors.cyan
      ..style = PaintingStyle.fill;
    canvas.drawCircle(eyesCenter, 10, paint);
    _drawText(canvas, "EYES CENTER", eyesCenter + Offset(20, 20), Colors.cyan);

    // Nose (purple)
    paint.color = Colors.purple;
    canvas.drawCircle(noseBase, 8, paint);
    _drawText(canvas, "NOSE BASE", noseBase + Offset(20, -25), Colors.purple);

    // Glasses center (red)
    paint.color = Colors.red;
    canvas.drawCircle(glassesCenter, 12, paint);
    _drawText(canvas, "GLASSES CENTER", glassesCenter + Offset(20, 25), Colors.red);

    // Draw connection line from eyes center to glasses center
    paint
      ..color = Colors.white.withOpacity(0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(eyesCenter, glassesCenter, paint);

    // Draw measurement info
    final eyeDistance = (leftEye - rightEye).distance;
    _drawText(canvas, "Eye Distance: ${eyeDistance.toStringAsFixed(1)}", Offset(10, 30), Colors.white);
    _drawText(canvas, "Vertical Offset: ${VERTICAL_POSITION_OFFSET}", Offset(10, 50), Colors.white);
    _drawText(canvas, "Width Factor: ${GLASSES_WIDTH_FACTOR}", Offset(10, 70), Colors.white);
  }

  void _drawText(Canvas canvas, String text, Offset position, Color color) {
    final textStyle = TextStyle(
      color: color,
      fontSize: 12,
      fontWeight: FontWeight.bold,
      shadows: [
        Shadow(
          color: Colors.black,
          blurRadius: 2.0,
          offset: Offset(1.0, 1.0),
        ),
      ],
    );
    final textSpan = TextSpan(text: text, style: textStyle);
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    );

    textPainter.layout();
    textPainter.paint(canvas, position);
  }

  @override
  bool shouldRepaint(ImageGlassesOverlayPainter oldDelegate) {
    return oldDelegate.faces != faces ||
        oldDelegate.glasses != glasses ||
        oldDelegate.glassesImage != glassesImage;
  }
}