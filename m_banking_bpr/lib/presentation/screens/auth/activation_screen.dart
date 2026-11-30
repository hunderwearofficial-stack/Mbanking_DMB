import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import 'activation_flow_data.dart';
import 'activation_phone_page.dart';

/// Page 1 of 7: Wondr-style full-white Nomor Rekening Tabungan screen.
class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final _flow = ActivationFlowData();
  final _accountController = TextEditingController();

  @override
  void dispose() {
    _accountController.dispose();
    super.dispose();
  }

  void _next() {
    final clean = _accountController.text.replaceAll(' ', '').trim();
    if (clean.isEmpty) {
      AppToast.showError(context, 'Nomor Rekening Tabungan wajib diisi', title: 'Validasi Aktivasi');
      return;
    }
    _flow.accountNo = clean;
    Navigator.of(context).push(buildWondrPageRoute(ActivationPhonePage(flow: _flow)));
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 1,
      totalSteps: 7,
      useMascot: true,
      title: 'Berapa nomor rekeningmu?',
      subtitle: 'Masukkan Nomor Rekening Tabungan Bank DMB Anda untuk memulai pendaftaran.',
      body: TextField(
        controller: _accountController,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [AccountNumberGroupFormatter()],
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
          color: AppColors.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: '1080 0012 3456',
          hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          prefixIcon: const Icon(Icons.account_balance_wallet_outlined, color: AuthUiTokens.deepCobalt),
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
      bottomAction: AuthGradientButton(label: 'Lanjutkan', onPressed: _next),
    );
  }
}
