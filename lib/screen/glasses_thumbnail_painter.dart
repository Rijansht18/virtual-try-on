import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class GlassesThumbnailPainer extends CustomPainter{
  final ui.Image glassesImage;

  GlassesThumbnailPainer({super.repaint, required this.glassesImage});

  @override
  void paint(Canvas canvas,Size size){
    canvas.drawImageRect(
        glassesImage,
        Rect.fromLTWH(0, 0, glassesImage.width.toDouble(), glassesImage.height.toDouble()),
        Rect.fromCenter(center: Offset(size.width/2, size.height/2), width: size.width*0.9 , height: size.height*0.9),
        Paint(),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate){
    return true;
  }
}