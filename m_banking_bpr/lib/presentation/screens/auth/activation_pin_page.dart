import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/terms_repository.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import '../home/home_screen.dart';
import 'activation_flow_data.dart';
import 'terms_conditions_screen.dart';

class ActivationPinPage extends StatefulWidget {
  const ActivationPinPage({super.key, required this.flow});
  final ActivationFlowData flow;

  @override
  State<ActivationPinPage> createState() => _ActivationPinPageState();
}

class _ActivationPinPageState extends State<ActivationPinPage> {
  static const Set<String> _weakPins = {
    '000000', '111111', '222222', '333333', '444444', '555555',
    '666666', '777777', '888888', '999999', '123456', '654321',
    '121212', '112233',
  };

  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();
  bool _obscure1 = true;
  bool _obscure2 = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    final pin = _pinController.text.trim();
    final confirmPin = _confirmPinController.text.trim();
    if (pin.length != 6) {
      AppToast.showError(context, 'PIN transaksi harus tepat 6 digit angka', title: 'Validasi PIN');
      return;
    }
    if (_weakPins.contains(pin)) {
      AppToast.showError(context, 'PIN terlalu mudah ditebak (hindari 123456 atau 111111)', title: 'Validasi PIN');
      return;
    }
    if (pin != confirmPin) {
      AppToast.showError(context, 'Konfirmasi PIN transaksi tidak cocok', title: 'Validasi PIN');
      return;
    }

    final termsRepo = TermsRepository(apiClient: context.read<AuthCubit>().authRepository.apiClient);
    final hasConsent = await termsRepo.ensureDeviceConsent();
    if (!mounted) return;
    if (!hasConsent) {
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
            password: widget.flow.password,
            pin: pin,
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
      AppToast.showError(context, ApiException.humanize(e), title: 'Aktivasi Gagal');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Aktivasi akun belum berhasil. Silakan coba kembali.'),
        title: 'Aktivasi Gagal',
      );
    }
  }

  void _showSuccessDialog(String name) {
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
                child: ClipOval(child: Image.asset('assets/images/dmb_mascot_ekyc.jpg', fit: BoxFit.cover)),
              ),
              const SizedBox(height: 18),
              const Text(
                'Akun Anda Berhasil Diaktifkan!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AuthUiTokens.titleDark),
              ),
              const SizedBox(height: 8),
              Text(
                'Selamat datang${name.isNotEmpty ? ", $name" : ""}.\nSekarang Anda bisa mengakses layanan DMB Bank DMB dengan lebih mudah, aman, dan cepat.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.45),
              ),
              const SizedBox(height: 24),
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
      step: 7,
      totalSteps: 7,
      heroIcon: Icons.pin_outlined,
      title: 'Buat PIN transaksi 6 digit',
      subtitle: 'Digunakan untuk otorisasi keamanan setiap aktivitas penting di DMB.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PIN Transaksi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(
            controller: _pinController,
            obscureText: _obscure1,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 8),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••••',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              prefixIcon: const Icon(Icons.pin_outlined, color: AuthUiTokens.deepCobalt),
              suffixIcon: IconButton(
                icon: Icon(_obscure1 ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _obscure1 = !_obscure1),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Konfirmasi PIN Transaksi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(
            controller: _confirmPinController,
            obscureText: _obscure2,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 8),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••••',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              prefixIcon: const Icon(Icons.pin_outlined, color: AuthUiTokens.deepCobalt),
              suffixIcon: IconButton(
                icon: Icon(_obscure2 ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _obscure2 = !_obscure2),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ],
      ),
      bottomAction: AuthGradientButton(
        label: _isLoading ? 'Mengaktifkan...' : 'Selesaikan Aktivasi',
        isLoading: _isLoading,
        onPressed: _isLoading ? null : _complete,
      ),
    );
  }
}
