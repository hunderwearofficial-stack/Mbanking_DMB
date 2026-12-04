import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_exception.dart';
import '../../../data/repositories/account_repository.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import '../../widgets/transaction_pin_dialog.dart';

class RegisterWithdrawalAccountScreen extends StatefulWidget {
  final String sourceAccountNo;

  const RegisterWithdrawalAccountScreen({
    super.key,
    required this.sourceAccountNo,
  });

  @override
  State<RegisterWithdrawalAccountScreen> createState() =>
      _RegisterWithdrawalAccountScreenState();
}

class _RegisterWithdrawalAccountScreenState
    extends State<RegisterWithdrawalAccountScreen> {
  static const List<Map<String, dynamic>> _fallbackBanks = [
    {'code': 'DMB', 'name': 'Bank DMB (Tabungan DMB)', 'classification_name': 'Sesama Bank DMB', 'effective_fee': 0},
    {'code': 'BCA', 'name': 'BCA', 'classification_name': 'BI-FAST', 'effective_fee': 2500},
    {'code': 'BRI', 'name': 'BRI', 'classification_name': 'BI-FAST', 'effective_fee': 2500},
    {'code': 'BNI', 'name': 'BNI', 'classification_name': 'BI-FAST', 'effective_fee': 2500},
    {'code': 'MANDIRI', 'name': 'Mandiri', 'classification_name': 'BI-FAST', 'effective_fee': 2500},
  ];

  List<Map<String, dynamic>> _bankList = List<Map<String, dynamic>>.from(_fallbackBanks);
  String _selectedBankCode = 'BCA';
  String _selectedBankName = 'BCA';

  final _accountCtrl = TextEditingController();
  final _holderCtrl = TextEditingController();

  bool _isChecking = false;
  bool _isSaving = false;
  bool _checked = false;
  bool _nameMatched = false;
  bool _inquiryAvailable = false;
  String _ownerName = '';
  String _mismatchReason = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadBanks();
    });
  }

  Future<void> _loadBanks() async {
    try {
      final list = await context.read<AccountRepository>().getWithdrawalBanks();
      if (!mounted || list.isEmpty) return;
      setState(() {
        _bankList = list;
        if (!_bankList.any((b) => (b['code'] ?? '').toString() == _selectedBankCode)) {
          _selectedBankCode = (_bankList.first['code'] ?? '').toString();
          _selectedBankName = (_bankList.first['name'] ?? '').toString();
        } else {
          final cur = _bankList.firstWhere((b) => (b['code'] ?? '').toString() == _selectedBankCode);
          _selectedBankName = (cur['name'] ?? _selectedBankName).toString();
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _accountCtrl.dispose();
    _holderCtrl.dispose();
    super.dispose();
  }

  void _resetCheck() {
    _checked = false;
    _nameMatched = false;
    _inquiryAvailable = false;
    _mismatchReason = '';
  }

  Future<void> _checkAccount() async {
    final accNo = _accountCtrl.text.trim();
    if (accNo.length < 5) {
      AppToast.showError(context, 'Nomor rekening tujuan minimal 5 digit.');
      return;
    }

    setState(() => _isChecking = true);
    try {
      final res =
          await context.read<AccountRepository>().inquireWithdrawalAccount(
                sourceAccountNo: widget.sourceAccountNo,
                bankCode: _selectedBankCode,
                bankName: _selectedBankName,
                accountNumber: accNo,
                accountHolderName: _holderCtrl.text.trim(),
              );
      if (!mounted) return;
      final holder = (res['account_holder_name'] ?? '').toString().trim();
      final owner = (res['owner_name'] ?? '').toString().trim();
      final matched = res['is_name_match'] == true;
      final inqAvail = res['inquiry_available'] == true;
      final mismatch = (res['mismatch_reason'] ?? '').toString().trim();

      setState(() {
        _isChecking = false;
        _checked = true;
        _inquiryAvailable = inqAvail;
        _ownerName = owner;
        _nameMatched = matched;
        _mismatchReason = mismatch;
        if (holder.isNotEmpty) {
          _holderCtrl.text = holder;
        }
      });

      if (matched) {
        AppToast.showSuccess(
          context,
          'Nama pemilik rekening cocok dengan pemilik tabungan.',
          title: 'Rekening Terverifikasi',
        );
      } else if (mismatch.isNotEmpty) {
        AppToast.showError(context, mismatch, title: 'Nama Tidak Cocok');
      } else if (!inqAvail && holder.isEmpty) {
        AppToast.showInfo(
          context,
          'Masukkan nama pemilik rekening tujuan sesuai nama pemilik tabungan ($owner), lalu klik Cek lagi.',
          title: 'Verifikasi Nama Diperlukan',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isChecking = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Gagal memeriksa rekening tujuan.'),
      );
    }
  }

  Future<void> _saveAccount() async {
    final accNo = _accountCtrl.text.trim();
    if (accNo.length < 5) {
      AppToast.showError(context, 'Nomor rekening tujuan minimal 5 digit.');
      return;
    }

    if (!_checked || !_nameMatched) {
      await _checkAccount();
      if (!mounted || !_nameMatched) return;
    }

    final repo = context.read<AccountRepository>();
    setState(() => _isSaving = true);

    final pin = await showTransactionPinDialog(
      context,
      title: 'Otorisasi Pendaftaran Rekening',
      subtitle:
          'Masukkan 6 digit PIN transaksi Anda untuk mendaftarkan rekening $_selectedBankName ($accNo).',
      onSubmit: (pin) => repo.registerSavedWithdrawalAccount(
        bankCode: _selectedBankCode,
        bankName: _selectedBankName,
        accountNumber: accNo,
        accountHolderName: _holderCtrl.text.trim(),
        pin: pin,
      ),
    );

    if (!mounted) return;
    setState(() => _isSaving = false);
    if (pin == null) return;

    AppToast.showSuccess(
      context,
      'Rekening tujuan berhasil didaftarkan dan siap digunakan untuk penarikan.',
      title: 'Rekening Terdaftar',
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AuthSwooshCanvas(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const DmbPageHeader(
              title: 'Tambah Rekening Tujuan',
              subtitle: 'Daftarkan rekening atas nama pemilik tabungan',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AuthUiTokens.softBlueBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AuthUiTokens.softBlueBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          color: AppColors.primaryNavy,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Demi keamanan, rekening tujuan wajib atas nama yang sama dengan pemilik rekening tabungan Anda dan diverifikasi dengan PIN Transaksi.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryNavy,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          value: _bankList.any((b) => (b['code'] ?? '').toString() == _selectedBankCode)
                              ? _selectedBankCode
                              : (_bankList.first['code'] ?? '').toString(),
                          isExpanded: true,
                          decoration: _inputDeco('Bank Tujuan'),
                          items: _bankList.map((b) {
                            final code = (b['code'] ?? '').toString();
                            final name = (b['name'] ?? code).toString();
                            final clsName = (b['classification_name'] ?? b['classification'] ?? '').toString();
                            final feeNum = double.tryParse((b['effective_fee'] ?? '0').toString()) ?? 0;
                            final feeStr = feeNum <= 0 ? 'Gratis' : 'Rp ${feeNum.toInt()}';
                            final label = clsName.isNotEmpty ? '$name · $clsName ($feeStr)' : name;
                            return DropdownMenuItem(
                              value: code,
                              child: Text(
                                label,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (code) {
                            if (code == null) return;
                            final found = _bankList.firstWhere((e) => (e['code'] ?? '').toString() == code);
                            setState(() {
                              _selectedBankCode = code;
                              _selectedBankName = (found['name'] ?? code).toString();
                              _resetCheck();
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _accountCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                onChanged: (_) => setState(_resetCheck),
                                decoration: _inputDeco('Nomor Rekening Tujuan'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 82,
                              height: 48,
                              child: ElevatedButton(
                                onPressed: _isChecking ? null : _checkAccount,
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                  padding: EdgeInsets.zero,
                                  backgroundColor: AppColors.primaryNavy,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: _isChecking
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                  Colors.white),
                                        ),
                                      )
                                    : const Text(
                                        'Cek',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700),
                                      ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _holderCtrl,
                          readOnly: true,
                          decoration: _inputDeco(
                            'Nama Pemilik Rekening (otomatis dari Bank/CBS)',
                          ),
                        ),
                        if (_checked) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: _nameMatched
                                  ? AppColors.successLight
                                  : AppColors.dangerLight,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: _nameMatched
                                    ? AppColors.successBorder
                                    : AppColors.dangerBorder,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _nameMatched
                                      ? Icons.check_circle_rounded
                                      : Icons.error_outline_rounded,
                                  color: _nameMatched
                                      ? AppColors.dmbGreen
                                      : AppColors.danger,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _nameMatched
                                        ? 'Nama pemilik rekening cocok dengan pemilik tabungan ($_ownerName).'
                                        : (_mismatchReason.isNotEmpty
                                            ? _mismatchReason
                                            : 'Klik "Cek" setelah mengisi nama pemilik rekening untuk verifikasi.'),
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: _nameMatched
                                          ? const Color(0xFF14532D)
                                          : const Color(0xFF991B1B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  AuthGradientButton(
                    label: 'Verifikasi PIN & Simpan Rekening',
                    isLoading: _isSaving,
                    onPressed: _isSaving ? null : _saveAccount,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.plusJakartaSans(
        fontSize: 12.5,
        color: AppColors.textMuted,
      ),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primaryNavy, width: 1.5),
      ),
    );
  }
}
