import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/money/money.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/repositories/account_repository.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/auth/auth_state.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import '../../widgets/dmb_robot_loading.dart';
import '../../widgets/transaction_pin_dialog.dart';
import 'register_withdrawal_account_screen.dart';

class SavingsWithdrawalScreen extends StatefulWidget {
  final String? initialAccountNo;

  const SavingsWithdrawalScreen({super.key, this.initialAccountNo});

  @override
  State<SavingsWithdrawalScreen> createState() =>
      _SavingsWithdrawalScreenState();
}

class _SavingsWithdrawalScreenState extends State<SavingsWithdrawalScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  bool _loadingInitial = true;
  bool _isSubmitting = false;

  List<Map<String, dynamic>> _savingsAccounts = [];
  List<Map<String, dynamic>> _savedAccounts = [];
  List<Map<String, dynamic>> _withdrawals = [];
  List<Map<String, dynamic>> _transferMethods = [];

  String? _selectedSourceAccountNo;
  String? _selectedSavedAccountId;
  String _selectedTransferMethod = 'BI_FAST';

  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadInitialData(showSpinner: false);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData({bool showSpinner = true}) async {
    if (showSpinner && mounted) {
      setState(() => _loadingInitial = true);
    }
    final repo = context.read<AccountRepository>();
    String? cif;
    try {
      final authState = context.read<AuthCubit>().state;
      if (authState is AuthAuthenticated) cif = authState.user.cif;
      if (cif == null || cif.isEmpty) {
        cif = await context.read<AuthCubit>().authRepository.secureStorage.getCIF();
      }
    } catch (_) {}

    List<Map<String, dynamic>> savings = [];
    List<Map<String, dynamic>> saved = [];
    List<Map<String, dynamic>> history = [];
    List<Map<String, dynamic>> methods = [];
    String? loadErr;

    try {
      savings = await repo.getSavingsAccounts(cifNumber: cif);
    } catch (e) {
      loadErr = ApiException.humanize(e, fallback: 'Gagal memuat data tabungan.');
    }

    try {
      saved = await repo.getSavedWithdrawalAccounts();
    } catch (_) {}

    try {
      history = await repo.getMySavingsWithdrawals();
    } catch (_) {}

    try {
      methods = await repo.getWithdrawalTransferMethods();
    } catch (_) {}

    if (!mounted) return;

    final seenNos = <String>{};
    final uniqueSavings = <Map<String, dynamic>>[];
    for (final s in savings) {
      final no = _pickAccountNo(s);
      if (no.isNotEmpty && seenNos.add(no)) {
        uniqueSavings.add(s);
      }
    }

    String? initialNo = widget.initialAccountNo;
    if (initialNo == null ||
        initialNo.isEmpty ||
        !uniqueSavings.any((s) => _pickAccountNo(s) == initialNo)) {
      initialNo =
          uniqueSavings.isNotEmpty ? _pickAccountNo(uniqueSavings.first) : null;
    }

    String? selectedSaved = _selectedSavedAccountId;
    if (selectedSaved == null ||
        !saved.any((x) => (x['id'] ?? '').toString() == selectedSaved)) {
      selectedSaved = saved.isNotEmpty ? (saved.first['id'] ?? '').toString() : null;
    }

    if (methods.isEmpty) {
      methods = [
        {'code': 'DMB', 'name': 'Sesama Bank DMB', 'fee': 0},
        {'code': 'BI_FAST', 'name': 'BI-FAST', 'fee': 2500},
        {'code': 'ONLINE', 'name': 'Transfer Online', 'fee': 6500},
        {'code': 'SKN', 'name': 'SKN / LLG', 'fee': 2900},
        {'code': 'RTGS', 'name': 'RTGS', 'fee': 25000},
      ];
    }

    final extMethods = methods
        .where((m) => (m['code'] ?? '').toString().toUpperCase() != 'DMB')
        .toList();
    String selectedMethod = _selectedTransferMethod;
    if (!extMethods.any((m) => (m['code'] ?? '').toString().toUpperCase() == selectedMethod)) {
      selectedMethod = extMethods.isNotEmpty
          ? (extMethods.first['code'] ?? 'BI_FAST').toString().toUpperCase()
          : 'BI_FAST';
    }

    setState(() {
      _savingsAccounts = uniqueSavings;
      _savedAccounts = saved;
      _withdrawals = history;
      _transferMethods = methods;
      _selectedSourceAccountNo = initialNo;
      _selectedSavedAccountId = selectedSaved;
      _selectedTransferMethod = selectedMethod;
      _loadingInitial = false;
    });

    if (loadErr != null) {
      AppToast.showError(context, loadErr);
    }
  }

  String _pickAccountNo(Map<String, dynamic> acc) {
    for (final k in ['nomor_rekening', 'account_number', 'no_rekening']) {
      final v = (acc[k] ?? '').toString().trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  Map<String, dynamic>? get _selectedSavingsMap {
    if (_selectedSourceAccountNo == null) return null;
    for (final s in _savingsAccounts) {
      if (_pickAccountNo(s) == _selectedSourceAccountNo) return s;
    }
    return null;
  }

  Money _availBalanceOf(Map<String, dynamic> s) {
    if (s['saldo_tersedia'] != null) {
      return Money.tryParse(s['saldo_tersedia']) ?? Money.zero();
    }
    final saldo = Money.tryParse(s['saldo'] ?? s['balance']) ?? Money.zero();
    final blokir = Money.tryParse(s['saldo_blokir']) ?? Money.zero();
    final avail = saldo - blokir;
    return avail.isNegative ? Money.zero() : avail;
  }

  Money get _selectedAvailableBalance {
    final s = _selectedSavingsMap;
    if (s == null) return Money.zero();
    return _availBalanceOf(s);
  }

  Map<String, dynamic>? get _selectedSavedAccount {
    if (_selectedSavedAccountId == null) return null;
    for (final item in _savedAccounts) {
      if ((item['id'] ?? '').toString() == _selectedSavedAccountId) return item;
    }
    return null;
  }

  bool get _isDestDmb {
    final dest = _selectedSavedAccount;
    if (dest == null) return false;
    return (dest['bank_code'] ?? '').toString().trim().toUpperCase() == 'DMB';
  }

  List<Map<String, dynamic>> get _externalMethods => _transferMethods
      .where((m) => (m['code'] ?? '').toString().toUpperCase() != 'DMB')
      .toList();

  String get _effectiveMethodCode =>
      _isDestDmb ? 'DMB' : _selectedTransferMethod;

  Map<String, dynamic>? get _effectiveMethodMap {
    final target = _effectiveMethodCode;
    for (final m in _transferMethods) {
      if ((m['code'] ?? '').toString().toUpperCase() == target) return m;
    }
    return null;
  }

  Money get _effectiveAdminFee {
    final m = _effectiveMethodMap;
    if (m == null) return _isDestDmb ? Money.zero() : Money.rupiah(2500);
    return Money.tryParse(m['fee']) ?? Money.zero();
  }

  Money get _enteredAmount {
    final raw =
        int.tryParse(_amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    return raw > 0 ? Money.rupiah(raw) : Money.zero();
  }

  Money get _totalDebit => _enteredAmount + _effectiveAdminFee;

  Future<void> _openRegisterAccountPage() async {
    final srcNo = _selectedSourceAccountNo ?? '';
    if (srcNo.isEmpty) {
      AppToast.showError(context, 'Rekening tabungan sumber belum tersedia.');
      return;
    }
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RegisterWithdrawalAccountScreen(sourceAccountNo: srcNo),
      ),
    );
    if (added == true && mounted) {
      await _loadInitialData(showSpinner: false);
    }
  }

  Future<void> _deleteSavedAccount(String id) async {
    try {
      await context.read<AccountRepository>().deleteSavedWithdrawalAccount(id);
      if (!mounted) return;
      setState(() {
        _savedAccounts.removeWhere((x) => (x['id'] ?? '').toString() == id);
        if (_selectedSavedAccountId == id) {
          _selectedSavedAccountId = _savedAccounts.isNotEmpty
              ? (_savedAccounts.first['id'] ?? '').toString()
              : null;
        }
      });
      AppToast.showSuccess(context, 'Rekening tujuan dihapus.');
    } catch (e) {
      if (!mounted) return;
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Gagal menghapus rekening tujuan.'),
      );
    }
  }

  Future<void> _submit() async {
    final srcNo = _selectedSourceAccountNo ?? '';
    if (srcNo.isEmpty) {
      AppToast.showError(context, 'Pilih rekening tabungan sumber terlebih dahulu.');
      return;
    }
    final dest = _selectedSavedAccount;
    if (dest == null) {
      AppToast.showError(
        context,
        'Pilih atau daftarkan rekening tujuan terlebih dahulu.',
      );
      return;
    }

    final rawAmount =
        int.tryParse(_amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    if (rawAmount <= 0) {
      AppToast.showError(context, 'Masukkan nominal penarikan yang valid.');
      return;
    }

    final reqMoney = Money.rupiah(rawAmount);
    final totalDebit = reqMoney + _effectiveAdminFee;
    if (totalDebit > _selectedAvailableBalance) {
      AppToast.showError(
        context,
        'Total penarikan + biaya admin (${CurrencyFormatter.formatRupiah(totalDebit)}) melebihi saldo tersedia (${CurrencyFormatter.formatRupiah(_selectedAvailableBalance)}).',
      );
      return;
    }

    final bankCode = (dest['bank_code'] ?? '').toString().trim().toUpperCase();
    final bankName = (dest['bank_name'] ?? '').toString().trim();
    final accNo = (dest['account_number'] ?? '').toString().trim();
    final holder = (dest['account_holder_name'] ?? '').toString().trim();
    final methodCode = _effectiveMethodCode;

    final repo = context.read<AccountRepository>();
    setState(() => _isSubmitting = true);

    final pin = await showTransactionPinDialog(
      context,
      subtitle:
          'Masukkan 6 digit PIN transaksi Anda untuk menarik ${CurrencyFormatter.formatRupiah(reqMoney)} (biaya admin ${CurrencyFormatter.formatRupiah(_effectiveAdminFee)}) ke $bankName ($accNo).',
      onSubmit: (pin) => repo.submitSavingsWithdrawal(
        sourceAccountNo: srcNo,
        destBankCode: bankCode,
        destBankName: bankName,
        destAccountNo: accNo,
        destAccountHolder: holder,
        amount: reqMoney,
        transferMethod: methodCode,
        note: _noteCtrl.text.trim(),
        saveAccount: true,
        pin: pin,
      ),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (pin == null) return;

    AppToast.showSuccess(
      context,
      'Pengajuan penarikan tabungan berhasil dikirim ke tim Akunting.',
      title: 'Pengajuan Terkirim',
    );
    _amountCtrl.clear();
    _noteCtrl.clear();
    await _loadInitialData(showSpinner: false);
    if (mounted) {
      _tabController.animateTo(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthSwooshCanvas(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const DmbPageHeader(
              title: 'Penarikan Tabungan',
              subtitle: 'Tarik dana ke rekening bank terdaftar',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Container(
                height: 44,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    color: AppColors.primaryNavy,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  labelStyle: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: AppColors.textMuted,
                  tabs: [
                    const Tab(text: 'Ajukan Penarikan'),
                    Tab(text: 'Riwayat (${_withdrawals.length})'),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _loadingInitial
                  ? const Center(child: DmbRobotLoading(size: 84))
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildFormTab(),
                        _buildHistoryTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormTab() {
    if (_savingsAccounts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Anda belum memiliki rekening tabungan aktif.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle('1. Rekening Tabungan Sumber'),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _savingsAccounts
                        .any((a) => _pickAccountNo(a) == _selectedSourceAccountNo)
                    ? _selectedSourceAccountNo
                    : null,
                isExpanded: true,
                decoration: _inputDeco('Pilih rekening tabungan'),
                items: _savingsAccounts.map((acc) {
                  final no = _pickAccountNo(acc);
                  final prod = (acc['nama_produk'] ?? 'Tabungan DMB').toString();
                  final bal = _availBalanceOf(acc);
                  return DropdownMenuItem(
                    value: no,
                    child: Text(
                      '$prod · $no (${CurrencyFormatter.formatRupiah(bal)})',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (v) => setState(() => _selectedSourceAccountNo = v),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AuthUiTokens.softBlueBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AuthUiTokens.softBlueBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Saldo Tersedia',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      CurrencyFormatter.formatRupiah(_selectedAvailableBalance),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        color: AppColors.primaryNavy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: _sectionTitle('2. Rekening Tujuan Terdaftar'),
                  ),
                  TextButton.icon(
                    onPressed: _openRegisterAccountPage,
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                    label: const Text(
                      'Tambah Rekening',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_savedAccounts.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.account_balance_outlined,
                        color: AppColors.textMuted,
                        size: 28,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Belum ada rekening tujuan terdaftar.\nDaftarkan terlebih dahulu rekening bank atas nama Anda.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: AppColors.textMuted,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _openRegisterAccountPage,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Daftarkan Rekening Tujuan'),
                      ),
                    ],
                  ),
                )
              else
                ..._savedAccounts.map((item) {
                  final id = (item['id'] ?? '').toString();
                  final bank = (item['bank_name'] ?? '').toString();
                  final no = (item['account_number'] ?? '').toString();
                  final holder = (item['account_holder_name'] ?? '').toString();
                  final isSelected = _selectedSavedAccountId == id;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AuthUiTokens.softBlueBg
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primaryNavy
                            : const Color(0xFFE2E8F0),
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: ListTile(
                      dense: true,
                      onTap: () => setState(() => _selectedSavedAccountId = id),
                      leading: Icon(
                        isSelected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: isSelected
                            ? AppColors.primaryNavy
                            : AppColors.textMuted,
                        size: 20,
                      ),
                      title: Text(
                        '$bank · $no',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.titleDark,
                        ),
                      ),
                      subtitle: Text(
                        'a.n. $holder (Terverifikasi)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          color: AppColors.dmbGreen,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: AppColors.danger,
                        ),
                        onPressed: () => _deleteSavedAccount(id),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle('3. Nominal, Metode Transfer & Keterangan'),
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: _inputDeco('Nominal Penarikan (Rp)').copyWith(
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _quickChip('100rb', 100000),
                  _quickChip('500rb', 500000),
                  _quickChip('1 Juta', 1000000),
                  _quickChip('5 Juta', 5000000),
                ],
              ),
              const SizedBox(height: 12),
              if (_isDestDmb)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.successLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.successBorder),
                  ),
                  child: Text(
                    'Metode: Sesama Bank DMB (Gratis Biaya Admin)',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF14532D),
                    ),
                  ),
                )
              else if (_externalMethods.isNotEmpty)
                DropdownButtonFormField<String>(
                  value: _externalMethods.any((m) =>
                          (m['code'] ?? '').toString().toUpperCase() ==
                          _selectedTransferMethod)
                      ? _selectedTransferMethod
                      : (_externalMethods.first['code'] ?? 'BI_FAST')
                          .toString()
                          .toUpperCase(),
                  isExpanded: true,
                  decoration: _inputDeco('Metode Transfer'),
                  items: _externalMethods.map((m) {
                    final code = (m['code'] ?? '').toString().toUpperCase();
                    final name = (m['name'] ?? code).toString();
                    final fee = Money.tryParse(m['fee']) ?? Money.zero();
                    final feeLabel = fee == Money.zero()
                        ? 'Gratis'
                        : CurrencyFormatter.formatRupiah(fee);
                    return DropdownMenuItem(
                      value: code,
                      child: Text(
                        '$name · Biaya $feeLabel',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _selectedTransferMethod = v);
                    }
                  },
                ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    _summaryRow(
                      'Nominal Penarikan',
                      CurrencyFormatter.formatRupiah(_enteredAmount),
                    ),
                    const SizedBox(height: 6),
                    _summaryRow(
                      'Biaya Admin (${(_effectiveMethodMap?['name'] ?? _effectiveMethodCode).toString()})',
                      _effectiveAdminFee == Money.zero()
                          ? 'Gratis'
                          : CurrencyFormatter.formatRupiah(_effectiveAdminFee),
                    ),
                    const Divider(height: 14),
                    _summaryRow(
                      'Total Dipotong',
                      CurrencyFormatter.formatRupiah(_totalDebit),
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                maxLength: 150,
                decoration: _inputDeco('Keterangan (opsional)'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AuthGradientButton(
          label: 'Ajukan Penarikan Tabungan',
          isLoading: _isSubmitting,
          onPressed: (_isSubmitting || _savedAccounts.isEmpty) ? null : _submit,
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: bold ? AppColors.titleDark : AppColors.textMuted,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: bold ? 13 : 12,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
            color: bold ? AppColors.primaryNavy : AppColors.titleDark,
          ),
        ),
      ],
    );
  }

  Widget _quickChip(String label, int value) {
    return ActionChip(
      label: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryNavy,
        ),
      ),
      backgroundColor: AuthUiTokens.softBlueBg,
      side: const BorderSide(color: AuthUiTokens.softBlueBorder),
      onPressed: () => setState(() => _amountCtrl.text = value.toString()),
    );
  }

  Widget _buildHistoryTab() {
    if (_withdrawals.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadInitialData(showSpinner: false),
        child: ListView(
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text(
                'Belum ada riwayat penarikan tabungan.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _loadInitialData(showSpinner: false),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _withdrawals.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, idx) {
          final w = _withdrawals[idx];
          final status = (w['status'] ?? 'PENDING').toString().toUpperCase();
          final bank = (w['dest_bank_name'] ?? '').toString();
          final accNo = (w['dest_account_no'] ?? '').toString();
          final holder = (w['dest_account_holder'] ?? '').toString();
          final refNo = (w['accounting_ref_no'] ?? '').toString();
          final notes = (w['accounting_notes'] ?? '').toString();
          final amount = Money.tryParse(w['amount']) ?? Money.zero();
          final adminFee = Money.tryParse(w['admin_fee']) ?? Money.zero();
          final method = (w['transfer_method'] ?? 'BI_FAST').toString();

          Color badgeBg = const Color(0xFFFEF3C7);
          Color badgeFg = const Color(0xFF92400E);
          String badgeLabel = 'Menunggu Akunting';
          if (status == 'PROCESSED') {
            badgeBg = AppColors.successLight;
            badgeFg = const Color(0xFF14532D);
            badgeLabel = 'Diproses Akunting';
          } else if (status == 'REJECTED') {
            badgeBg = AppColors.dangerLight;
            badgeFg = const Color(0xFF991B1B);
            badgeLabel = 'Ditolak';
          }

          return _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      CurrencyFormatter.formatRupiah(amount),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryNavy,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        badgeLabel,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeFg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Tujuan: $bank · $accNo (a.n. $holder)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.titleDark,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Metode: $method · Biaya Admin: ${adminFee == Money.zero() ? 'Gratis' : CurrencyFormatter.formatRupiah(adminFee)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (refNo.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Ref Akunting: $refNo',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.dmbGreen,
                    ),
                  ),
                ],
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Catatan: $notes',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: child,
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 13.5,
        fontWeight: FontWeight.w800,
        color: AppColors.titleDark,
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
