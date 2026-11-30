import 'dart:async';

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
import 'new_account_ktp_page.dart';

/// Page 3 of 7: Verifikasi Kode OTP.
class NewAccountOtpPage extends StatefulWidget {
  const NewAccountOtpPage({super.key, required this.flow});
  final NewAccountFlowData flow;

  @override
  State<NewAccountOtpPage> createState() => _NewAccountOtpPageState();
}

class _NewAccountOtpPageState extends State<NewAccountOtpPage> {
  final _otpController = TextEditingController();
  bool _isLoading = false;
  int _otpCountdown = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _otpController.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _otpCountdown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_otpCountdown > 0 && mounted) {
        setState(() => _otpCountdown--);
      } else {
        t.cancel();
      }
    });
  }

  Future<void> _resendOtp() async {
    setState(() => _isLoading = true);
    try {
      final res = await context.read<AuthCubit>().authRepository.requestOnboardingOtp(
            phoneNumber: widget.flow.phone,
            email: widget.flow.email,
            productCode: widget.flow.productCode,
            productName: widget.flow.productName,
          );
      if (!mounted) return;
      widget.flow.sessionId = (res['session_id'] ?? widget.flow.sessionId).toString();
      setState(() => _isLoading = false);
      _startTimer();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Verifikasi OTP');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Gagal mengirim ulang OTP.'),
        title: 'Verifikasi OTP',
      );
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otpController.text.trim();
    if (code.length != 6) {
      AppToast.showError(context, 'Masukkan 6 digit kode OTP.', title: 'Verifikasi OTP');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await context.read<AuthCubit>().authRepository.verifyOnboardingOtp(
            sessionId: widget.flow.sessionId,
            otpCode: code,
          );
      if (!mounted) return;
      setState(() => _isLoading = false);
      Navigator.of(context).push(buildWondrPageRoute(NewAccountKtpPage(flow: widget.flow)));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Verifikasi OTP');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Kode OTP tidak valid.'),
        title: 'Verifikasi OTP',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 3,
      totalSteps: 7,
      heroIcon: Icons.sms_outlined,
      title: 'Masukkan kode OTP',
      subtitle: 'Kode verifikasi 6 digit telah dikirimkan ke ${widget.flow.phone}.',
      body: Column(
        children: [
          TextField(
            controller: _otpController,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              letterSpacing: 12,
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: '••••••',
              hintStyle: const TextStyle(color: Color(0xFFCBD5E1), letterSpacing: 10),
              counterText: '',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(vertical: 20),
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
          const SizedBox(height: 16),
          TextButton(
            onPressed: _otpCountdown == 0 && !_isLoading ? _resendOtp : null,
            child: Text(
              _otpCountdown > 0
                  ? 'Kirim ulang kode dalam $_otpCountdown detik'
                  : 'Kirim Ulang Kode OTP',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: _otpCountdown == 0 ? AuthUiTokens.royalBlue : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
      bottomAction: AuthGradientButton(
        label: _isLoading ? 'Memverifikasi...' : 'Verifikasi OTP & Lanjut',
        isLoading: _isLoading,
        onPressed: _isLoading ? null : _verifyOtp,
      ),
    );
  }
}
