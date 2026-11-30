import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_colors.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../widgets/auth_ui_kit.dart';
import '../../widgets/dmb_robot_loading.dart';
import 'activation_flow_data.dart';
import 'new_account_contact_page.dart';
import 'new_account_flow_data.dart';

/// Page 1 of 7: Wondr-style full-white Pilih Produk Tabungan screen.
class NewAccountOnboardingScreen extends StatefulWidget {
  const NewAccountOnboardingScreen({super.key});

  @override
  State<NewAccountOnboardingScreen> createState() => _NewAccountOnboardingScreenState();
}

class _NewAccountOnboardingScreenState extends State<NewAccountOnboardingScreen> {
  final _flow = NewAccountFlowData();
  bool _loadingProducts = true;
  List<Map<String, dynamic>> _products = [];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    setState(() => _loadingProducts = true);
    try {
      final list = await context.read<AuthCubit>().authRepository.getPublicSavingsProducts();
      if (!mounted) return;
      setState(() {
        _products = list;
        if (list.isNotEmpty) _flow.selectedProduct = list.first;
        _loadingProducts = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingProducts = false);
    }
  }

  void _next() {
    if (_flow.selectedProduct == null) return;
    Navigator.of(context).push(buildWondrPageRoute(NewAccountContactPage(flow: _flow)));
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 1,
      totalSteps: 7,
      useMascot: true,
      title: 'Pilih produk tabunganmu',
      subtitle: 'Produk resmi Bank DMB sesuai kebutuhan transaksi & simpanan Anda.',
      body: _buildBody(),
      bottomAction: _products.isEmpty && !_loadingProducts
          ? AuthGradientButton(label: 'Muat Ulang Produk', onPressed: _loadProducts)
          : AuthGradientButton(
              label: 'Lanjutkan',
              onPressed: _loadingProducts || _flow.selectedProduct == null ? null : _next,
            ),
    );
  }

  Widget _buildBody() {
    if (_loadingProducts) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: DmbRobotLoading(size: 64)),
      );
    }
    if (_products.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AuthUiTokens.inputBorder),
        ),
        child: const Text(
          'Daftar produk tabungan belum tersedia saat ini.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _products.map((p) {
        final isSelected = _flow.selectedProduct == p;
        final name = (p['nama_produk'] ?? p['nama'] ?? 'Tabungan Bank DMB').toString();
        final code = (p['kode_produk'] ?? p['kode'] ?? '').toString();
        final rate = (p['suku_bunga'] ?? p['bunga'] ?? '').toString();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            onTap: () => setState(() => _flow.selectedProduct = p),
            borderRadius: BorderRadius.circular(18),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isSelected ? AuthUiTokens.softBlueBg : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isSelected ? AuthUiTokens.royalBlue : const Color(0xFFE2E8F0),
                  width: isSelected ? 1.8 : 1.2,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: isSelected ? AuthUiTokens.royalBlue.withValues(alpha: 0.12) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.savings_rounded, color: AuthUiTokens.deepCobalt),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AuthUiTokens.titleDark,
                          ),
                        ),
                        if (code.isNotEmpty || rate.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            [if (code.isNotEmpty) 'Kode $code', if (rate.isNotEmpty) 'Bunga $rate'].join(' • '),
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                    color: isSelected ? AuthUiTokens.royalBlue : const Color(0xFFCBD5E1),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
