import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/services/terms_consent_store.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import '../home/home_screen.dart';
import 'activation_flow_data.dart';
import 'forgot_password_screen.dart';
import 'terms_conditions_screen.dart';

/// Page 6 of 6 (Re-aktivasi perangkat): Verifikasi kata sandi lama tanpa ubah sandi & PIN.
class ActivationReactivatePasswordPage extends StatefulWidget {
  const ActivationReactivatePasswordPage({super.key, required this.flow});
  final ActivationFlowData flow;

  @override
  State<ActivationReactivatePasswordPage> createState() => _ActivationReactivatePasswordPageState();
}

class _ActivationReactivatePasswordPageState extends State<ActivationReactivatePasswordPage> {
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final p = _passwordController.text.trim();
    if (p.isEmpty) {
      AppToast.showError(context, 'Kata sandi wajib diisi', title: 'Validasi Sandi');
      return;
    }

    if (!TermsConsentStore.instance.hasAccepted) {
      final accepted = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (termsCtx) => TermsConditionsScreen(
            onAccepted: () => Navigator.of(termsCtx).pop(true),
          ),
        ),
      );
      if (accepted != true || !mounted) return;
    }

    setState(() => _isLoading = true);
    try {
      final authResponse = await context.read<AuthCubit>().authRepository.completeActivation(
            sessionId: widget.flow.sessionId,
            username: '',
            password: p,
            pin: '',
            isReactivation: true,
          );
      if (!mounted) return;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('dmb_onboarding_done', true);
      } catch (_) {}
      setState(() => _isLoading = false);

      context.read<AuthCubit>().checkAuthStatus();
      final name = authResponse.user.fullName.isNotEmpty ? authResponse.user.fullName : widget.flow.fullName;
      _showSuccessDialog(name);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Verifikasi Sandi');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Aktivasi ulang perangkat belum berhasil. Silakan coba kembali.'),
        title: 'Verifikasi Sandi',
      );
    }
  }

  void _showSuccessDialog(String fullName) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 96,
                height: 96,
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [Color(0xFF57DDD3), AuthUiTokens.royalBlue]),
                ),
                child: ClipOval(
                  child: Image.asset('assets/images/dmb_mascot_welcome.jpg', fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Perangkat Terhubung!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AuthUiTokens.titleDark),
              ),
              const SizedBox(height: 8),
              Text(
                'Selamat datang kembali, ${fullName.isNotEmpty ? fullName : 'Nasabah Bank DMB'}. Kata sandi dan PIN transaksi Anda tetap menggunakan yang sebelumnya.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.45),
              ),
              const SizedBox(height: 22),
              AuthGradientButton(
                label: 'Masuk ke Beranda',
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const HomeScreen()),
                    (route) => false,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 6,
      totalSteps: 6,
      heroIcon: Icons.lock_open_rounded,
      title: 'Masukkan kata sandi Anda',
      subtitle:
          'Akun Anda sudah terdaftar. Masukkan kata sandi DMB Anda sebelumnya untuk menghubungkan perangkat ini tanpa mengubah kata sandi & PIN.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kata Sandi DMB', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(
            controller: _passwordController,
            autofocus: true,
            obscureText: _obscure,
            decoration: InputDecoration(
              hintText: 'Masukkan kata sandi Anda',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              prefixIcon: const Icon(Icons.lock_outline_rounded, color: AuthUiTokens.deepCobalt),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(color: AuthUiTokens.royalBlue, width: 1.8),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                      );
                    },
              child: const Text(
                'Lupa Kata Sandi?',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AuthUiTokens.deepCobalt,
                ),
              ),
            ),
          ),
        ],
      ),
      bottomAction: AuthGradientButton(
        label: _isLoading ? 'Memverifikasi...' : 'Hubungkan Perangkat',
        isLoading: _isLoading,
        onPressed: _isLoading ? null : _submit,
      ),
    );
  }
}
