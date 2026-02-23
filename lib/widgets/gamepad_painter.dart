import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Custom painter that renders the gamepad UI with textures.
class GamepadPainter extends CustomPainter {
  // Button textures
  final ui.Image? bgImage;
  final ui.Image? bombImage;
  final ui.Image? bombPressedImage;
  final ui.Image? jumpImage;
  final ui.Image? jumpPressedImage;
  final ui.Image? punchImage;
  final ui.Image? punchPressedImage;
  final ui.Image? throwImage;
  final ui.Image? throwPressedImage;
  final ui.Image? centerImage;
  final ui.Image? thumbImage;
  final ui.Image? thumbPressedImage;
  final ui.Image? leaveImage;
  final ui.Image? settingsImage;
  final ui.Image? startImage;

  // State
  final bool punchPressed;
  final bool jumpPressed;
  final bool throwPressed;
  final bool bombPressed;
  final bool thumbActive;
  final bool quitHover;
  final bool settingsHover;
  final bool startHover;

  // Joystick position (0..1 normalized)
  final double joystickCenterX;
  final double joystickCenterY;
  final double joystickX;
  final double joystickY;

  // Layout configuration
  final double dPadScale;
  final double buttonScale;
  final double dPadOffsX;
  final double dPadOffsY;
  final double buttonOffsX;
  final double buttonOffsY;

