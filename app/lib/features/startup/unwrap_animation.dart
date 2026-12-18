import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Keep the timing identical in the splash screen and the settings preview.
const unwrapAnimationDuration = Duration(milliseconds: 3900);

/// The gift opens and individual letters unfold from the first U.
/// Glyphs are laid out once instead of rebuilding text on every frame.
class UnwrapAnimation extends StatefulWidget {
  const UnwrapAnimation({super.key, required this.progress});

  final Animation<double> progress;

  @override
  State<UnwrapAnimation> createState() => _UnwrapAnimationState();
}

class _UnwrapAnimationState extends State<UnwrapAnimation> {
  late final List<TextPainter> _letters = [
    for (final letter in 'unwrap.'.split(''))
      TextPainter(
        text: TextSpan(
          text: letter,
          style: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 45,
            fontWeight: FontWeight.w700,
            color: AppColors.ivory,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
        maxLines: 1,
      )..layout(),
  ];

  @override
  void dispose() {
    for (final letter in _letters) {
      letter.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Unwrap',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: const Size(300, 248),
            painter: _GiftAnimationPainter(widget.progress, _letters),
          ),
        ),
      ),
    );
  }
}

/// One normalized timeline drives the movement so that every element stays
/// synchronized, even if a phone drops a frame.
class _GiftAnimationPainter extends CustomPainter {
  _GiftAnimationPainter(this.animation, this.letters)
    : super(repaint: animation);

  final Animation<double> animation;
  final List<TextPainter> letters;

  double get progress => animation.value;

  static const _canvasWidth = 300.0;
  static const _canvasHeight = 248.0;
  static const _outline = Color(0xFF15352B);
  static const _paperLight = Color(0xFFF3DABD);
  static const _paperSide = Color(0xFFD3A982);
  static const _ribbonDark = Color(0xFF587E68);

  double _phase(double start, double end, Curve curve) {
    final t = ((progress - start) / (end - start)).clamp(0.0, 1.0).toDouble();
    return curve.transform(t);
  }

  Paint _fill(Color color, double opacity) =>
      Paint()..color = color.withValues(alpha: opacity);

  Paint _stroke(double opacity, {double width = 2.1}) => Paint()
    ..color = _outline.withValues(alpha: opacity)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  void _outlinedPath(Canvas canvas, Path path, Color color, double opacity) {
    canvas.drawPath(path, _fill(color, opacity));
    canvas.drawPath(path, _stroke(opacity));
  }

  void _outlinedRRect(Canvas canvas, RRect rect, Color color, double opacity) {
    canvas.drawRRect(rect, _fill(color, opacity));
    canvas.drawRRect(rect, _stroke(opacity));
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Scale down for small phones without changing the illustration's shape.
    final scale = math.min(
      size.width / _canvasWidth,
      size.height / _canvasHeight,
    );
    canvas.save();
    canvas.translate(
      (size.width - _canvasWidth * scale) / 2,
      (size.height - _canvasHeight * scale) / 2,
    );
    canvas.scale(scale);

    final opening = _phase(0.08, 0.33, Curves.easeInOutCubic);
    final rise = _phase(0.26, 0.45, Curves.easeOutCubic);
    final settle = _phase(0.67, 0.88, Curves.easeInOutCubic);
    final giftOpacity = 1.0 - _phase(0.58, 0.82, Curves.easeInOutCubic);

    // The box remains stationary while its lid follows a gentle arc.
    // The letter is painted between back and front faces, so it really
    // appears to come out of the box rather than float over a picture.
    if (giftOpacity > 0) {
      _drawShadow(canvas, giftOpacity);
      _drawBoxBack(canvas, giftOpacity);
    }

    _drawWordmark(canvas, rise, settle);

    if (giftOpacity > 0) {
      _drawBoxFront(canvas, giftOpacity);
      _drawLid(canvas, opening, giftOpacity);
      _drawSparkles(canvas);
    }

    canvas.restore();
  }

  void _drawShadow(Canvas canvas, double opacity) {
    canvas.drawOval(
      const Rect.fromLTWH(87, 206, 132, 15),
      _fill(AppColors.darkBackground, opacity * 0.45),
    );
  }

