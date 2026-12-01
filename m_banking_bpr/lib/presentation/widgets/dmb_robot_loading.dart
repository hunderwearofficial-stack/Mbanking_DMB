import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Global Bank DMB loading indicator matching SplashScreen's animated emblem
/// (cyan-blue ring, white U-arc, bottom arch, and 3 radiating signal arcs).
/// On light/white backgrounds (`onDark == false`), the emblem sits inside a
/// Deep Cobalt Navy squircle so the white U-arc and cyan strokes stay crisp.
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
      duration: const Duration(milliseconds: 480),
    );
    _fadeAnim = CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutCubic);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutCubic));
    _enterCtrl.forward();

    _loopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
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
            final scale = 0.96 + 0.04 * math.sin(t * 2 * math.pi);

            final emblem = CustomPaint(
              size: Size.square(widget.onDark ? s : s * 0.72),
              painter: _DmbSplashLoaderPainter(pulse: t),
            );

            if (widget.onDark) {
              return Transform.scale(scale: scale, child: emblem);
            }

            return Transform.scale(
              scale: scale,
              child: Container(
                width: s,
                height: s,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF033172), Color(0xFF0F52BA)],
                  ),
                  borderRadius: BorderRadius.circular(s * 0.28),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryNavy.withValues(alpha: 0.22),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Center(child: emblem),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DmbSplashLoaderPainter extends CustomPainter {
  const _DmbSplashLoaderPainter({required this.pulse});

  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final double scale = math.min(size.width, size.height) / 235.0;
    canvas.save();
    canvas.scale(scale, scale);
    canvas.translate(108, 124);
    canvas.rotate(-0.18);

    final Shader ringShader = ui.Gradient.linear(
      const Offset(-24, -32),
      const Offset(24, 16),
      const [Color(0xFF57DDD3), Color(0xFF2EA2CE), Color(0xFF38BDF8)],
      const [0.0, 0.55, 1.0],
    );

    final Shader bottomArchShader = ui.Gradient.linear(
      const Offset(-48, 70),
      const Offset(48, 92),
      const [Color(0xFF57DDD3), Color(0xFF2EA2CE), Color(0xFF38BDF8)],
      const [0.0, 0.5, 1.0],
    );

    final Shader signalShader = ui.Gradient.linear(
      const Offset(0, -82),
      const Offset(82, 0),
      const [Color(0xFF57DDD3), Color(0xFF7DD3FC)],
      const [0.0, 1.0],
    );

    // 1. White cradling U-arc (always crisp against the Deep Cobalt Navy container)
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(0, -4), radius: 46),
      math.pi * 0.04,
      math.pi * 0.92,
      false,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.butt,
    );

    // 2. Cyan-blue downward arch below U-arc
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(0, 108), radius: 46),
      -math.pi * 0.92,
      math.pi * 0.84,
      false,
      Paint()
        ..shader = bottomArchShader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.butt,
    );

    // 3. Center ring
    canvas.drawCircle(
      const Offset(0, -8),
      19,
      Paint()
        ..shader = ringShader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13,
    );

    // 4. 3 Wi-Fi signal arcs pulsing sequentially 1 -> 2 -> 3
    canvas.save();
    canvas.translate(6, -12);
    const arcs = [
      (r: 36.0, delay: 0.0),
      (r: 52.0, delay: 0.22),
      (r: 68.0, delay: 0.44),
    ];
    for (final arc in arcs) {
      final wave = 0.28 + 0.72 * (0.5 + 0.5 * math.sin((pulse - arc.delay) * math.pi * 2));
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: arc.r),
        -math.pi * 0.45,
        math.pi * 0.44,
        false,
        Paint()
          ..shader = signalShader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9.0
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: wave.clamp(0.25, 1.0)),
      );
    }
    canvas.restore();

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DmbSplashLoaderPainter oldDelegate) =>
      oldDelegate.pulse != pulse;
}
