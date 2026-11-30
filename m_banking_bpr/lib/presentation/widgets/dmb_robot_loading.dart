import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Animated DMB Loading indicator that smoothly flips/morphs between the
/// official Bank DMB logo and an animated Bank DMB Robot, then back again.
class DmbRobotLoading extends StatefulWidget {
  const DmbRobotLoading({
    super.key,
    this.size = 76,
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
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        // 0.00..0.35: DMB Logo
        // 0.35..0.50: 3D flip -> Robot
        // 0.50..0.85: Animated Robot (bounce + blink)
        // 0.85..1.00: 3D flip -> DMB Logo
        double angle = 0;
        bool showRobot = false;

        if (t < 0.35) {
          angle = 0;
          showRobot = false;
        } else if (t < 0.50) {
          final p = (t - 0.35) / 0.15;
          angle = p * math.pi;
          showRobot = p >= 0.5;
        } else if (t < 0.85) {
          angle = math.pi;
          showRobot = true;
        } else {
          final p = (t - 0.85) / 0.15;
          angle = math.pi + p * math.pi;
          showRobot = p < 0.5;
        }

        // Gentle floating bounce
        final bounce = math.sin(t * math.pi * 4) * 3.0;
        // Blink during robot phase (around t = 0.65..0.72)
        final blink = (t >= 0.65 && t <= 0.72) ? 0.15 : 1.0;

        final displayAngle = showRobot ? angle - math.pi : angle;

        return SizedBox(
          width: widget.size + 18,
          height: widget.size + 18,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Rotating gradient ring around the emblem
              Transform.rotate(
                angle: t * 2 * math.pi,
                child: Container(
                  width: widget.size + 14,
                  height: widget.size + 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        const Color(0xFF57DDD3),
                        AppColors.royalBlue,
                        AppColors.primaryNavy.withValues(alpha: 0.12),
                        const Color(0xFF57DDD3),
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                width: widget.size + 6,
                height: widget.size + 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.onDark ? AppColors.primaryNavy : Colors.white,
                ),
              ),
              Transform.translate(
                offset: Offset(0, bounce),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0018)
                    ..rotateY(displayAngle),
                  child: showRobot
                      ? CustomPaint(
                          size: Size(widget.size * 0.72, widget.size * 0.72),
                          painter: _DmbRobotPainter(eyeScaleY: blink),
                        )
                      : Padding(
                          padding: EdgeInsets.all(widget.size * 0.14),
                          child: Image.asset(
                            widget.onDark
                                ? 'assets/images/mydmb_logo_official.png'
                                : 'assets/images/mydmb_logo_light.png',
                            width: widget.size * 0.72,
                            height: widget.size * 0.72,
                            fit: BoxFit.contain,
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DmbRobotPainter extends CustomPainter {
  const _DmbRobotPainter({required this.eyeScaleY});
  final double eyeScaleY;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final navyPaint = Paint()..color = AppColors.primaryNavy;
    final cyanPaint = Paint()..color = const Color(0xFF57DDD3);
    final whitePaint = Paint()..color = Colors.white;

    // Antenna stem + glowing orb
    canvas.drawLine(
      Offset(w * 0.50, h * 0.12),
      Offset(w * 0.50, h * 0.24),
      Paint()
        ..color = AppColors.primaryNavy
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(w * 0.50, h * 0.10), w * 0.08, cyanPaint);

    // Side ears
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.06, h * 0.40, w * 0.10, h * 0.24), const Radius.circular(4)),
      cyanPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.84, h * 0.40, w * 0.10, h * 0.24), const Radius.circular(4)),
      cyanPaint,
    );

    // Robot head
    final head = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.14, h * 0.24, w * 0.72, h * 0.58),
      Radius.circular(w * 0.20),
    );
    canvas.drawRRect(head, navyPaint);

    // Visor screen
    final visor = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.22, h * 0.34, w * 0.56, h * 0.32),
      Radius.circular(w * 0.11),
    );
    canvas.drawRRect(visor, Paint()..color = const Color(0xFF0A2A66));

    // Animated blinking eyes
    final eyeH = (h * 0.12) * eyeScaleY;
    final eyeY = h * 0.47 - (eyeH / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.33, eyeY, w * 0.10, eyeH), const Radius.circular(4)),
      cyanPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.57, eyeY, w * 0.10, eyeH), const Radius.circular(4)),
      cyanPaint,
    );

    // Cheerful smile
    final smile = Path()
      ..moveTo(w * 0.38, h * 0.71)
      ..quadraticBezierTo(w * 0.50, h * 0.78, w * 0.62, h * 0.71);
    canvas.drawPath(
      smile,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );

    // Small chest badge accent
    canvas.drawCircle(Offset(w * 0.50, h * 0.90), w * 0.05, whitePaint);
    canvas.drawCircle(Offset(w * 0.50, h * 0.90), w * 0.05, cyanPaint);
  }

  @override
  bool shouldRepaint(covariant _DmbRobotPainter oldDelegate) => oldDelegate.eyeScaleY != eyeScaleY;
}
