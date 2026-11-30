import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_exception.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import 'activation_flow_data.dart';
import 'activation_otp_page.dart';

/// Page 2 of 7: Nomor Handphone Terdaftar.
class ActivationPhonePage extends StatefulWidget {
  const ActivationPhonePage({super.key, required this.flow});
  final ActivationFlowData flow;

  @override
  State<ActivationPhonePage> createState() => _ActivationPhonePageState();
}

class _ActivationPhonePageState extends State<ActivationPhonePage> {
  late final TextEditingController _phoneController = TextEditingController(text: widget.flow.phone);
  bool _isLoading = false;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = _phoneController.text.trim();
    if (phone.length < 9) {
      AppToast.showError(context, 'Nomor handphone terdaftar wajib diisi minimal 9 digit', title: 'Validasi Aktivasi');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final res = await context.read<AuthCubit>().authRepository.verifyActivationAccount(
            accountNumber: widget.flow.accountNo,
            cifNumber: widget.flow.accountNo,
            phoneNumber: phone,
          );
      if (!mounted) return;
      widget.flow.phone = phone;
      widget.flow.sessionId = (res['session_id'] ?? '').toString();
      widget.flow.maskedPhone = (res['masked_phone'] ?? phone).toString();
      setState(() => _isLoading = false);
      Navigator.of(context).push(buildWondrPageRoute(ActivationOtpPage(flow: widget.flow)));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Validasi Aktivasi');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Koneksi sedang bermasalah. Silakan coba kembali.'),
        title: 'Validasi Aktivasi',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 2,
      totalSteps: 7,
      heroIcon: Icons.phone_android_rounded,
      title: 'Berapa nomor HP terdaftar?',
      subtitle: 'Pastikan nomor handphone aktif dan sama dengan data di Bank DMB untuk menerima kode OTP.',
      body: TextField(
        controller: _phoneController,
        autofocus: true,
        keyboardType: TextInputType.phone,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        decoration: InputDecoration(
          hintText: '081234567890',
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          prefixIcon: const Icon(Icons.phone_outlined, color: AuthUiTokens.deepCobalt),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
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
      bottomAction: AuthGradientButton(
        label: _isLoading ? 'Mengirim OTP...' : 'Kirim Kode OTP',
        isLoading: _isLoading,
        onPressed: _isLoading ? null : _submit,
      ),
    );
  }
}
