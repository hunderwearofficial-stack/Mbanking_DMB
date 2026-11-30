import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Smooth animated Bank DMB Robot loading indicator with an easeOutCubic
/// entrance transition (inspired by SplashScreen) and gentle living motion:
/// floating bob, subtle head tilt, waving hand, blinking visor eyes, and
/// pulsing antenna signal (no coin-flip or plain spinner ring).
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

class _DmbRobotLoadingState extends State<DmbRobotLoading> with TickerProviderStateMixin {
  late final AnimationController _enterCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;
  late final AnimationController _loopCtrl;

  @override
  void initState() {
    super.initState();
    _enterCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _fadeAnim = CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutCubic);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.14),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutCubic));
    _enterCtrl.forward();

    _loopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _enterCtrl.dispose();
    _loopCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;

    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: AnimatedBuilder(
          animation: _loopCtrl,
          builder: (context, _) {
            final t = _loopCtrl.value;
            final bobY = math.sin(t * 2 * math.pi) * (s * 0.045);
            final tilt = math.sin(t * 2 * math.pi) * 0.045;
            final wave = math.sin(t * 4 * math.pi) * 0.35;
            final blink = (t >= 0.62 && t <= 0.69) ? 0.15 : 1.0;
            final signalPhase = (t * 2) % 1.0;
            final shadowScale = 0.88 + 0.12 * (0.5 - 0.5 * math.sin(t * 2 * math.pi));

            return SizedBox(
              width: s + 16,
              height: s + 16,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Transform.translate(
                    offset: Offset(0, bobY),
                    child: Transform.rotate(
                      angle: tilt,
                      child: CustomPaint(
                        size: Size(s, s * 0.92),
                        painter: _SmartDmbRobotPainter(
                          onDark: widget.onDark,
                          eyeScaleY: blink,
                          waveAngle: wave,
                          signalPhase: signalPhase,
                        ),
                      ),
                    ),
                  ),
                  Transform.scale(
                    scaleX: shadowScale,
                    child: Container(
                      width: s * 0.44,
                      height: math.max(4, s * 0.06),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        color: (widget.onDark ? const Color(0xFF57DDD3) : AppColors.primaryNavy)
                            .withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SmartDmbRobotPainter extends CustomPainter {
  const _SmartDmbRobotPainter({
    required this.onDark,
    required this.eyeScaleY,
    required this.waveAngle,
    required this.signalPhase,
  });

  final bool onDark;
  final double eyeScaleY;
  final double waveAngle;
  final double signalPhase;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bodyColor = onDark ? Colors.white : AppColors.primaryNavy;
    final accentColor = const Color(0xFF57DDD3);
    final visorColor = onDark ? AppColors.primaryNavy : const Color(0xFF0A244D);

    final bodyPaint = Paint()..color = bodyColor;
    final accentPaint = Paint()..color = accentColor;
    final visorPaint = Paint()..color = visorColor;

    // Radiating antenna signal arc above head
    final arcOpacity = (1.0 - signalPhase) * 0.7;
    final signalRect = Rect.fromCircle(
      center: Offset(w * 0.50, h * 0.14),
      radius: w * (0.10 + 0.12 * signalPhase),
    );
    canvas.drawArc(
      signalRect,
      -math.pi * 0.80,
      math.pi * 0.60,
      false,
      Paint()
        ..color = accentColor.withValues(alpha: arcOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.8, w * 0.032)
        ..strokeCap = StrokeCap.round,
    );

    // Antenna stem & glowing orb
    canvas.drawLine(
      Offset(w * 0.50, h * 0.15),
      Offset(w * 0.50, h * 0.25),
      Paint()
        ..color = onDark ? accentColor : AppColors.royalBlue
        ..strokeWidth = w * 0.05
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(w * 0.50, h * 0.13), w * 0.055, accentPaint);

    // Left arm (steady)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.10, h * 0.62, w * 0.10, h * 0.22),
        Radius.circular(w * 0.05),
      ),
      accentPaint,
    );

    // Right arm (smoothly waving)
    canvas.save();
    canvas.translate(w * 0.84, h * 0.64);
    canvas.rotate(-0.45 + waveAngle);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-w * 0.05, -h * 0.18, w * 0.10, h * 0.22),
        Radius.circular(w * 0.05),
      ),
      accentPaint,
    );
    canvas.restore();

    // Ear pods
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.13, h * 0.37, w * 0.08, h * 0.19),
        Radius.circular(w * 0.04),
      ),
      accentPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.79, h * 0.37, w * 0.08, h * 0.19),
        Radius.circular(w * 0.04),
      ),
      accentPaint,
    );

    // Head shell
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.20, h * 0.24, w * 0.60, h * 0.44),
        Radius.circular(w * 0.16),
      ),
      bodyPaint,
    );

    // Visor
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.27, h * 0.33, w * 0.46, h * 0.22),
        Radius.circular(w * 0.09),
      ),
      visorPaint,
    );

    // Blinking glowing eyes
    final eyeH = (w * 0.085) * eyeScaleY;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.39, h * 0.44), width: w * 0.085, height: eyeH),
      accentPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.61, h * 0.44), width: w * 0.085, height: eyeH),
      accentPaint,
    );

    // Friendly smile
    final smilePath = Path()
      ..moveTo(w * 0.41, h * 0.59)
      ..quadraticBezierTo(w * 0.50, h * 0.65, w * 0.59, h * 0.59);
    canvas.drawPath(
      smilePath,
      Paint()
        ..color = onDark ? AppColors.primaryNavy : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.042
        ..strokeCap = StrokeCap.round,
    );

    // Compact torso with DMB cyan chest badge
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.24, h * 0.70, w * 0.52, h * 0.26),
        Radius.circular(w * 0.12),
      ),
      bodyPaint,
    );
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.83),
      w * 0.075,
      Paint()..color = accentColor.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant _SmartDmbRobotPainter oldDelegate) =>
      oldDelegate.onDark != onDark ||
      oldDelegate.eyeScaleY != eyeScaleY ||
      oldDelegate.waveAngle != waveAngle ||
      oldDelegate.signalPhase != signalPhase;
}
