import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Clean, modern Bank DMB loading indicator with a smooth continuous
/// gradient arc ring and subtle breathing official emblem (no jarring flips).
class DmbRobotLoading extends StatefulWidget {
  const DmbRobotLoading({
    super.key,
    this.size = 64,
    this.onDark = false,
  });

  final double size;
  final bool onDark;

  @override
  State<DmbRobotLoading> createState() => _DmbRobotLoadingState();
}

class _DmbRobotLoadingState extends State<DmbRobotLoading> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outer = widget.size;
    final logoSize = outer * 0.56;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final pulse = 0.96 + 0.04 * math.sin(t * 2 * math.pi);

        return SizedBox(
          width: outer,
          height: outer,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle soft track ring
              Container(
                width: outer,
                height: outer,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.onDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : AppColors.royalBlue.withValues(alpha: 0.04),
                ),
              ),
              // Smooth continuous rotating arc
              Transform.rotate(
                angle: t * 2 * math.pi,
                child: CustomPaint(
                  size: Size(outer, outer),
                  painter: _SmoothArcPainter(onDark: widget.onDark),
                ),
              ),
              // Official Bank DMB emblem with gentle breathing scale
              Transform.scale(
                scale: pulse,
                child: Image.asset(
                  widget.onDark
                      ? 'assets/images/mydmb_logo_official.png'
                      : 'assets/images/mydmb_logo_light.png',
                  width: logoSize,
                  height: logoSize,
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SmoothArcPainter extends CustomPainter {
  const _SmoothArcPainter({required this.onDark});
  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = math.max(3.0, size.width * 0.055);
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);

    // Faint full track
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = onDark
          ? Colors.white.withValues(alpha: 0.14)
          : AppColors.primaryNavy.withValues(alpha: 0.09);
    canvas.drawArc(rect, 0, 2 * math.pi, false, trackPaint);

    // Smooth gradient arc
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 1.55 * math.pi,
        colors: onDark
            ? [
                Colors.white.withValues(alpha: 0.0),
                const Color(0xFF57DDD3),
                Colors.white,
              ]
            : [
                AppColors.royalBlue.withValues(alpha: 0.0),
                const Color(0xFF57DDD3),
                AppColors.primaryNavy,
              ],
      ).createShader(rect);

    canvas.drawArc(rect, 0, 1.55 * math.pi, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _SmoothArcPainter oldDelegate) =>
      oldDelegate.onDark != onDark;
}