  GamepadPainter({
    this.bgImage,
    this.bombImage,
    this.bombPressedImage,
    this.jumpImage,
    this.jumpPressedImage,
    this.punchImage,
    this.punchPressedImage,
    this.throwImage,
    this.throwPressedImage,
    this.centerImage,
    this.thumbImage,
    this.thumbPressedImage,
    this.leaveImage,
    this.settingsImage,
    this.startImage,
    this.punchPressed = false,
    this.jumpPressed = false,
    this.throwPressed = false,
    this.bombPressed = false,
    this.thumbActive = false,
    this.quitHover = false,
    this.settingsHover = false,
    this.startHover = false,
    this.joystickCenterX = 0.15,
    this.joystickCenterY = 0.55,
    this.joystickX = 0.15,
    this.joystickY = 0.55,
    this.dPadScale = 1.0,
    this.buttonScale = 1.0,
    this.dPadOffsX = 0.4,
    this.dPadOffsY = 0.0,
    this.buttonOffsX = -0.2,
    this.buttonOffsY = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Draw background
    if (bgImage != null) {
      paintImage(
        canvas: canvas,
        rect: Rect.fromLTWH(0, 0, w, h),
        image: bgImage!,
        fit: BoxFit.cover,
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..color = const Color(0xFF1A1A2E),
      );
    }

    // Calculate layout positions
    final bScale = buttonScale;
    final dScale = dPadScale;

    // Button center position
    final bCenterX = (0.95 - 0.1 * bScale + buttonOffsX * 0.2) * w;
    final bCenterY = (0.6 - 0.0 * bScale - buttonOffsY * 0.3) * h;

    final bSize = 0.08 * bScale * w;
    final bSep = 0.1 * bScale * w;
    final bs = 2.8; // texture scale factor

    // Draw action buttons (diamond layout)
    _drawTexturedButton(
      canvas,
      bombPressed ? bombPressedImage : bombImage,
      bCenterX + bSep,
      bCenterY,
      bSize * bs,
      bSize * bs,
    );
    _drawTexturedButton(
      canvas,
      punchPressed ? punchPressedImage : punchImage,
      bCenterX - bSep,
      bCenterY,
      bSize * bs,
      bSize * bs,
    );
    _drawTexturedButton(
      canvas,
      jumpPressed ? jumpPressedImage : jumpImage,
      bCenterX,
      bCenterY + bSep,
      bSize * bs,
      bSize * bs,
    );
    _drawTexturedButton(
      canvas,
      throwPressed ? throwPressedImage : throwImage,
      bCenterX,
      bCenterY - bSep,
      bSize * bs,
      bSize * bs,
    );

    // Draw joystick base
    final jsWidth = 0.2 * dScale * w;
    final jsHeight = 0.2 * dScale * h;
    final cs = 2.2;
    _drawTexturedButton(
      canvas,
      centerImage,
      joystickCenterX * w,
      joystickCenterY * h,
      jsWidth * cs,
      jsHeight * cs,
    );

    // Draw joystick thumb
    final ts = 0.9;
    _drawTexturedButton(
      canvas,
      thumbActive ? thumbPressedImage : thumbImage,
      joystickX * w,
      joystickY * h,
      jsWidth * ts,
      jsHeight * ts,
    );

    // Draw top-left control buttons (width-normalized like original GL)
    // Original: quitButtonWidth = 0.1 * bScale, quitButtonHeight = 0.05 * bScale
    // Original: quitButtonX = 0.06 * bScale, quitButtonY = 0.035 * bScale
    // Texture scale: tbsx=1.1, tbsy=1.6, tboy=0.15*height*tbsy
    final tbWidthBase = 0.1 * bScale * w;
    final tbHeightBase =
        0.05 * bScale * w; // both use w for aspect-ratio independence
    final tbsx = 1.1;
    final tbsy = 1.6;
    final tboy = 0.15 * tbHeightBase * tbsy;

    // Quit button
    _drawTexturedButton(
      canvas,
      leaveImage,
      0.06 * bScale * w,
      0.035 * bScale * w + tboy,
      tbWidthBase * tbsx,
      tbHeightBase * tbsy,
      brightness: quitHover ? 2.0 : 1.0,
    );

    // Settings button
    _drawTexturedButton(
      canvas,
      settingsImage,
      0.17 * bScale * w,
      0.035 * bScale * w + tboy,
      tbWidthBase * tbsx,
      tbHeightBase * tbsy,
      brightness: settingsHover ? 2.0 : 1.0,
    );

    // Start button
    _drawTexturedButton(
      canvas,
      startImage,
      0.28 * bScale * w,
      0.035 * bScale * w + tboy,
      tbWidthBase * tbsx,
      tbHeightBase * tbsy,
      brightness: startHover ? 2.0 : 1.0,
    );
  }

  void _drawTexturedButton(
    Canvas canvas,
    ui.Image? image,
    double cx,
    double cy,
    double width,
    double height, {
    double brightness = 1.0,
  }) {
    final rect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: width,
      height: height,
    );

    if (image != null) {
      final paint = Paint()..filterQuality = FilterQuality.medium;
      if (brightness != 1.0) {
        paint.colorFilter = ColorFilter.mode(
          Colors.white.withValues(alpha: (brightness - 1.0).clamp(0.0, 1.0)),
          BlendMode.plus,
        );
      }
      paintImage(
        canvas: canvas,
        rect: rect,
        image: image,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      );
    } else {
      // Fallback colored circle
      canvas.drawOval(
        rect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.15)
          ..style = PaintingStyle.fill,
      );
    }
  }

  @override
  bool shouldRepaint(covariant GamepadPainter oldDelegate) {
    return punchPressed != oldDelegate.punchPressed ||
        jumpPressed != oldDelegate.jumpPressed ||
        throwPressed != oldDelegate.throwPressed ||
        bombPressed != oldDelegate.bombPressed ||
        thumbActive != oldDelegate.thumbActive ||
        quitHover != oldDelegate.quitHover ||
        settingsHover != oldDelegate.settingsHover ||
        startHover != oldDelegate.startHover ||
        joystickX != oldDelegate.joystickX ||
        joystickY != oldDelegate.joystickY ||
        joystickCenterX != oldDelegate.joystickCenterX ||
        joystickCenterY != oldDelegate.joystickCenterY ||
        dPadScale != oldDelegate.dPadScale ||
        buttonScale != oldDelegate.buttonScale ||
        dPadOffsX != oldDelegate.dPadOffsX ||
        dPadOffsY != oldDelegate.dPadOffsY ||
        buttonOffsX != oldDelegate.buttonOffsX ||
        buttonOffsY != oldDelegate.buttonOffsY ||
        bgImage != oldDelegate.bgImage;
  }
}
