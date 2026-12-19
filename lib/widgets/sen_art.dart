import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/sen_theme.dart';

/// 简笔森系小猫：圆脸、黄耳朵、腮红、旁边一小碗。
///
/// 全部用 [CustomPainter] 绘制，不依赖任何图片资源，离线可显示。
class CatPainter extends CustomPainter {
  const CatPainter({
    this.showBowl = true,
    this.sleepy = false,
    this.lineColor = SenColors.textDark,
  });

  /// 是否画小饭碗。
  final bool showBowl;

  /// 眯眼（睡觉/慵懒）状态。
  final bool sleepy;

  /// 线条颜色。
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final dx = (size.width - s) / 2;
    final dy = (size.height - s) / 2;
    canvas.save();
    canvas.translate(dx, dy);

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.028
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = lineColor;

    final faceFill = Paint()..color = SenColors.catFace;
    final earFill = Paint()..color = SenColors.catWarm;
    final innerEarFill = Paint()..color = const Color(0xFFF4BFC0);
    final blushPaint = Paint()..color = SenColors.catBlush;

    // 耳朵
    final leftEar = Path()
      ..moveTo(s * 0.24, s * 0.36)
      ..quadraticBezierTo(s * 0.22, s * 0.16, s * 0.30, s * 0.13)
      ..quadraticBezierTo(s * 0.40, s * 0.13, s * 0.45, s * 0.27)
      ..close();
    final rightEar = Path()
      ..moveTo(s * 0.76, s * 0.36)
      ..quadraticBezierTo(s * 0.78, s * 0.16, s * 0.70, s * 0.13)
      ..quadraticBezierTo(s * 0.60, s * 0.13, s * 0.55, s * 0.27)
      ..close();
    canvas.drawPath(leftEar, earFill);
    canvas.drawPath(leftEar, stroke);
    canvas.drawPath(rightEar, earFill);
    canvas.drawPath(rightEar, stroke);

    final leftInner = Path()
      ..moveTo(s * 0.28, s * 0.31)
      ..quadraticBezierTo(s * 0.27, s * 0.20, s * 0.32, s * 0.19)
      ..quadraticBezierTo(s * 0.38, s * 0.20, s * 0.40, s * 0.28)
      ..close();
    final rightInner = Path()
      ..moveTo(s * 0.72, s * 0.31)
      ..quadraticBezierTo(s * 0.73, s * 0.20, s * 0.68, s * 0.19)
      ..quadraticBezierTo(s * 0.62, s * 0.20, s * 0.60, s * 0.28)
      ..close();
    canvas.drawPath(leftInner, innerEarFill);
    canvas.drawPath(rightInner, innerEarFill);

    // 脸
    final faceCenter = Offset(s * 0.5, s * 0.47);
    final faceRadius = s * 0.29;
    canvas.drawCircle(faceCenter, faceRadius, faceFill);
    canvas.drawCircle(faceCenter, faceRadius, stroke);

    // 眼睛
    final eyePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.03
      ..strokeCap = StrokeCap.round
      ..color = lineColor;
    if (sleepy) {
      for (final cx in <double>[0.40, 0.60]) {
        final path = Path()
          ..moveTo(s * (cx - 0.05), s * 0.45)
          ..quadraticBezierTo(s * cx, s * 0.495, s * (cx + 0.05), s * 0.45);
        canvas.drawPath(path, eyePaint);
      }
    } else {
      for (final cx in <double>[0.40, 0.60]) {
        final path = Path()
          ..moveTo(s * (cx - 0.055), s * 0.49)
          ..quadraticBezierTo(s * cx, s * 0.40, s * (cx + 0.055), s * 0.49);
        canvas.drawPath(path, eyePaint);
      }
      // 眼睛下方的小反光点，突出可爱感
      final sparkle = Paint()..color = lineColor.withValues(alpha: 0.35);
      canvas.drawCircle(Offset(s * 0.375, s * 0.455), s * 0.012, sparkle);
      canvas.drawCircle(Offset(s * 0.575, s * 0.455), s * 0.012, sparkle);
    }

    // 鼻子与嘴
    final nose = Path()
      ..moveTo(s * 0.475, s * 0.545)
      ..lineTo(s * 0.525, s * 0.545)
      ..lineTo(s * 0.5, s * 0.575)
      ..close();
    canvas.drawPath(nose, Paint()..color = const Color(0xFFE8A7A7));
    final mouthPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.022
      ..strokeCap = StrokeCap.round
      ..color = lineColor;
    final mouth = Path()
      ..moveTo(s * 0.5, s * 0.575)
      ..quadraticBezierTo(s * 0.47, s * 0.615, s * 0.44, s * 0.60)
      ..moveTo(s * 0.5, s * 0.575)
      ..quadraticBezierTo(s * 0.53, s * 0.615, s * 0.56, s * 0.60);
    canvas.drawPath(mouth, mouthPaint);

