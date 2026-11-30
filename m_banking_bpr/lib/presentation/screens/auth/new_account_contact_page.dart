import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_exception.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import 'activation_flow_data.dart';
import 'new_account_flow_data.dart';
import 'new_account_otp_page.dart';

/// Page 2 of 7: Nomor Handphone & Email untuk penerimaan kode OTP.
class NewAccountContactPage extends StatefulWidget {
  const NewAccountContactPage({super.key, required this.flow});
  final NewAccountFlowData flow;

  @override
  State<NewAccountContactPage> createState() => _NewAccountContactPageState();
}

class _NewAccountContactPageState extends State<NewAccountContactPage> {
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.flow.phone);
    _emailController = TextEditingController(text: widget.flow.email);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _requestOtp() async {
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    if (phone.length < 9) {
      AppToast.showError(
        context,
        'Nomor handphone aktif wajib diisi minimal 9 digit.',
        title: 'Pendaftaran Nasabah Baru',
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final res = await context.read<AuthCubit>().authRepository.requestOnboardingOtp(
            phoneNumber: phone,
            email: email,
            productCode: widget.flow.productCode,
            productName: widget.flow.productName,
          );
      if (!mounted) return;
      widget.flow.phone = phone;
      widget.flow.email = email;
      widget.flow.sessionId = (res['session_id'] ?? '').toString();
      setState(() => _isLoading = false);
      Navigator.of(context).push(buildWondrPageRoute(NewAccountOtpPage(flow: widget.flow)));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Pendaftaran Nasabah Baru');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Gagal mengirim OTP. Silakan coba lagi.'),
        title: 'Pendaftaran Nasabah Baru',
      );
    }
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      prefixIcon: Icon(icon, color: AuthUiTokens.deepCobalt),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AuthUiTokens.royalBlue, width: 1.8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 2,
      totalSteps: 7,
      heroIcon: Icons.phone_android_rounded,
      title: 'Masukkan nomor HP & email',
      subtitle: 'Pastikan nomor HP aktif untuk menerima kode OTP verifikasi pembukaan rekening.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nomor Handphone Aktif',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phoneController,
            autofocus: true,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
            decoration: _inputDecoration(
              hint: 'Contoh: 081234567890',
              icon: Icons.smartphone_rounded,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Email Aktif (Opsional)',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
            decoration: _inputDecoration(
              hint: 'nama@email.com',
              icon: Icons.email_outlined,
            ),
          ),
        ],
      ),
      bottomAction: AuthGradientButton(
        label: _isLoading ? 'Mengirim OTP...' : 'Kirim Kode OTP',
        isLoading: _isLoading,
        onPressed: _isLoading ? null : _requestOtp,
      ),
    );
  }
}