  void _drawBoxBack(Canvas canvas, double opacity) {
    // Slight perspective makes the opening and inner wall visible.
    final top = Path()
      ..moveTo(105, 141)
      ..lineTo(120, 126)
      ..quadraticBezierTo(122, 124, 126, 124)
      ..lineTo(202, 124)
      ..quadraticBezierTo(209, 124, 211, 130)
      ..lineTo(211, 141)
      ..lineTo(193, 157)
      ..lineTo(105, 151)
      ..close();
    _outlinedPath(canvas, top, _paperSide, opacity);

    final opening = Path()
      ..moveTo(113, 141)
      ..lineTo(124, 131)
      ..lineTo(201, 131)
      ..lineTo(191, 145)
      ..lineTo(113, 145)
      ..close();
    _outlinedPath(canvas, opening, AppColors.darkBackground, opacity);
  }

  void _drawBoxFront(Canvas canvas, double opacity) {
    final side = Path()
      ..moveTo(190, 145)
      ..lineTo(211, 130)
      ..lineTo(211, 194)
      ..quadraticBezierTo(211, 199, 205, 202)
      ..lineTo(190, 213)
      ..close();
    _outlinedPath(canvas, side, _paperSide, opacity);

    _outlinedRRect(
      canvas,
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(103, 143, 194, 214),
        const Radius.circular(8),
      ),
      AppColors.sand,
      opacity,
    );

