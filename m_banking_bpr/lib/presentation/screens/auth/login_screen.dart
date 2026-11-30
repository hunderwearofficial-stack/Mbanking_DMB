import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/content/app_content.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/auth/auth_state.dart';
import '../../widgets/auth_ui_kit.dart';
import '../home/home_screen.dart';
import 'login_password_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const String _savedIdentifierPrefKey = 'dmb_saved_login_identifier';

  final _usernameController = TextEditingController();
  final _promoController = PageController();
  int _promoIndex = 0;
  String _appVersion = '1.0.0';

  @override
  void initState() {
    super.initState();
    _loadSavedUsername();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted && info.version.trim().isNotEmpty) {
        setState(() => _appVersion = info.version.trim());
      }
    } catch (_) {}
  }

  Future<void> _loadSavedUsername() async {
    try {
      final storage = context.read<AuthCubit>().authRepository.secureStorage;
      final prefs = await SharedPreferences.getInstance();
      String? savedUser = prefs.getString(_savedIdentifierPrefKey);
      if (savedUser == null || savedUser.isEmpty) {
        savedUser = await storage.getPhoneNumber() ?? await storage.getUsername();
      }
      if (mounted && savedUser != null && savedUser.isNotEmpty && _usernameController.text.isEmpty) {
        setState(() => _usernameController.text = savedUser!);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _promoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
          }
        },
        builder: (context, state) {
          final isLoading = state is AuthLoading;
          final slides = _buildWondrSlides();

          return Scaffold(
            backgroundColor: const Color(0xFFF4F8FF),
            body: Column(
              children: [
                // 1. Top Curved Promo / Info Banner (wondr style)
                SizedBox(
                  height: 235,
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

                // Lower canvas with modern banking silk-wave artwork background
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: 0.78,
                        child: Image.asset(
                          'assets/images/login_bg_pattern.jpg',
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(alpha: 0.35),
                              Colors.white.withValues(alpha: 0.55),
                              const Color(0xFFF4F8FF).withValues(alpha: 0.85),
                            ],
                          ),
                        ),
                      ),
                      Column(
                        children: [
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

                          // 2. Centered Brand Showcase & Trust Strip
                          Expanded(
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: RadialGradient(
                                          colors: [
                                            const Color(0xFF57DDD3).withValues(alpha: 0.22),
                                            AuthUiTokens.royalBlue.withValues(alpha: 0.08),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                      child: Container(
                                        width: 92,
                                        height: 92,
                                        padding: const EdgeInsets.all(15),
                                        decoration: BoxDecoration(
                                          gradient: AuthUiTokens.cardGradient,
                                          borderRadius: BorderRadius.circular(26),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AuthUiTokens.deepCobalt.withValues(alpha: 0.24),
                                              blurRadius: 22,
                                              offset: const Offset(0, 10),
                                            ),
                                          ],
                                        ),
                                        child: const Center(
                                          child: MyDmbBrandLogo(height: 58, onDark: true),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'DMB Mobile',
                                      style: TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w800,
                                        color: AuthUiTokens.deepCobalt,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'Mitra Keuangan Terpercaya Sejak 1989',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AuthUiTokens.titleDark,
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.92),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(color: const Color(0xFFE2EBF8)),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AuthUiTokens.deepCobalt.withValues(alpha: 0.06),
                                            blurRadius: 14,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                        children: [
                                          _buildTrustItem(Icons.verified_user_rounded, 'Terenkripsi'),
                                          Container(width: 1, height: 24, color: const Color(0xFFE6EEF8)),
                                          _buildTrustItem(Icons.account_balance_rounded, 'Diawasi OJK'),
                                          Container(width: 1, height: 24, color: const Color(0xFFE6EEF8)),
                                          _buildTrustItem(Icons.shield_rounded, 'Dijamin LPS'),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // 3. Bottom Main Login Pill
                          SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AuthGradientButton(
                                    label: isLoading ? 'Memproses...' : 'Masuk',
                                    isLoading: isLoading,
                                    onPressed: isLoading
                                        ? null
                                        : () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) => LoginPasswordScreen(
                                                  savedIdentifier: _usernameController.text.trim(),
                                                ),
                                              ),
                                            );
                                          },
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'v$_appVersion • PT BPR Duta Mandiri Bogor',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 10.5, color: AuthUiTokens.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTrustItem(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AuthUiTokens.royalBlue),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AuthUiTokens.titleDark,
          ),
        ),
      ],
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
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/login_hero_banner.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.centerRight,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  AuthUiTokens.deepCobalt.withValues(alpha: 0.96),
                  AuthUiTokens.deepCobalt.withValues(alpha: 0.82),
                  AuthUiTokens.royalBlue.withValues(alpha: 0.25),
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 80, 20),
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
                      color: Colors.white.withValues(alpha: 0.9),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }).toList();
  }
}
