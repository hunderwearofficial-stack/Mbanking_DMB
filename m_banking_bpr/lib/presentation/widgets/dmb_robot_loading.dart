import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Modern Bank DMB loading indicator with smooth radiating signal ripples,
/// gentle floating motion, and a seamless easeInOut fade-scale transition
/// (no jarring 180-degree back-and-forth flip or plain spinner ring).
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
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outer = widget.size + 22;
    final coreSize = widget.size * 0.78;
    final logoSize = coreSize * 0.62;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final floatY = math.sin(t * 2 * math.pi) * 3.5;
        final breath = 0.96 + 0.05 * math.sin(t * 2 * math.pi);

        // Two staggered radiating ripple waves (0..1)
        final wave1 = t;
        final wave2 = (t + 0.5) % 1.0;

        // Smooth ease-in-out shimmer sweep across the core
        final glowAlpha = 0.14 + 0.12 * (0.5 + 0.5 * math.sin(t * 2 * math.pi));

        return SizedBox(
          width: outer,
          height: outer,
          child: Stack(
            alignment: Alignment.center,
            children: [
              _buildRipple(outer, wave1),
              _buildRipple(outer, wave2),
              Transform.translate(
                offset: Offset(0, floatY),
                child: Transform.scale(
                  scale: breath,
                  child: Container(
                    width: coreSize,
                    height: coreSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: widget.onDark
                          ? const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF0A4DA8), AppColors.primaryNavy],
                            )
                          : const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Colors.white, Color(0xFFF0F6FF)],
                            ),
                      border: Border.all(
                        color: widget.onDark
                            ? const Color(0xFF57DDD3).withValues(alpha: 0.45)
                            : AppColors.royalBlue.withValues(alpha: 0.16),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (widget.onDark ? const Color(0xFF57DDD3) : AppColors.royalBlue)
                              .withValues(alpha: glowAlpha),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Image.asset(
                        widget.onDark
                            ? 'assets/images/mydmb_logo_official.png'
                            : 'assets/images/mydmb_logo_light.png',
                        width: logoSize,
                        height: logoSize,
                        fit: BoxFit.contain,
                      ),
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

  Widget _buildRipple(double maxSize, double progress) {
    final eased = Curves.easeOutCubic.transform(progress);
    final size = maxSize * (0.58 + 0.42 * eased);
    final opacity = (1.0 - eased) * (widget.onDark ? 0.35 : 0.28);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: (widget.onDark ? const Color(0xFF57DDD3) : AppColors.royalBlue)
              .withValues(alpha: opacity),
          width: 2.0 * (1.0 - 0.5 * eased),
        ),
      ),
    );
  }
}
