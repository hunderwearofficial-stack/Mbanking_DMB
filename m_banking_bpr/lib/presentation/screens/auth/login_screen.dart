import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/content/app_content.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../../../core/services/terms_consent_store.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/auth/auth_state.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import '../home/home_screen.dart';
import '../profile/company_profile_screen.dart';
import 'activation_screen.dart';
import 'forgot_password_screen.dart';
import 'terms_conditions_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const String _rememberMePrefKey = 'dmb_remember_me';
  static const String _savedIdentifierPrefKey = 'dmb_saved_login_identifier';

  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _promoController = PageController();
  int _promoIndex = 0;
  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _lastLoginWasBiometric = false;
  BiometricCapability? _biometricCapability;

  @override
  void initState() {
    super.initState();
    _loadSavedUsername();
  }

  Future<void> _loadSavedUsername() async {
    try {
      final storage = context.read<AuthCubit>().authRepository.secureStorage;
      final prefs = await SharedPreferences.getInstance();
      final remember = prefs.getBool(_rememberMePrefKey) ?? false;
      String? savedUser;
      if (remember) {
        savedUser = prefs.getString(_savedIdentifierPrefKey);
        if (savedUser == null || savedUser.isEmpty) {
          savedUser = await storage.getUsername() ?? await storage.getPhoneNumber();
        }
      }
      final bioCap = await BiometricAuthService.checkCapability();

      if (mounted) {
        setState(() {
          _rememberMe = remember;
          if (remember && savedUser != null && savedUser.isNotEmpty && _usernameController.text.isEmpty) {
            _usernameController.text = savedUser;
          }
          _biometricCapability = bioCap;
        });
      }
    } catch (_) {}
  }

  Future<void> _persistRememberMePreference(String identifier) async {
    try {
      final storage = context.read<AuthCubit>().authRepository.secureStorage;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_rememberMePrefKey, _rememberMe);
      if (_rememberMe) {
        await prefs.setString(_savedIdentifierPrefKey, identifier);
        await storage.saveUsername(identifier);
      } else {
        await prefs.remove(_savedIdentifierPrefKey);
        await storage.clearSavedLoginIdentifier();
      }
    } catch (_) {}
  }

  Future<void> _onToggleRememberMe() async {
    final nextVal = !_rememberMe;
    setState(() => _rememberMe = nextVal);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_rememberMePrefKey, nextVal);
      if (!nextVal) {
        await prefs.remove(_savedIdentifierPrefKey);
        if (mounted) {
          await context.read<AuthCubit>().authRepository.secureStorage.clearSavedLoginIdentifier();
        }
      }
    } catch (_) {}
  }

  Future<void> _onBiometricLogin() async {
    final storage = context.read<AuthCubit>().authRepository.secureStorage;
    final isBio = await storage.isBiometricEnabled();

    if (!isBio) {
      _showWarning(
        'Login Biometrik belum diaktifkan. Silakan login dengan password terlebih dahulu, lalu aktifkan di menu Profil > Pengaturan Keamanan.',
      );
      return;
    }

    final result = await BiometricAuthService.authenticate(
      reason: 'Pindai sidik jari atau Face ID Anda untuk masuk ke DMB',
    );

    if (result.success) {
      if (mounted) {
        _lastLoginWasBiometric = true;
        context.read<AuthCubit>().loginWithBiometric();
      }
    } else if (result.errorMessage != null) {
      _showWarning(result.errorMessage!);
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _promoController.dispose();
    super.dispose();
  }

  void _onLogin() {
    final username = _usernameController.text.trim();
    final password = _passwordController.text.trim();

    if (username.isEmpty) {
      _showWarning('Username / ID Pengguna wajib diisi');
      return;
    }

    if (password.isEmpty) {
      _showWarning('Kata sandi / Password wajib diisi');
      return;
    }

    _lastLoginWasBiometric = false;
    _persistRememberMePreference(username);

    context.read<AuthCubit>().login(
          identifier: username,
          password: password,
        );
  }

  void _showWarning(String msg) {
    AppToast.showWarning(context, msg, title: 'Validasi Login');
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
            Navigator.of(context).pushReplacement(
              PageRouteBuilder(
                pageBuilder: (_, __, ___) => const HomeScreen(),
                transitionsBuilder: (_, animation, __, child) {
                  return FadeTransition(opacity: animation, child: child);
                },
                transitionDuration: const Duration(milliseconds: 350),
              ),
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
                      } else if (_usernameController.text.trim().isNotEmpty &&
                          _passwordController.text.trim().isNotEmpty) {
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
          final slides = _buildWondrSlides();

          return Scaffold(
            backgroundColor: Colors.white,
            body: Column(
              children: [
                // 1. Top Curved Promo / Info Banner (wondr style)
                SizedBox(
                  height: 245,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                    child: PageView.builder(
                      controller: _promoController,
                      itemCount: slides.length,
                      onPageChanged: (i) => setState(() => _promoIndex = i),
                      itemBuilder: (_, index) => slides[index],
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Dots Indicator
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(slides.length, (i) {
                    final active = i == _promoIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: active ? AuthUiTokens.deepCobalt : const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),

                // Floating CS Icon on Right
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CompanyProfileScreen()),
                      ),
                      borderRadius: BorderRadius.circular(24),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF1F5F9),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.headset_mic_rounded, color: AuthUiTokens.deepCobalt, size: 20),
                      ),
                    ),
                  ),
                ),

                // 2. Centered Brand Logo (Pure White Canvas)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/images/mydmb_logo_light.png',
                          height: 76,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Bank DMB',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AuthUiTokens.textMuted,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 3. Bottom 4 Quick Squircles + Main Login Pill (wondr layout)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _wondrQuickTile(
                              icon: Icons.person_add_alt_1_rounded,
                              label: 'Daftar',
                              bg: const Color(0xFFE0F7FA),
                              iconColor: AuthUiTokens.deepCobalt,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const ActivationScreen()),
                              ),
                            ),
                            _wondrQuickTile(
                              icon: Icons.location_city_rounded,
                              label: 'Kantor',
                              bg: const Color(0xFFEFF6FF),
                              iconColor: AuthUiTokens.royalBlue,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const CompanyProfileScreen()),
                              ),
                            ),
                            _wondrQuickTile(
                              icon: Icons.support_agent_rounded,
                              label: 'Bantuan',
                              bg: const Color(0xFFFEF3C7),
                              iconColor: const Color(0xFFB45309),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const CompanyProfileScreen()),
                              ),
                            ),
                            _wondrQuickTile(
                              icon: Icons.fingerprint_rounded,
                              label: 'Biometrik',
                              bg: const Color(0xFFECFDF5),
                              iconColor: const Color(0xFF047857),
                              onTap: isLoading ? () {} : _onBiometricLogin,
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),

                        // Main Pill CTA Button
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: isLoading ? null : () => _openLoginSheet(showBiometricButton),
                            icon: const Icon(Icons.fingerprint_rounded, size: 22),
                            label: Text(
                              isLoading ? 'Memproses...' : 'Masuk',
                              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF57DDD3),
                              foregroundColor: AuthUiTokens.deepCobalt,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          '1.0.0 • Bank DMB berizin & diawasi OJK serta peserta penjaminan LPS',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10.5, color: AuthUiTokens.textMuted),
                        ),
                      ],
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

  List<Widget> _buildWondrSlides() {
    final items = <({String tag, String title, String subtitle})>[
      for (int i = 1; i <= 3; i++)
        if (AppContent.flag('home.banner${i}_visible'))
          (
            tag: AppContent.text('home.banner${i}_tag'),
            title: AppContent.text('home.banner${i}_title'),
            subtitle: AppContent.text('home.banner${i}_subtitle'),
          ),
    ];

    if (items.isEmpty) {
      items.addAll(const [
        (
          tag: 'BANK DMB',
          title: 'Kelola Tabungan & Deposito Lebih Mudah',
          subtitle: 'Pantau saldo, mutasi, dan ajukan layanan resmi Bank DMB kapan saja.',
        ),
        (
          tag: 'AMAN & TERPERCAYA',
          title: 'Keamanan Berlapis dengan Biometrik',
          subtitle: 'Dilindungi enkripsi & verifikasi perangkat resmi Bank DMB.',
        ),
      ]);
    }

    return items.map((item) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AuthUiTokens.deepCobalt, Color(0xFF0550A6), AuthUiTokens.royalBlue],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (item.tag.trim().isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF57DDD3).withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            item.tag,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF57DDD3),
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.22,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.86),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ClipOval(
                  child: Image.asset(
                    'assets/images/dmb_mascot_welcome.jpg',
                    width: 88,
                    height: 88,
                    fit: BoxFit.cover,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  Widget _wondrQuickTile({
    required IconData icon,
    required String label,
    required Color bg,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: iconColor, size: 25),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AuthUiTokens.titleDark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openLoginSheet(bool showBiometricButton) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                16,
                22,
                MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Masuk ke DMB',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AuthUiTokens.titleDark),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Masukkan No. HP / Username dan kata sandi akun Bank DMB Anda.',
                      style: TextStyle(fontSize: 12.5, color: AuthUiTokens.textMuted),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'No. HP atau Username',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _usernameController,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: 'Contoh: 081234567890',
                        prefixIcon: const Icon(Icons.person_outline_rounded, color: AuthUiTokens.royalBlue),
                        filled: true,
                        fillColor: AuthUiTokens.inputFill,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AuthUiTokens.inputBorder),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Kata Sandi',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        Navigator.of(sheetCtx).pop();
                        _onLogin();
                      },
                      decoration: InputDecoration(
                        hintText: 'Masukkan kata sandi',
                        prefixIcon: const Icon(Icons.lock_outline_rounded, color: AuthUiTokens.royalBlue),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            color: AuthUiTokens.textMuted,
                          ),
                          onPressed: () => setSheetState(() => _obscurePassword = !_obscurePassword),
                        ),
                        filled: true,
                        fillColor: AuthUiTokens.inputFill,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AuthUiTokens.inputBorder),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        InkWell(
                          onTap: () {
                            _onToggleRememberMe();
                            setSheetState(() {});
                          },
                          child: Row(
                            children: [
                              Icon(
                                _rememberMe ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                                size: 18,
                                color: _rememberMe ? AuthUiTokens.royalBlue : AuthUiTokens.textMuted,
                              ),
                              const SizedBox(width: 6),
                              const Text('Ingat Saya', style: TextStyle(fontSize: 12.5)),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(sheetCtx).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                            );
                          },
                          child: const Text(
                            'Lupa Kata Sandi?',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.deepCobalt),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    AuthGradientButton(
                      label: 'Masuk Sekarang',
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _onLogin();
                      },
                    ),
                    if (showBiometricButton) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(sheetCtx).pop();
                          _onBiometricLogin();
                        },
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: const Text('Masuk dengan Biometrik'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AuthUiTokens.deepCobalt,
                          side: const BorderSide(color: AuthUiTokens.deepCobalt),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
