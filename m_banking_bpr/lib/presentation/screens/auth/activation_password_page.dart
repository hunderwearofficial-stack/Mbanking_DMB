import 'package:flutter/material.dart';

import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import 'activation_flow_data.dart';
import 'activation_pin_page.dart';

/// Page 6 of 7: Buat Kata Sandi (tanpa input Username; username dibuat otomatis di backend).
class ActivationPasswordPage extends StatefulWidget {
  const ActivationPasswordPage({super.key, required this.flow});
  final ActivationFlowData flow;

  @override
  State<ActivationPasswordPage> createState() => _ActivationPasswordPageState();
}

class _ActivationPasswordPageState extends State<ActivationPasswordPage> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure1 = true;
  bool _obscure2 = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _next() {
    final p = _passwordController.text.trim();
    final c = _confirmController.text.trim();
    if (p.length < 8 || !RegExp(r'[A-Z]').hasMatch(p) || !RegExp(r'[0-9]').hasMatch(p)) {
      AppToast.showError(
        context,
        'Kata sandi min. 8 karakter dengan huruf kapital & angka (contoh: Indo2026)',
        title: 'Validasi Sandi',
      );
      return;
    }
    if (p != c) {
      AppToast.showError(context, 'Konfirmasi kata sandi tidak cocok', title: 'Validasi Sandi');
      return;
    }
    widget.flow.password = p;
    Navigator.of(context).push(buildWondrPageRoute(ActivationPinPage(flow: widget.flow)));
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 6,
      totalSteps: 7,
      heroIcon: Icons.lock_outline_rounded,
      title: 'Buat kata sandi baru',
      subtitle: 'Kombinasi minimal 8 karakter dengan huruf kapital dan angka untuk keamanan akun DMB Anda.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kata Sandi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(
            controller: _passwordController,
            obscureText: _obscure1,
            decoration: InputDecoration(
              hintText: 'Contoh: Indo2026',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              prefixIcon: const Icon(Icons.lock_outline_rounded, color: AuthUiTokens.deepCobalt),
              suffixIcon: IconButton(
                icon: Icon(_obscure1 ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _obscure1 = !_obscure1),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Konfirmasi Kata Sandi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(
            controller: _confirmController,
            obscureText: _obscure2,
            decoration: InputDecoration(
              hintText: 'Ulangi kata sandi',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              prefixIcon: const Icon(Icons.lock_outline_rounded, color: AuthUiTokens.deepCobalt),
              suffixIcon: IconButton(
                icon: Icon(_obscure2 ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _obscure2 = !_obscure2),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ],
      ),
      bottomAction: AuthGradientButton(label: 'Lanjut Buat PIN', onPressed: _next),
    );
  }
}
