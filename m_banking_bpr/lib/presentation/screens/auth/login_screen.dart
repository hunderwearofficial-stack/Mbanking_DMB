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

                // 2. Centered Brand Logo (Pure White Canvas, official emblem on DMB navy squircle so white strokes are crisp)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 102,
                          height: 102,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: AuthUiTokens.cardGradient,
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: [
                              BoxShadow(
                                color: AuthUiTokens.deepCobalt.withValues(alpha: 0.22),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: MyDmbBrandLogo(height: 64, onDark: true),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Bank DMB',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AuthUiTokens.deepCobalt,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 3. Bottom Main Login Pill (warna sesuai produk Bank DMB)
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
                        const SizedBox(height: 14),
                        Text(
                          '$_appVersion • Bank DMB berizin & diawasi OJK serta peserta penjaminan LPS',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 10.5, color: AuthUiTokens.textMuted),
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
