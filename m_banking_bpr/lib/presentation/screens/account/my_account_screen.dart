import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../blocs/account/account_cubit.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/auth/auth_state.dart';
import '../../widgets/auth_ui_kit.dart';
import '../../widgets/dmb_robot_loading.dart';
import '../deposit/deposit_screen.dart';
import '../loan/loan_screen.dart';
import 'balance_summary_screen.dart';
import 'savings_withdrawal_screen.dart';

class MyAccountScreen extends StatefulWidget {
  const MyAccountScreen({super.key, this.isTab = false});
  final bool isTab;

  @override
  State<MyAccountScreen> createState() => _MyAccountScreenState();
}

class _MyAccountScreenState extends State<MyAccountScreen> {
  int _selectedFilter = 0;

  late Future<({
    Map<String, dynamic> profile,
    List<Map<String, dynamic>> savings,
    List<Map<String, dynamic>> loans,
    List<Map<String, dynamic>> deposits,
  })> _future;

  @override
  void initState() {
    super.initState();
    _future = _loadAll();
  }

  Future<({
    Map<String, dynamic> profile,
    List<Map<String, dynamic>> savings,
    List<Map<String, dynamic>> loans,
    List<Map<String, dynamic>> deposits,
  })> _loadAll() async {
    final repo = context.read<AccountCubit>().accountRepository;
    final results = await Future.wait([
      repo.getCustomerProfile().catchError((_) => <String, dynamic>{}),
      repo.getSavingsAccounts().catchError((_) => <Map<String, dynamic>>[]),
      repo.getLoans().catchError((_) => <Map<String, dynamic>>[]),
      repo.getDeposits().catchError((_) => <Map<String, dynamic>>[]),
    ]);

    final profileRaw = results[0] as Map<String, dynamic>;
    Map<String, dynamic> profile = {};
    if (profileRaw['customer'] is Map<String, dynamic>) {
      profile = profileRaw['customer'] as Map<String, dynamic>;
    } else if (profileRaw['data'] is Map<String, dynamic>) {
      profile = profileRaw['data'] as Map<String, dynamic>;
    } else {
      profile = profileRaw;
    }

    return (
      profile: profile,
      savings: (results[1] as List).whereType<Map<String, dynamic>>().toList(),
      loans: (results[2] as List).whereType<Map<String, dynamic>>().toList(),
      deposits: (results[3] as List).whereType<Map<String, dynamic>>().toList(),
    );
  }