    // A broad soft ribbon, with a small highlight on the folded edge.
    final ribbon = RRect.fromRectAndRadius(
      const Rect.fromLTRB(139, 144, 158, 213),
      const Radius.circular(2),
    );
    _outlinedRRect(canvas, ribbon, AppColors.sage, opacity);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(142, 149, 145, 207),
        const Radius.circular(1.5),
      ),
      _fill(_paperLight, opacity * 0.45),
    );

    // A small curved line gives the paper an illustrated, rounded edge.
    final crease = Path()
      ..moveTo(109, 199)
      ..quadraticBezierTo(109, 208, 119, 208);
    canvas.drawPath(crease, _stroke(opacity * 0.35, width: 1.5));
  }

  void _drawLid(Canvas canvas, double opening, double opacity) {
    // Lift first, then arc left and down, as if a loose lid has been
    // tipped off the box. A slight tilt prevents a mechanical slide.
    final lift = math.sin(opening * math.pi) * 62;
    canvas.save();
    canvas.translate(156.0 - 85 * opening, 137.0 - lift + 29 * opening);
    canvas.rotate(-0.56 * opening);

    final top = Path()
      ..moveTo(-59, -7)
      ..lineTo(-44, -19)
      ..quadraticBezierTo(-42, -21, -37, -21)
      ..lineTo(52, -21)
      ..quadraticBezierTo(57, -21, 58, -16)
      ..lineTo(58, -6)
      ..lineTo(42, 8)
      ..lineTo(-59, -7)
      ..close();
    _outlinedPath(canvas, top, _paperLight, opacity);

    final side = Path()
      ..moveTo(42, -3)
      ..lineTo(58, -16)
      ..lineTo(58, 1)
      ..lineTo(42, 14)
      ..close();
    _outlinedPath(canvas, side, _paperSide, opacity);

    _outlinedRRect(
      canvas,
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-59, -7, 42, 14),
        const Radius.circular(5),
      ),
      AppColors.sand,
      opacity,
    );

    final ribbon = Path()
      ..moveTo(-17, 14)
      ..lineTo(-17, -7)
      ..lineTo(-1, -21)
      ..lineTo(16, -21)
      ..lineTo(0, -7)
      ..lineTo(0, 14)
      ..close();
    _outlinedPath(canvas, ribbon, AppColors.sage, opacity);
    _drawBow(canvas, opacity);

    canvas.restore();
  }

  void _drawBow(Canvas canvas, double opacity) {
    // Rounded bow loops and short, notched tails are intentionally drawn
    // with organic curves instead of geometric triangles.
    final leftTail = Path()
      ..moveTo(-6, -23)
      ..quadraticBezierTo(-14, -20, -23, -10)
      ..lineTo(-24, -18)
      ..lineTo(-33, -19)
      ..quadraticBezierTo(-24, -31, -8, -31)
      ..close();
    _outlinedPath(canvas, leftTail, _ribbonDark, opacity);

    final rightTail = Path()
      ..moveTo(1, -30)
      ..quadraticBezierTo(17, -27, 24, -14)
      ..lineTo(15, -16)
      ..lineTo(10, -9)
      ..quadraticBezierTo(9, -19, 0, -23)
      ..close();
    _outlinedPath(canvas, rightTail, _ribbonDark, opacity);

    final leftLoop = Path()
      ..moveTo(-6, -26)
      ..cubicTo(-17, -46, -36, -45, -35, -33)
      ..cubicTo(-34, -22, -19, -20, -6, -26)
      ..close();
    _outlinedPath(canvas, leftLoop, AppColors.sage, opacity);

    final rightLoop = Path()
      ..moveTo(-3, -26)
      ..cubicTo(7, -46, 28, -45, 28, -33)
      ..cubicTo(27, -21, 10, -20, -3, -26)
      ..close();
    _outlinedPath(canvas, rightLoop, AppColors.sage, opacity);

    _outlinedRRect(
      canvas,
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-11, -34, 3, -22),
        const Radius.circular(5),
      ),
      _paperLight,
      opacity,
    );
  }

  void _drawWordmark(Canvas canvas, double rise, double settle) {
    if (rise == 0) return;

    // Each letter gets its own hinge and timing. There is no full word
    // hidden behind a mask and no horizontal stretching of existing text.
    final reveal = [
      1.0,
      for (var index = 1; index < letters.length; index++)
        _phase(
          0.42 + (index - 1) * 0.055,
          0.57 + (index - 1) * 0.055,
          Curves.easeInOutCubic,
        ),
    ];
    const tracking = -1.6;

    // Reserve room only for letters that have started emerging. This keeps
    // the U centered initially and makes the growing logo move as one.
    final advances = [
      for (var index = 0; index < letters.length; index++)
        (letters[index].width + (index == 0 ? 0.0 : tracking)) * reveal[index],
    ];
    final width = advances.fold<double>(0, (sum, value) => sum + value);
    var x = (_canvasWidth - width) / 2;
    final y = 148.0 - 99 * rise + 45 * settle;

    // The box opening is the only clip, hiding the portion of the U
    // that is still inside the gift.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, _canvasWidth, 143.0 + 105 * settle));

    for (var index = 0; index < letters.length; index++) {
      final amount = reveal[index];
      if (amount <= 0) continue;
      final glyph = letters[index];

      if (index > 0) x += tracking * amount;

      // A tiny paper-like swing around the baseline as the letter grows
      // out of its predecessor. Use uniform scale, never squashed text.
      final swing = math.sin(amount * math.pi);
      final scale = index == 0 ? 1.0 : amount;
      final baseline = glyph.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );

      canvas.save();
      canvas.translate(x, y + baseline - 8 * swing);
      canvas.rotate(-0.32 * swing);
      canvas.scale(scale);
      glyph.paint(canvas, Offset(0, -baseline));
      canvas.restore();

      x += glyph.width * amount;
    }
    canvas.restore();
  }

  void _drawSparkles(Canvas canvas) {
    // Two small, hand-drawn stars brighten briefly as the U emerges.
    final appear = _phase(0.38, 0.48, Curves.easeOut);
    final disappear = _phase(0.57, 0.71, Curves.easeIn);
    final opacity = appear * (1.0 - disappear);
    if (opacity <= 0) return;

    void star(double x, double y, double radius) {
      final path = Path()
        ..moveTo(x, y - radius)
        ..quadraticBezierTo(x + 2, y - 2, x + radius * 0.75, y)
        ..quadraticBezierTo(x + 2, y + 2, x, y + radius)
        ..quadraticBezierTo(x - 2, y + 2, x - radius * 0.75, y)
        ..quadraticBezierTo(x - 2, y - 2, x, y - radius)
        ..close();
      canvas.drawPath(path, _fill(AppColors.sand, opacity));
    }

    star(211, 70, 8 * appear);
    star(110, 50, 5 * appear);
  }

  @override
  bool shouldRepaint(covariant _GiftAnimationPainter oldDelegate) =>
      oldDelegate.animation != animation || oldDelegate.letters != letters;
}
