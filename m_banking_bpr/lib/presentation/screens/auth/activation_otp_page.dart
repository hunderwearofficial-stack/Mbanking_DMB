import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import 'activation_flow_data.dart';
import 'activation_ktp_page.dart';

/// Page 3 of 7: Verifikasi Kode OTP.
class ActivationOtpPage extends StatefulWidget {
  const ActivationOtpPage({super.key, required this.flow});
  final ActivationFlowData flow;

  @override
  State<ActivationOtpPage> createState() => _ActivationOtpPageState();
}

class _ActivationOtpPageState extends State<ActivationOtpPage> {
  final _otpController = TextEditingController();
  bool _isLoading = false;
  bool _resending = false;
  int _countdown = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _countdown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_countdown > 0 && mounted) {
        setState(() => _countdown--);
      } else {
        t.cancel();
      }
    });
  }

  @override
  void dispose() {
    _otpController.dispose();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    if (_resending) return;
    setState(() => _resending = true);
    try {
      final res = await context.read<AuthCubit>().authRepository.verifyActivationAccount(
            accountNumber: widget.flow.accountNo,
            cifNumber: widget.flow.accountNo,
            phoneNumber: widget.flow.phone,
          );
      if (!mounted) return;
      final newSid = (res['session_id'] ?? '').toString();
      if (newSid.isNotEmpty) widget.flow.sessionId = newSid;
      setState(() {
        _resending = false;
        _otpController.clear();
      });
      _startTimer();
      AppToast.showSuccess(context, 'Kode OTP baru telah dikirimkan.', title: 'OTP Dikirim Ulang');
    } catch (e) {
      if (!mounted) return;
      setState(() => _resending = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Gagal Kirim Ulang');
    }
  }

  Future<void> _verify() async {
    final code = _otpController.text.trim();
    if (code.length != 6) {
      AppToast.showError(context, 'Kode OTP harus 6 digit', title: 'Validasi OTP');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final res = await context.read<AuthCubit>().authRepository.verifyActivationOtp(
            sessionId: widget.flow.sessionId,
            otpCode: code,
          );
      if (!mounted) return;
      widget.flow.fullName = (res['full_name'] as String?) ?? '';
      widget.flow.suggestedUsername = (res['suggested_username'] as String?) ?? '';
      widget.flow.isReactivation = res['is_reactivation'] == true;
      setState(() => _isLoading = false);
      Navigator.of(context).push(buildWondrPageRoute(ActivationKtpPage(flow: widget.flow)));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Validasi OTP');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Validasi OTP');
    }
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 3,
      totalSteps: 7,
      heroIcon: Icons.mark_email_read_rounded,
      title: 'Masukkan kode OTP',
      subtitle: 'Kami telah mengirimkan 6 digit kode verifikasi ke ${widget.flow.maskedPhone}.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _otpController,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 10),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••••',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(vertical: 18),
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
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: _countdown == 0 && !_resending ? _resend : null,
              child: Text(
                _countdown > 0 ? 'Kirim ulang kode dalam $_countdown detik' : 'Kirim Ulang Kode OTP',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      bottomAction: AuthGradientButton(
        label: _isLoading ? 'Memverifikasi...' : 'Verifikasi OTP',
        isLoading: _isLoading,
        onPressed: _isLoading ? null : _verify,
      ),
    );
  }
}
