import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/app_colors.dart';
import '../../core/network/api_exception.dart';
import '../screens/auth/forgot_pin_screen.dart';
import 'auth_ui_kit.dart';

/// Prompts the customer for their 6-digit transaction PIN and returns it (null when
/// cancelled). When [onSubmit] is provided, the dialog stays open while [onSubmit] runs
/// and displays any error (such as an invalid PIN) directly inside the dialog so it is
/// never hidden behind a popup or modal bottom sheet.
Future<String?> showTransactionPinDialog(
  BuildContext context, {
  String title = 'Verifikasi PIN Transaksi',
  String subtitle = 'Masukkan 6 digit PIN transaksi Anda untuk mengesahkan pengajuan ini.',
  Future<void> Function(String pin)? onSubmit,
}) async {
  final result = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) => _TransactionPinDialogBody(
      title: title,
      subtitle: subtitle,
      onSubmit: onSubmit,
    ),
  );
  return (result != null && result.length == 6) ? result : null;
}

class _TransactionPinDialogBody extends StatefulWidget {
  final String title;
  final String subtitle;
  final Future<void> Function(String pin)? onSubmit;

  const _TransactionPinDialogBody({
    required this.title,
    required this.subtitle,
    this.onSubmit,
  });

  @override
  State<_TransactionPinDialogBody> createState() => _TransactionPinDialogBodyState();
}

class _TransactionPinDialogBodyState extends State<_TransactionPinDialogBody> {
  final _pinCtrl = TextEditingController();
  bool _obscure = true;
  bool _verifying = false;
  String? _errorMsg;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_verifying) return;
    final pin = _pinCtrl.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(pin)) {
      setState(() => _errorMsg = 'PIN transaksi harus tepat 6 digit angka.');
      return;
    }

    if (widget.onSubmit == null) {
      Navigator.of(context).pop(pin);
      return;
    }

    setState(() {
      _verifying = true;
      _errorMsg = null;
    });

    try {
      await widget.onSubmit!(pin);
      if (!mounted) return;
      Navigator.of(context).pop(pin);
    } catch (e) {
      try {
        HapticFeedback.mediumImpact();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _errorMsg = ApiException.humanize(
          e,
          fallback: 'PIN transaksi salah atau pengajuan gagal diproses.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AuthUiTokens.softBlueBg,
                shape: BoxShape.circle,
                border: Border.all(color: AuthUiTokens.softBlueBorder),
              ),
              child: const Icon(Icons.lock_outline_rounded, color: AppColors.primaryNavy, size: 26),
            ),
            const SizedBox(height: 14),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.titleDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: AppColors.textMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _pinCtrl,
              autofocus: true,
              enabled: !_verifying,
              obscureText: _obscure,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) {
                if (_errorMsg != null) {
                  setState(() => _errorMsg = null);
                }
              },
              onSubmitted: (_) => _verify(),
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 10,
                color: AppColors.titleDark,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '••••••',
                hintStyle: const TextStyle(letterSpacing: 10, color: Color(0xFF94A3B8)),
                filled: true,
                fillColor: AppColors.bgCanvas,
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: _errorMsg != null ? AppColors.danger : AppColors.borderLight,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: _errorMsg != null ? AppColors.danger : AppColors.borderLight,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: _errorMsg != null ? AppColors.danger : AppColors.royalBlue,
                    width: 1.6,
                  ),
                ),
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.dangerLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.dangerBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 16),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMsg!,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF991B1B),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _verifying
                    ? null
                    : () {
                        final nav = Navigator.of(context);
                        nav.pop();
                        nav.push(MaterialPageRoute(builder: (_) => const ForgotPinScreen()));
                      },
                child: const Text(
                  'Lupa PIN?',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primaryNavy),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: _verifying ? null : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textMuted,
                        side: const BorderSide(color: AppColors.borderLight),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
                      ),
                      child: const Text('Batal', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      onPressed: _verifying ? null : _verify,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryNavy,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
                      ),
                      child: _verifying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : const Text('Lanjutkan', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
