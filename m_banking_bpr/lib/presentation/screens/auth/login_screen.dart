import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/content/app_content.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/auth/auth_state.dart';
import '../../widgets/auth_ui_kit.dart';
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
  int _slideCount = 1;
  Timer? _promoTimer;
  String _appVersion = '1.0.0';

  @override
  void initState() {
    super.initState();
    _loadSavedUsername();
    _loadAppVersion();
    _startPromoTimer();
  }

  void _startPromoTimer() {
    _promoTimer?.cancel();
    _promoTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_promoController.hasClients || _slideCount <= 1) return;
      final next = (_promoIndex + 1) % _slideCount;
      _promoController.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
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
    _promoTimer?.cancel();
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
      child: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
          final isLoading = state is AuthLoading;
          final slides = _buildWondrSlides();
          _slideCount = slides.length;

          final savedUser = _usernameController.text.trim();
          final maskedUser = _maskIdentifier(savedUser);

          return Scaffold(
            backgroundColor: const Color(0xFF033172),
            body: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    children: [
                      Expanded(
                        flex: 6,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (AppContent.imageUrl('login.hero_image') != null)
                              const ContentImage(
                                'login.hero_image',
                                fit: BoxFit.cover,
                                alignment: Alignment.topRight,
                              )
                            else
                              Image.asset(
                                'assets/images/login_hero_banner.jpg',
                                fit: BoxFit.cover,
                                alignment: Alignment.topRight,
                              ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    const Color(0xFF021A3E).withValues(alpha: 0.92),
                                    const Color(0xFF033172).withValues(alpha: 0.80),
                                    const Color(0xFF0F52BA).withValues(alpha: 0.58),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              top: -70,
                              left: -90,
                              child: Container(
                                width: 320,
                                height: 320,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF02214D).withValues(alpha: 0.45),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: -110,
                              right: -60,
                              child: Container(
                                width: 320,
                                height: 220,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(180),
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      const Color(0xFF1D4ED8).withValues(alpha: 0.45),
                                      const Color(0xFF0284C7).withValues(alpha: 0.25),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SafeArea(
                              bottom: false,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Spacer(),
                                    Transform.translate(
                                      offset: const Offset(-26, 0),
                                      child: const MyDmbBrandLogo(height: 84, onDark: true),
                                    ),
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      height: 78,
                                      child: PageView.builder(
                                        controller: _promoController,
                                        itemCount: slides.length,
                                        onPageChanged: (i) => setState(() => _promoIndex = i),
                                        itemBuilder: (_, index) => slides[index],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: List.generate(slides.length, (i) {
                                        final active = i == _promoIndex;
                                        return AnimatedContainer(
                                          duration: const Duration(milliseconds: 220),
                                          margin: const EdgeInsets.only(right: 6),
                                          width: active ? 22 : 6,
                                          height: 4,
                                          decoration: BoxDecoration(
                                            color: active
                                                ? const Color(0xFF57DDD3)
                                                : Colors.white.withValues(alpha: 0.35),
                                            borderRadius: BorderRadius.circular(2),
                                          ),
                                        );
                                      }),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Expanded(flex: 4, child: SizedBox.shrink()),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: 0.44,
                    widthFactor: 1.0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(30),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 24,
                            offset: const Offset(0, -6),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 28, 24, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                maskedUser.isNotEmpty
                                    ? AppContent.text('login.welcome_back_title')
                                    : AppContent.text('login.brand_tagline'),
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AuthUiTokens.titleDark,
                                  letterSpacing: -0.4,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                maskedUser.isNotEmpty
                                    ? AppContent.text('login.welcome_back_subtitle')
                                        .replaceAll('{user}', maskedUser)
                                    : AppContent.text('login.welcome_subtitle'),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AuthUiTokens.textMuted,
                                  height: 1.45,
                                ),
                              ),
                              const Spacer(),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _buildTrustItem(Icons.verified_user_outlined, AppContent.text('login.trust1')),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 10),
                                    child: Text('·', style: TextStyle(color: AuthUiTokens.textMuted, fontWeight: FontWeight.w800)),
                                  ),
                                  _buildTrustItem(Icons.account_balance_outlined, AppContent.text('login.trust2')),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 10),
                                    child: Text('·', style: TextStyle(color: AuthUiTokens.textMuted, fontWeight: FontWeight.w800)),
                                  ),
                                  _buildTrustItem(Icons.shield_outlined, AppContent.text('login.trust3')),
                                ],
                              ),
                              const SizedBox(height: 16),
                              AuthGradientButton(
                                label: isLoading
                                    ? 'Memproses...'
                                    : AppContent.text('login.button_text'),
                                isLoading: isLoading,
                                onPressed: isLoading
                                    ? null
                                    : () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => LoginPasswordScreen(
                                              savedIdentifier: savedUser,
                                            ),
                                          ),
                                        );
                                      },
                              ),
                              const SizedBox(height: 14),
                              Center(
                                child: Text(
                                  'v$_appVersion • ${AppContent.text('login.footer_company')}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AuthUiTokens.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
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

  String _maskIdentifier(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    final digitsOnly = s.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.length >= 7 && digitsOnly.length == s.length) {
      return '${s.substring(0, 4)}••••${s.substring(s.length - 4)}';
    }
    if (s.length <= 4) return '${s[0]}•••';
    return '${s.substring(0, 2)}••••${s.substring(s.length - 2)}';
  }

  Widget _buildTrustItem(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: AuthUiTokens.royalBlue),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AuthUiTokens.textMuted,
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (item.tag.trim().isNotEmpty)
            Text(
              item.tag.toUpperCase(),
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
                color: Color(0xFF57DDD3),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              height: 1.2,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.85),
              height: 1.35,
            ),
          ),
        ],
      );
    }).toList();
  }
}
