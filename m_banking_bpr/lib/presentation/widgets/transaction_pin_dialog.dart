import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/app_colors.dart';
import '../../core/network/api_exception.dart';
import '../../data/repositories/account_repository.dart';
import 'auth_ui_kit.dart';

/// Prompts the customer for their 6-digit transaction PIN in a modal dialog
/// and verifies it against the backend before proceeding with a submission.
Future<bool> showTransactionPinDialog(
  BuildContext context, {
  String title = 'Verifikasi PIN Transaksi',
  String subtitle = 'Masukkan 6 digit PIN transaksi Anda untuk mengesahkan pengajuan ini.',
}) async {
  final pinCtrl = TextEditingController();
  bool obscure = true;
  bool verifying = false;
  String? errorMsg;

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          Future<void> verify() async {
            final pin = pinCtrl.text.trim();
            if (pin.length != 6) {
              setModalState(() => errorMsg = 'PIN transaksi harus tepat 6 digit angka.');
              return;
            }
            setModalState(() {
              verifying = true;
              errorMsg = null;
            });
            try {
              await context.read<AccountRepository>().revealCustomerProfile(pin);
              if (dialogCtx.mounted) {
                Navigator.of(dialogCtx).pop(true);
              }
            } catch (e) {
              setModalState(() {
                verifying = false;
                errorMsg = ApiException.humanize(e, fallback: 'PIN transaksi tidak sesuai.');
              });
            }
          }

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
                    title,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleDark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: pinCtrl,
                    autofocus: true,
                    obscureText: obscure,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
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
                        icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                        onPressed: () => setModalState(() => obscure = !obscure),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.borderLight),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.royalBlue, width: 1.6),
                      ),
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorMsg!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton(
                            onPressed: verifying ? null : () => Navigator.of(dialogCtx).pop(false),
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
                            onPressed: verifying ? null : verify,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryNavy,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
                            ),
                            child: verifying
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Text('Verifikasi', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  pinCtrl.dispose();
  return result == true;
}
