import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/content/app_content.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/auth/auth_state.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import '../home/home_screen.dart';
import 'forgot_password_screen.dart';
import 'terms_conditions_screen.dart';

class LoginPasswordScreen extends StatefulWidget {
  final String savedIdentifier;

  const LoginPasswordScreen({
    super.key,
    required this.savedIdentifier,
  });

  @override
  State<LoginPasswordScreen> createState() => _LoginPasswordScreenState();
}

class _LoginPasswordScreenState extends State<LoginPasswordScreen> {
  static const String _savedIdentifierPrefKey = 'dmb_saved_login_identifier';

  late final TextEditingController _identifierController;
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _lastLoginWasBiometric = false;
  bool _showIdentifierField = false;
  BiometricCapability? _biometricCapability;

  @override
  void initState() {
    super.initState();
    _identifierController = TextEditingController(text: widget.savedIdentifier.trim());
    _showIdentifierField = widget.savedIdentifier.trim().isEmpty;
    _loadCapabilities();
  }

  Future<void> _loadCapabilities() async {
    try {
      final storage = context.read<AuthCubit>().authRepository.secureStorage;
      final fallbackId = _identifierController.text.trim().isEmpty
          ? (await storage.getPhoneNumber() ?? await storage.getUsername() ?? '')
          : _identifierController.text.trim();
      final bioCap = await BiometricAuthService.checkCapability();
      if (!mounted) return;
      setState(() {
        if (_identifierController.text.trim().isEmpty && fallbackId.trim().isNotEmpty) {
          _identifierController.text = fallbackId.trim();
          _showIdentifierField = false;
        }
        _biometricCapability = bioCap;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _saveIdentifier(String identifier) async {
    try {
      final storage = context.read<AuthCubit>().authRepository.secureStorage;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_savedIdentifierPrefKey, identifier);
      await storage.saveUsername(identifier);
    } catch (_) {}
  }

  void _onLogin() {
    final identifier = _identifierController.text.trim();
    final password = _passwordController.text.trim();

    if (identifier.isEmpty) {
      AppToast.showWarning(context, 'No. HP wajib diisi untuk perangkat baru', title: 'Validasi Login');
      return;
    }
    if (password.isEmpty) {
      AppToast.showWarning(context, 'Kata sandi wajib diisi', title: 'Validasi Login');
      return;
    }

    _lastLoginWasBiometric = false;
    _saveIdentifier(identifier);
    context.read<AuthCubit>().login(
          identifier: identifier,
          password: password,
        );
  }

  Future<void> _onBiometricLogin() async {
    final storage = context.read<AuthCubit>().authRepository.secureStorage;
    final isBio = await storage.isBiometricEnabled();

    if (!isBio) {
      if (!mounted) return;
      AppToast.showWarning(
        context,
        'Login Biometrik belum diaktifkan. Silakan masuk dengan kata sandi terlebih dahulu, lalu aktifkan di Pengaturan Keamanan.',
        title: 'Biometrik',
      );
      return;
    }

    final result = await BiometricAuthService.authenticate(
      reason: 'Pindai sidik jari atau Face ID Anda untuk masuk ke DMB',
    );
    if (result.success && mounted) {
      _lastLoginWasBiometric = true;
      context.read<AuthCubit>().loginWithBiometric();
    } else if (result.errorMessage != null && mounted) {
      AppToast.showWarning(context, result.errorMessage!, title: 'Biometrik');
    }
  }

  @override
  Widget build(BuildContext context) {
    final showBiometricButton = _biometricCapability?.canAuthenticate ?? false;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) async {
          if (state is AuthAuthenticated) {
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('dmb_onboarding_done', true);
            } catch (_) {}
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              PageRouteBuilder(
                pageBuilder: (_, __, ___) => const HomeScreen(),
                transitionsBuilder: (_, animation, __, child) =>
                    FadeTransition(opacity: animation, child: child),
                transitionDuration: const Duration(milliseconds: 350),
              ),
              (_) => false,
            );
          } else if (state is AuthError) {
            if (state.requiresTermsConsent) {
              AppToast.showInfo(
                context,
                'Silakan baca dan setujui Syarat & Ketentuan yang berlaku terlebih dahulu.',
                title: 'Persetujuan S&K',
              );
              Navigator.of(context).push(
                PageRouteBuilder(
                  pageBuilder: (termsCtx, __, ___) => TermsConditionsScreen(
                    onAccepted: () {
                      Navigator.of(termsCtx).pop();
                      if (!mounted) return;
                      if (_lastLoginWasBiometric) {
                        context.read<AuthCubit>().loginWithBiometric();
                      } else if (_passwordController.text.trim().isNotEmpty) {
                        _onLogin();
                      }
                    },
                  ),
                  transitionsBuilder: (_, animation, __, child) =>
                      FadeTransition(opacity: animation, child: child),
                  transitionDuration: const Duration(milliseconds: 350),
                ),
              );
              return;
            }
            AppToast.showError(context, state.message, title: 'Gagal Masuk');
          }
        },
        builder: (context, state) {
          final isLoading = state is AuthLoading;

          return AuthSwooshCanvas(
            navyHeaderHeight: 235,
            child: Column(
              children: [
                AuthTopHeader(
                  onBack: () => Navigator.of(context).pop(),
                  eyebrow: 'AKSES AMAN',
                  title: 'Masukkan Kata Sandi',
                  icon: Icons.lock_outline_rounded,
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            AppContent.text('login.title'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AuthUiTokens.titleDark,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _showIdentifierField
                                ? 'Masukkan No. HP terdaftar dan kata sandi akun Mobile Banking Anda.'
                                : AppContent.text('login.subtitle'),
                            style: const TextStyle(
                              fontSize: 13,
                              color: AuthUiTokens.textMuted,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 22),
                          if (_showIdentifierField) ...[
                            const Text(
                              'No. HP Terdaftar',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AuthUiTokens.titleDark,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _identifierController,
                              keyboardType: TextInputType.phone,
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                hintText: 'Contoh: 081234567890',
                                prefixIcon: const Icon(Icons.phone_android_rounded, color: AuthUiTokens.royalBlue),
                                filled: true,
                                fillColor: AuthUiTokens.inputFill,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: const BorderSide(color: AuthUiTokens.inputBorder),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          const Text(
                            'Kata Sandi',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AuthUiTokens.titleDark,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _passwordController,
                            autofocus: !_showIdentifierField,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => isLoading ? null : _onLogin(),
                            decoration: InputDecoration(
                              hintText: 'Masukkan kata sandi',
                              prefixIcon: const Icon(Icons.lock_outline_rounded, color: AuthUiTokens.royalBlue),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                  color: AuthUiTokens.textMuted,
                                ),
                                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                              ),
                              filled: true,
                              fillColor: AuthUiTokens.inputFill,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(color: AuthUiTokens.inputBorder),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                                );
                              },
                              child: const Text(
                                'Lupa Kata Sandi?',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AuthUiTokens.deepCobalt,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          AuthGradientButton(
                            label: isLoading ? 'Memproses...' : 'Masuk Sekarang',
                            isLoading: isLoading,
                            onPressed: isLoading ? null : _onLogin,
                          ),
                          if (showBiometricButton) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: isLoading ? null : _onBiometricLogin,
                              icon: const Icon(Icons.fingerprint_rounded, color: AuthUiTokens.deepCobalt),
                              label: const Text(
                                'Masuk dengan Biometrik',
                                style: TextStyle(fontWeight: FontWeight.w700, color: AuthUiTokens.deepCobalt),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                side: const BorderSide(color: AuthUiTokens.deepCobalt),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
