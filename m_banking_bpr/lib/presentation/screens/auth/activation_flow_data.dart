import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/auth_ui_kit.dart';

/// Shared mutable state passed across each separate activation page.
class ActivationFlowData {
  String accountNo = '';
  String phone = '';
  String sessionId = '';
  String maskedPhone = '';
  String fullName = '';
  String suggestedUsername = '';
  bool isReactivation = false;
  String ktpBase64 = '';
  String nikOcr = '';
  String ocrName = '';
  String password = '';
  String pin = '';
}

/// Formats digits into 4-digit groups separated by spaces (e.g. `1080 0012 3456`).
class AccountNumberGroupFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final clamped = digits.length > 20 ? digits.substring(0, 20) : digits;
    final buf = StringBuffer();
    for (int i = 0; i < clamped.length; i++) {
      if (i > 0 && i % 4 == 0) buf.write(' ');
      buf.write(clamped[i]);
    }
    final formatted = buf.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

PageRoute<T> buildWondrPageRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, animation, __, child) {
      final slide = Tween<Offset>(begin: const Offset(1.0, 0.0), end: Offset.zero).animate(
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      );
      return SlideTransition(position: slide, child: child);
    },
    transitionDuration: const Duration(milliseconds: 280),
  );
}

/// Wondr-style full-white animated step scaffold:
/// - Clean top back button + minimal progress indicator (no heavy navy header)
/// - Gentle floating animated hero illustration/icon at the top
/// - Pinned bottom CTA button
class WondrStepScaffold extends StatefulWidget {
  const WondrStepScaffold({
    super.key,
    required this.step,
    required this.totalSteps,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.bottomAction,
    this.heroIcon,
    this.useMascot = false,
  });

  final int step;
  final int totalSteps;
  final String title;
  final String subtitle;
  final Widget body;
  final Widget bottomAction;
  final IconData? heroIcon;
  final bool useMascot;

  @override
  State<WondrStepScaffold> createState() => _WondrStepScaffoldState();
}

class _WondrStepScaffoldState extends State<WondrStepScaffold> with SingleTickerProviderStateMixin {
  late final AnimationController _floatCtrl;
  late final Animation<double> _floatAnim;

  @override
  void initState() {
    super.initState();
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _floatAnim = Tween<double>(begin: -5, end: 5).animate(
      CurvedAnimation(parent: _floatCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              // Minimalist top navigation + pill step progress
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 20, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AuthUiTokens.titleDark),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFF1F5F9),
                        shape: const CircleBorder(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: widget.step / widget.totalSteps,
                          minHeight: 6,
                          backgroundColor: const Color(0xFFE2E8F0),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF57DDD3)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AuthUiTokens.softBlueBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${widget.step}/${widget.totalSteps}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AuthUiTokens.deepCobalt,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Main Scrollable Content
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Animated floating hero
                      AnimatedBuilder(
                        animation: _floatAnim,
                        builder: (_, child) => Transform.translate(
                          offset: Offset(0, _floatAnim.value),
                          child: child,
                        ),
                        child: widget.useMascot
                            ? Container(
                                width: 76,
                                height: 76,
                                padding: const EdgeInsets.all(2.5),
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [Color(0xFF57DDD3), AuthUiTokens.royalBlue],
                                  ),
                                ),
                                child: ClipOval(
                                  child: Image.asset('assets/images/dmb_mascot_welcome.jpg', fit: BoxFit.cover),
                                ),
                              )
                            : Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      const Color(0xFF57DDD3).withValues(alpha: 0.25),
                                      AuthUiTokens.softBlueBg,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Icon(
                                  widget.heroIcon ?? Icons.verified_user_rounded,
                                  color: AuthUiTokens.deepCobalt,
                                  size: 30,
                                ),
                              ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: AuthUiTokens.titleDark,
                          letterSpacing: -0.5,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.subtitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AuthUiTokens.textMuted,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 26),
                      widget.body,
                    ],
                  ),
                ),
              ),

              // Pinned Bottom CTA
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: widget.bottomAction,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
