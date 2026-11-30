import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/content/app_content.dart';
import '../../../core/services/terms_consent_store.dart';
import '../../widgets/auth_ui_kit.dart';
import '../auth/activation_screen.dart';
import '../auth/new_account_onboarding_screen.dart';
import '../auth/terms_conditions_screen.dart';

/// Wondr-style Onboarding shown before the user has successfully registered/logged in
/// on this device: asks whether the user already has a Bank DMB account ("rekening") or not.
/// Once registration or login succeeds, SplashScreen skips this and goes straight to LoginScreen.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  PageRoute<void> _slideRoute(Widget page) {
    return PageRouteBuilder<void>(
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, animation, __, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1.0, 0.0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
          child: child,
        );
      },
      transitionDuration: const Duration(milliseconds: 300),
    );
  }

  Future<void> _startExistingAccount(BuildContext context) async {
    if (!TermsConsentStore.instance.hasAccepted) {
      final accepted = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (termsCtx) => TermsConditionsScreen(
            onAccepted: () => Navigator.of(termsCtx).pop(true),
          ),
        ),
      );
      if (accepted != true || !context.mounted) return;
    }
    Navigator.of(context).push(_slideRoute(const ActivationScreen()));
  }

  Future<void> _startNewAccount(BuildContext context) async {
    if (!TermsConsentStore.instance.hasAccepted) {
      final accepted = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (termsCtx) => TermsConditionsScreen(
            onAccepted: () => Navigator.of(termsCtx).pop(true),
          ),
        ),
      );
      if (accepted != true || !context.mounted) return;
    }
    Navigator.of(context).push(_slideRoute(const NewAccountOnboardingScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final title = AppContent.text('onboarding.title').trim().isNotEmpty
        ? AppContent.text('onboarding.title').trim()
        : 'Selamat Datang di DMB';
    final subtitle = AppContent.text('onboarding.subtitle').trim().isNotEmpty
        ? AppContent.text('onboarding.subtitle').trim()
        : 'Kelola tabungan, deposito, dan kredit Bank DMB lebih mudah, aman, dan cepat.';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AuthUiTokens.deepCobalt,
        body: Stack(
          children: [
            Positioned.fill(
              child: ContentImage(
                'onboarding.background',
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.2),
                placeholder: Image.asset(
                  'assets/images/home_header_landmark.jpg',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.2),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AuthUiTokens.deepCobalt.withValues(alpha: 0.62),
                      AuthUiTokens.deepCobalt.withValues(alpha: 0.52),
                      AuthUiTokens.deepCobalt.withValues(alpha: 0.84),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),

            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Image.asset(
                          'assets/images/mydmb_logo_official.png',
                          height: 40,
                          fit: BoxFit.contain,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                          ),
                          child: const Text(
                            'Diawasi OJK & LPS',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: constraints.maxHeight),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 116,
                                    height: 116,
                                    padding: const EdgeInsets.all(3.5),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFF57DDD3), Color(0xFF118CE0)],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF57DDD3).withValues(alpha: 0.35),
                                          blurRadius: 24,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: Image.asset(
                                        'assets/images/dmb_mascot_welcome.jpg',
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    title,
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      height: 1.22,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    subtitle,
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white.withValues(alpha: 0.86),
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Bottom Sheet: Tanya punya rekening Bank DMB atau belum
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Sudah punya rekening Bank DMB?',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AuthUiTokens.titleDark,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Pilih sesuai kondisi Anda untuk mulai menggunakan DMB.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AuthUiTokens.textMuted),
                          ),
                          const SizedBox(height: 16),
                          AuthGradientButton(
                            label: 'Sudah Punya Rekening',
                            onPressed: () => _startExistingAccount(context),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              onPressed: () => _startNewAccount(context),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AuthUiTokens.deepCobalt,
                                side: const BorderSide(color: AuthUiTokens.deepCobalt, width: 1.5),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                              ),
                              child: const Text(
                                'Belum Punya Rekening',
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