  String _pickField(Map<String, dynamic> m, List<String> keys, {String fallback = '-'}) {
    for (final k in keys) {
      final v = (m[k] ?? '').toString().trim();
      if (v.isNotEmpty) return v;
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthCubit>().state;
    final authUser = authState is AuthAuthenticated ? authState.user : null;

    return AuthSwooshCanvas(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            DmbPageHeader(
              title: 'My Account',
              subtitle: 'Portofolio rekening & produk aktif Bank DMB',
              showBack: !widget.isTab,
            ),
            Expanded(
            child: RefreshIndicator(
              color: AppColors.primaryNavy,
              onRefresh: () async {
                setState(() => _future = _loadAll());
                await _future;
              },
              child: FutureBuilder(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: DmbRobotLoading(size: 64));
                  }
                  final data = snapshot.data ??
                      (
                        profile: <String, dynamic>{},
                        savings: <Map<String, dynamic>>[],
                        loans: <Map<String, dynamic>>[],
                        deposits: <Map<String, dynamic>>[],
                      );

                  final fullName = _pickField(
                    data.profile,
                    ['full_name', 'nama', 'nama_lengkap'],
                    fallback: authUser?.fullName ?? 'Nasabah Bank DMB',
                  );
                  final cif = _pickField(data.profile, ['cif', 'cif_number'], fallback: authUser?.cif ?? '-');

                  Money totalSavings = Money.zero();
                  for (final s in data.savings) {
                    totalSavings = totalSavings + (Money.tryParse(s['saldo'] ?? s['balance']) ?? Money.zero());
                  }
                  Money totalDeposits = Money.zero();
                  for (final d in data.deposits) {
                    totalDeposits = totalDeposits + (Money.tryParse(d['nominal'] ?? d['saldo'] ?? d['balance']) ?? Money.zero());
                  }
                  Money totalLoans = Money.zero();
                  for (final l in data.loans) {
                    totalLoans = totalLoans +
                        (Money.tryParse(l['baki_debet'] ?? l['outstanding_balance'] ?? l['plafon'] ?? l['plafond']) ??
                            Money.zero());
                  }
                  final totalAssets = totalSavings + totalDeposits;

                  final String cardLabel;
                  final Money cardAmount;
                  switch (_selectedFilter) {
                    case 1:
                      cardLabel = 'Total Saldo Tabungan (${data.savings.length} Rekening)';
                      cardAmount = totalSavings;
                      break;
                    case 2:
                      cardLabel = 'Total Nominal Deposito (${data.deposits.length} Bilyet)';
                      cardAmount = totalDeposits;
                      break;
                    case 3:
                      cardLabel = 'Total Sisa Pokok Pinjaman (${data.loans.length} Fasilitas)';
                      cardAmount = totalLoans;
                      break;
                    default:
                      cardLabel = 'Total Simpanan (Tabungan + Deposito)';
                      cardAmount = totalAssets;
                  }

                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
                    children: [

                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.primaryNavy,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryNavy.withValues(alpha: 0.24),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: Colors.white.withValues(alpha: 0.18),
                                  child: const Icon(Icons.person_rounded, color: Colors.white, size: 24),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        fullName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.plusJakartaSans(
                                          color: Colors.white,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        'CIF $cif',
                                        style: TextStyle(
                                          color: Colors.white.withValues(alpha: 0.8),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              cardLabel,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 11.5),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              CurrencyFormatter.formatRupiah(cardAmount),
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _filterChip(0, 'Semua (${data.savings.length + data.deposits.length + data.loans.length})'),
                            const SizedBox(width: 8),
                            _filterChip(1, 'Tabungan (${data.savings.length})'),
                            const SizedBox(width: 8),
                            _filterChip(2, 'Deposito (${data.deposits.length})'),
                            const SizedBox(width: 8),
                            _filterChip(3, 'Pinjaman (${data.loans.length})'),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      if (_selectedFilter == 0 || _selectedFilter == 1) ...[
                        _sectionHeader(
                          title: 'Tabungan',
                          onTapAll: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const BalanceSummaryScreen()),
                          ),
                        ),
                        if (data.savings.isEmpty)
                          _emptyCard('Belum ada rekening tabungan aktif.')
                        else ...[
                          ...data.savings.map((acc) {
                            final no = _pickField(acc, ['nomor_rekening', 'account_number', 'no_rekening', 'rekening']);
                            final name = _pickField(
                              acc,
                              ['nama_produk', 'product_name', 'jenis_tabungan'],
                              fallback: 'Tabungan Bank DMB',
                            );
                            final bal = Money.tryParse(acc['saldo'] ?? acc['balance']) ?? Money.zero();
                            return _productCard(
                              title: name,
                              subtitle: 'No. Rekening: $no',
                              trailing: CurrencyFormatter.formatRupiah(bal),
                              icon: Icons.account_balance_wallet_rounded,
                              color: AppColors.primaryNavy,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const BalanceSummaryScreen()),
                              ),
                            );
                          }),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                final primaryNo = _pickField(
                                  data.savings.first,
                                  ['nomor_rekening', 'account_number', 'no_rekening', 'rekening'],
                                );
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => SavingsWithdrawalScreen(
                                      initialAccountNo: primaryNo.isNotEmpty ? primaryNo : null,
                                    ),
                                  ),
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryNavy,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.outbox_rounded, size: 18),
                              label: const Text(
                                'Tarik Dana Tabungan',
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                      ],

                      if (_selectedFilter == 0 || _selectedFilter == 2) ...[
                        _sectionHeader(
                          title: 'Deposito',
                          onTapAll: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const DepositScreen()),
                          ),
                        ),
                        if (data.deposits.isEmpty)
                          _emptyCard('Anda belum memiliki rekening deposito.')
                        else
                          ...data.deposits.map((dep) {
                            final bilyet = _pickField(
                              dep,
                              ['nomor_bilyet', 'no_bilyet', 'nomor_rekening', 'account_number'],
                            );
                            final name = _pickField(
                              dep,
                              ['nama_produk', 'product_name'],
                              fallback: 'Deposito Berjangka',
                            );
                            final nominal = Money.tryParse(dep['nominal'] ?? dep['saldo'] ?? dep['balance']) ?? Money.zero();
                            return _productCard(
                              title: name,
                              subtitle: 'No. Bilyet: $bilyet',
                              trailing: CurrencyFormatter.formatRupiah(nominal),
                              icon: Icons.savings_rounded,
                              color: const Color(0xFF0E7490),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const DepositScreen()),
                              ),
                            );
                          }),
                        const SizedBox(height: 14),
                      ],

                      if (_selectedFilter == 0 || _selectedFilter == 3) ...[
                        _sectionHeader(
                          title: 'Pinjaman / Kredit',
                          onTapAll: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const LoanScreen()),
                          ),
                        ),
                        if (data.loans.isEmpty)
                          _emptyCard('Anda tidak memiliki fasilitas pinjaman aktif.')
                        else
                          ...data.loans.map((loan) {
                            final no = _pickField(
                              loan,
                              ['nomor_rekening', 'account_number', 'no_rekening', 'no_pinjaman'],
                            );
                            final name = _pickField(
                              loan,
                              ['nama_produk', 'product_name', 'jenis_kredit'],
                              fallback: 'Fasilitas Kredit',
                            );
                            final outstanding = Money.tryParse(
                                  loan['baki_debet'] ?? loan['outstanding_balance'] ?? loan['plafon'] ?? loan['plafond'],
                                ) ??
                                Money.zero();
                            return _productCard(
                              title: name,
                              subtitle: 'No. Kredit: $no',
                              trailing: CurrencyFormatter.formatRupiah(outstanding),
                              icon: Icons.credit_score_rounded,
                              color: const Color(0xFF1D4ED8),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const LoanScreen()),
                              ),
                            );
                          }),
                      ],
                    ],
                  );
                },
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(int index, String label) {
    final selected = _selectedFilter == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryNavy : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppColors.primaryNavy : AppColors.borderLight),
        ),
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _identityMeta(String label, String value, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF7DD3FC), size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 10.5)),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader({required String title, required VoidCallback onTapAll}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: AppColors.titleDark,
            ),
          ),
          InkWell(
            onTap: onTapAll,
            child: const Text(
              'Lihat Semua',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.royalBlue),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyCard(String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
    );
  }

  Widget _productCard({
    required String title,
    required String subtitle,
    required String trailing,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE8EEF6)),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryNavy.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: color, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.titleDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  trailing,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
