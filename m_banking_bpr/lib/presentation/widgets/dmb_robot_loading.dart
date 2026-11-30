import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Single sleek Bank DMB Robot loading indicator with "3 Sekawan" unity motifs
/// built into one robot: a 3-node harmonic tri-antenna crest and a 3-core
/// chest emblem, paired with smooth easeOutCubic entrance & living motion.
class DmbRobotLoading extends StatefulWidget {
  const DmbRobotLoading({
    super.key,
    this.size = 92,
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
    final s = widget.size * 1.35;

    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: AnimatedBuilder(
          animation: _loopCtrl,
          builder: (context, _) {
            final t = _loopCtrl.value;
            final bobY = math.sin(t * 2 * math.pi) * (s * 0.045);
            final tilt = math.sin(t * 2 * math.pi) * 0.04;
            final wave = math.sin(t * 4 * math.pi) * 0.36;
            final blink = (t >= 0.62 && t <= 0.69) ? 0.15 : 1.0;
            final shadowScale = 0.88 + 0.12 * (0.5 - 0.5 * math.sin(t * 2 * math.pi));

            return SizedBox(
              width: s + 20,
              height: s + 20,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Transform.translate(
                    offset: Offset(0, bobY),
                    child: Transform.rotate(
                      angle: tilt,
                      child: CustomPaint(
                        size: Size(s, s * 0.96),
                        painter: _TigaSekawanRobotPainter(
                          t: t,
                          onDark: widget.onDark,
                          eyeScaleY: blink,
                          waveAngle: wave,
                        ),
                      ),
                    ),
                  ),
                  Transform.scale(
                    scaleX: shadowScale,
                    child: Container(
                      width: s * 0.46,
                      height: math.max(4, s * 0.055),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        color: (widget.onDark ? const Color(0xFF57DDD3) : AppColors.primaryNavy)
                            .withValues(alpha: 0.16),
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

class _TigaSekawanRobotPainter extends CustomPainter {
  const _TigaSekawanRobotPainter({
    required this.t,
    required this.onDark,
    required this.eyeScaleY,
    required this.waveAngle,
  });

  final double t;
  final bool onDark;
  final double eyeScaleY;
  final double waveAngle;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final cyan = const Color(0xFF57DDD3);
    final royal = const Color(0xFF2563EB);
    final gold = const Color(0xFFFBBF24);

    final shellPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: onDark
            ? [Colors.white, const Color(0xFFE2E8F0)]
            : [const Color(0xFF0F4C9E), AppColors.primaryNavy],
      ).createShader(Rect.fromLTWH(w * 0.16, h * 0.22, w * 0.68, h * 0.74));

    final visorPaint = Paint()
      ..color = onDark ? AppColors.primaryNavy : const Color(0xFF071A3A);

    // Subtle glowing aura behind robot
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.56),
      w * 0.44,
      Paint()
        ..shader = RadialGradient(
          colors: [
            cyan.withValues(alpha: onDark ? 0.22 : 0.14),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: Offset(w * 0.50, h * 0.56), radius: w * 0.44)),
    );

    // "3 Sekawan" Tri-Antenna Crest (3 connected harmonic nodes)
    final p1 = 0.55 + 0.45 * math.sin(t * 2 * math.pi);
    final p2 = 0.55 + 0.45 * math.sin((t + 0.33) * 2 * math.pi);
    final p3 = 0.55 + 0.45 * math.sin((t + 0.66) * 2 * math.pi);

    final stemPaint = Paint()
      ..color = onDark ? cyan : AppColors.royalBlue
      ..strokeWidth = math.max(1.6, w * 0.036)
      ..strokeCap = StrokeCap.round;

    final n1 = Offset(w * 0.36, h * 0.14);
    final n2 = Offset(w * 0.50, h * 0.09);
    final n3 = Offset(w * 0.64, h * 0.14);

    canvas.drawLine(n1, Offset(w * 0.41, h * 0.25), stemPaint);
    canvas.drawLine(n2, Offset(w * 0.50, h * 0.25), stemPaint);
    canvas.drawLine(n3, Offset(w * 0.59, h * 0.25), stemPaint);

    // Subtle arc linking the 3 nodes
    canvas.drawArc(
      Rect.fromLTRB(w * 0.34, h * 0.08, w * 0.66, h * 0.22),
      math.pi * 1.05,
      math.pi * 0.90,
      false,
      Paint()
        ..color = cyan.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, w * 0.02),
    );

    canvas.drawCircle(n1, w * 0.044, Paint()..color = royal.withValues(alpha: p1));
    canvas.drawCircle(n2, w * 0.052, Paint()..color = gold.withValues(alpha: p2));
    canvas.drawCircle(n3, w * 0.044, Paint()..color = cyan.withValues(alpha: p3));

    // Left arm (steady)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.11, h * 0.64, w * 0.095, h * 0.20),
        Radius.circular(w * 0.048),
      ),
      Paint()..color = cyan,
    );

    // Right arm (smoothly waving)
    canvas.save();
    canvas.translate(w * 0.84, h * 0.66);
    canvas.rotate(-0.45 + waveAngle);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-w * 0.048, -h * 0.16, w * 0.095, h * 0.20),
        Radius.circular(w * 0.048),
      ),
      Paint()..color = cyan,
    );
    canvas.restore();

    // Ear pods
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.13, h * 0.36, w * 0.075, h * 0.18),
        Radius.circular(w * 0.04),
      ),
      Paint()..color = cyan,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.795, h * 0.36, w * 0.075, h * 0.18),
        Radius.circular(w * 0.04),
      ),
      Paint()..color = cyan,
    );

    // Head shell
    final headRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.20, h * 0.23, w * 0.60, h * 0.43),
      Radius.circular(w * 0.16),
    );
    canvas.drawRRect(headRect, shellPaint);

    // Gloss highlight on top-left of head
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.25, h * 0.255, w * 0.34, h * 0.045),
        Radius.circular(w * 0.03),
      ),
      Paint()..color = Colors.white.withValues(alpha: onDark ? 0.5 : 0.16),
    );

    // Visor
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.27, h * 0.32, w * 0.46, h * 0.21),
        Radius.circular(w * 0.09),
      ),
      visorPaint,
    );

    // Blinking glowing cyan eyes
    final eyeH = math.max(1.5, w * 0.085 * eyeScaleY);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.39, h * 0.425), width: w * 0.085, height: eyeH),
      Paint()..color = cyan,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.61, h * 0.425), width: w * 0.085, height: eyeH),
      Paint()..color = cyan,
    );

    // Friendly smile
    final smile = Path()
      ..moveTo(w * 0.41, h * 0.58)
      ..quadraticBezierTo(w * 0.50, h * 0.64, w * 0.59, h * 0.58);
    canvas.drawPath(
      smile,
      Paint()
        ..color = onDark ? AppColors.primaryNavy : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, w * 0.038)
        ..strokeCap = StrokeCap.round,
    );

    // Torso
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.24, h * 0.69, w * 0.52, h * 0.26),
        Radius.circular(w * 0.12),
      ),
      shellPaint,
    );

    // "3 Sekawan" Tri-Core Unity Emblem on Chest (3 linked cores in a triangle)
    final cTop = Offset(w * 0.50, h * 0.77);
    final cLeft = Offset(w * 0.43, h * 0.86);
    final cRight = Offset(w * 0.57, h * 0.86);
    final linkCorePaint = Paint()
      ..color = Colors.white.withValues(alpha: onDark ? 0.5 : 0.4)
      ..strokeWidth = math.max(1.2, w * 0.02);
    canvas.drawLine(cTop, cLeft, linkCorePaint);
    canvas.drawLine(cLeft, cRight, linkCorePaint);
    canvas.drawLine(cRight, cTop, linkCorePaint);

    canvas.drawCircle(cTop, w * 0.036, Paint()..color = gold.withValues(alpha: p2));
    canvas.drawCircle(cLeft, w * 0.034, Paint()..color = royal.withValues(alpha: p1));
    canvas.drawCircle(cRight, w * 0.034, Paint()..color = cyan.withValues(alpha: p3));
  }

  @override
  bool shouldRepaint(covariant _TigaSekawanRobotPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.onDark != onDark ||
      oldDelegate.eyeScaleY != eyeScaleY ||
      oldDelegate.waveAngle != waveAngle;
}
