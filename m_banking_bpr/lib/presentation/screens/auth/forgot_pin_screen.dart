import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_exception.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/auth/auth_state.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';

/// OTP-verified Forgot PIN flow (Phone -> 6-digit OTP -> New 6-digit PIN).
class ForgotPinScreen extends StatefulWidget {
  final String? initialPhone;

  const ForgotPinScreen({super.key, this.initialPhone});

  @override
  State<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends State<ForgotPinScreen> {
  static const Set<String> _weakPins = {
    '000000', '111111', '222222', '333333', '444444', '555555',
    '666666', '777777', '888888', '999999', '123456', '654321',
    '121212', '112233',
  };

  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _newPinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();

  int _step = 0; // 0 = phone, 1 = OTP, 2 = new PIN
  String _sessionId = '';
  String _maskedPhone = '';
  bool _isLoading = false;
  bool _obscure1 = true;
  bool _obscure2 = true;
  int _resendSeconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _prefillPhone();
  }

  Future<void> _prefillPhone() async {
    if (widget.initialPhone != null && widget.initialPhone!.trim().isNotEmpty) {
      _phoneCtrl.text = widget.initialPhone!.trim();
      return;
    }
    try {
      final authState = context.read<AuthCubit>().state;
      if (authState is AuthAuthenticated && authState.user.phoneNumber.isNotEmpty) {
        _phoneCtrl.text = authState.user.phoneNumber;
        return;
      }
      final stored = await context.read<AuthCubit>().authRepository.secureStorage.getPhoneNumber();
      if (mounted && stored != null && stored.isNotEmpty) {
        _phoneCtrl.text = stored;
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _newPinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _resendSeconds = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds > 0) {
        setState(() => _resendSeconds--);
      } else {
        t.cancel();
      }
    });
  }

  Future<void> _sendOtp() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.length < 9) {
      AppToast.showError(context, 'Masukkan nomor handphone terdaftar yang valid', title: 'Validasi Data');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final res = await context.read<AuthCubit>().authRepository.requestForgotPin(phoneNumber: phone);
      final sid = (res['session_id'] ?? '').toString().trim();
      if (!mounted) return;
      if (sid.isEmpty) {
        AppToast.showError(context, 'Sesi verifikasi belum dapat dibuat.', title: 'Lupa PIN');
        return;
      }
      setState(() {
        _sessionId = sid;
        _maskedPhone = (res['masked_phone'] ?? phone).toString();
        _step = 1;
        _otpCtrl.clear();
      });
      _startTimer();
    } catch (e) {
      if (!mounted) return;
      AppToast.showError(context, ApiException.humanize(e, fallback: 'Gagal mengirim kode OTP.'), title: 'Lupa PIN');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otpCtrl.text.trim();
    if (code.length != 6) {
      AppToast.showError(context, 'Masukkan 6 digit kode OTP', title: 'Verifikasi OTP');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await context.read<AuthCubit>().authRepository.verifyForgotPinOtp(
            sessionId: _sessionId,
            otpCode: code,
          );
      if (!mounted) return;
      _timer?.cancel();
      setState(() => _step = 2);
    } catch (e) {
      if (!mounted) return;
      AppToast.showError(context, ApiException.humanize(e, fallback: 'Kode OTP tidak sesuai atau kedaluwarsa.'), title: 'Verifikasi OTP');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitNewPin() async {
    final p1 = _newPinCtrl.text.trim();
    final p2 = _confirmPinCtrl.text.trim();
    if (p1.length != 6) {
      AppToast.showError(context, 'PIN transaksi baru harus tepat 6 digit angka', title: 'Validasi PIN');
      return;
    }
    if (_weakPins.contains(p1)) {
      AppToast.showError(context, 'Pilih PIN yang lebih aman (hindari angka berulang atau berurutan)', title: 'Validasi PIN');
      return;
    }
    if (p1 != p2) {
      AppToast.showError(context, 'Konfirmasi PIN baru tidak cocok', title: 'Validasi PIN');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await context.read<AuthCubit>().authRepository.resetForgotPin(
            sessionId: _sessionId,
            newPin: p1,
          );
      if (!mounted) return;
      AppToast.showSuccess(
        context,
        'PIN transaksi berhasil diperbarui! Silakan gunakan PIN baru Anda.',
        title: 'Reset PIN Berhasil',
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      AppToast.showError(context, ApiException.humanize(e, fallback: 'PIN belum dapat diperbarui.'), title: 'Reset PIN');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthSwooshCanvas(
      navyHeaderHeight: 235,
      child: Column(
        children: [
          AuthTopHeader(
            onBack: () {
              if (_step > 0 && !_isLoading) {
                setState(() => _step--);
              } else {
                Navigator.of(context).pop(false);
              }
            },
            eyebrow: 'PEMULIHAN PIN',
            title: 'Lupa PIN Transaksi',
            icon: Icons.pin_outlined,
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_step == 0) ...[
                      const Text(
                        'Verifikasi Nomor Terdaftar',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AuthUiTokens.titleDark),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Masukkan nomor handphone terdaftar pada akun Bank DMB Anda untuk menerima kode OTP reset PIN.',
                        style: TextStyle(fontSize: 13, color: AuthUiTokens.textMuted, height: 1.45),
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        'Nomor Handphone Terdaftar',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          hintText: 'Contoh: 081234567890',
                          prefixIcon: const Icon(Icons.phone_android_rounded, color: AuthUiTokens.royalBlue),
                          filled: true,
                          fillColor: AuthUiTokens.inputFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: AuthUiTokens.inputBorder),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      AuthGradientButton(
                        label: 'Kirim Kode OTP',
                        isLoading: _isLoading,
                        onPressed: _isLoading ? null : _sendOtp,
                      ),
                    ] else if (_step == 1) ...[
                      const Text(
                        'Masukkan Kode OTP',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AuthUiTokens.titleDark),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Kode verifikasi 6 digit telah dikirimkan ke $_maskedPhone.',
                        style: const TextStyle(fontSize: 13, color: AuthUiTokens.textMuted, height: 1.45),
                      ),
                      const SizedBox(height: 22),
                      TextField(
                        controller: _otpCtrl,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 10),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '••••••',
                          filled: true,
                          fillColor: AuthUiTokens.inputFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: AuthUiTokens.inputBorder),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: TextButton(
                          onPressed: (_resendSeconds > 0 || _isLoading) ? null : _sendOtp,
                          child: Text(
                            _resendSeconds > 0 ? 'Kirim ulang dalam ${_resendSeconds}s' : 'Kirim Ulang Kode OTP',
                            style: const TextStyle(fontWeight: FontWeight.w700, color: AuthUiTokens.royalBlue),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      AuthGradientButton(
                        label: 'Verifikasi OTP',
                        isLoading: _isLoading,
                        onPressed: _isLoading ? null : _verifyOtp,
                      ),
                    ] else ...[
                      const Text(
                        'Buat PIN Transaksi Baru',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AuthUiTokens.titleDark),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Masukkan 6 digit angka PIN baru untuk mengamankan transaksi dan pengajuan Anda.',
                        style: TextStyle(fontSize: 13, color: AuthUiTokens.textMuted, height: 1.45),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'PIN Transaksi Baru (6 Digit)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _newPinCtrl,
                        autofocus: true,
                        obscureText: _obscure1,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '••••••',
                          prefixIcon: const Icon(Icons.lock_outline_rounded, color: AuthUiTokens.royalBlue),
                          suffixIcon: IconButton(
                            icon: Icon(_obscure1 ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                            onPressed: () => setState(() => _obscure1 = !_obscure1),
                          ),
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
                        'Konfirmasi PIN Baru',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _confirmPinCtrl,
                        obscureText: _obscure2,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '••••••',
                          prefixIcon: const Icon(Icons.lock_outline_rounded, color: AuthUiTokens.royalBlue),
                          suffixIcon: IconButton(
                            icon: Icon(_obscure2 ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                            onPressed: () => setState(() => _obscure2 = !_obscure2),
                          ),
                          filled: true,
                          fillColor: AuthUiTokens.inputFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: AuthUiTokens.inputBorder),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      AuthGradientButton(
                        label: 'Simpan PIN Baru',
                        isLoading: _isLoading,
                        onPressed: _isLoading ? null : _submitNewPin,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