    // 胡须
    final whisker = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.018
      ..strokeCap = StrokeCap.round
      ..color = lineColor.withValues(alpha: 0.45);
    for (var i = 0; i < 2; i++) {
      final offsetY = s * (0.53 + i * 0.05);
      canvas.drawLine(
        Offset(s * 0.22, offsetY),
        Offset(s * 0.31, offsetY - s * 0.01),
        whisker,
      );
      canvas.drawLine(
        Offset(s * 0.78, offsetY),
        Offset(s * 0.69, offsetY - s * 0.01),
        whisker,
      );
    }

    // 腮红
    canvas.drawCircle(Offset(s * 0.32, s * 0.545), s * 0.05, blushPaint);
    canvas.drawCircle(Offset(s * 0.68, s * 0.545), s * 0.05, blushPaint);

    // 小饭碗
    if (showBowl) {
      final bowlPath = Path()
        ..moveTo(s * 0.62, s * 0.80)
        ..lineTo(s * 0.90, s * 0.80)
        ..quadraticBezierTo(s * 0.89, s * 0.90, s * 0.76, s * 0.92)
        ..quadraticBezierTo(s * 0.63, s * 0.90, s * 0.62, s * 0.80)
        ..close();
      canvas.drawPath(bowlPath, Paint()..color = SenColors.catWarm);
      canvas.drawPath(bowlPath, stroke);
      final food = Paint()..color = const Color(0xFFC9A36A);
      canvas.drawCircle(Offset(s * 0.70, s * 0.795), s * 0.022, food);
      canvas.drawCircle(Offset(s * 0.76, s * 0.782), s * 0.019, food);
      canvas.drawCircle(Offset(s * 0.82, s * 0.795), s * 0.021, food);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CatPainter oldDelegate) {
    return oldDelegate.sleepy != sleepy ||
        oldDelegate.showBowl != showBowl ||
        oldDelegate.lineColor != lineColor;
  }
}

/// 森系小叶片装饰。
class LeafPainter extends CustomPainter {
  const LeafPainter({
    this.color = SenColors.greenLight,
    this.leafCount = 3,
  });

  final Color color;
  final int leafCount;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: 0.75);
    for (var i = 0; i < leafCount; i++) {
      final t = leafCount == 1 ? 0.5 : i / (leafCount - 1);
      final cx = size.width * (0.15 + 0.7 * t);
      final cy = size.height * (0.55 - 0.3 * math.sin(t * math.pi));
      final scale = size.height * (0.16 + 0.06 * math.sin(t * math.pi));
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(-0.6 + t * 1.2);
      final leaf = Path()
        ..moveTo(0, -scale)
        ..quadraticBezierTo(scale * 0.9, 0, 0, scale)
        ..quadraticBezierTo(-scale * 0.9, 0, 0, -scale)
        ..close();
      canvas.drawPath(leaf, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant LeafPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.leafCount != leafCount;
}

/// 圆点/星点装饰。
class DotDecorPainter extends CustomPainter {
  const DotDecorPainter({
    this.color = SenColors.greenLight,
    this.dotCount = 6,
  });

  final Color color;
  final int dotCount;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    for (var i = 0; i < dotCount; i++) {
      final dx = size.width * random.nextDouble();
      final dy = size.height * random.nextDouble();
      final radius = size.shortestSide * (0.012 + random.nextDouble() * 0.02);
      final paint = Paint()
        ..color = color.withValues(alpha: 0.25 + random.nextDouble() * 0.3);
      canvas.drawCircle(Offset(dx, dy), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant DotDecorPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.dotCount != dotCount;
}

/// 会轻轻上下浮动的森系小猫。
class SenCat extends StatefulWidget {
  const SenCat({
    super.key,
    this.size = 96,
    this.showBowl = true,
    this.sleepy = false,
    this.floating = true,
  });

  final double size;
  final bool showBowl;
  final bool sleepy;
  final bool floating;

  @override
  State<SenCat> createState() => _SenCatState();
}

class _SenCatState extends State<SenCat> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.floating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant SenCat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.floating && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.floating && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, widget.floating ? -4 + 8 * t : 0),
          child: child,
        );
      },
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: CatPainter(
            showBowl: widget.showBowl,
            sleepy: widget.sleepy,
          ),
        ),
      ),
    );
  }
}

/// 叶片 + 圆点的小装饰条。
class SenLeafDecor extends StatelessWidget {
  const SenLeafDecor({super.key, this.width = 64, this.height = 18});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: const CustomPaint(painter: LeafPainter()),
    );
  }
}
