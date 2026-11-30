import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../blocs/account/account_cubit.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../blocs/auth/auth_state.dart';
import '../../widgets/dmb_robot_loading.dart';
import '../deposit/deposit_screen.dart';
import '../loan/loan_screen.dart';
import '../profile/profile_screen.dart';
import 'balance_summary_screen.dart';

/// Menu My Account (Pak Franky #4 & #11):
/// Menampilkan Data Identitas Nasabah (termasuk Tanggal Lahir) dan
/// seluruh produk aktif yang dimiliki nasabah: Tabungan, Pinjaman, dan Deposito.
class MyAccountScreen extends StatefulWidget {
  const MyAccountScreen({super.key, this.isTab = false});
  final bool isTab;

  @override
  State<MyAccountScreen> createState() => _MyAccountScreenState();
}

class _MyAccountScreenState extends State<MyAccountScreen> {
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

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      appBar: AppBar(
        backgroundColor: AppColors.primaryNavy,
        foregroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: !widget.isTab,
        title: Text(
          'My Account',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Detail Profil Lengkap',
            icon: const Icon(Icons.badge_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ProfileScreen(isTab: false)),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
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
            final dob = _pickField(
              data.profile,
              ['tgl_lahir', 'tanggal_lahir', 'birth_date'],
              fallback: (authUser?.tglLahir.trim().isNotEmpty ?? false) ? authUser!.tglLahir : '-',
            );
            final phone = _pickField(
              data.profile,
              ['phone_number', 'nohp', 'no_hp'],
              fallback: authUser?.phoneNumber ?? '-',
            );

            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
              children: [
                // Identity Card with Tanggal Lahir (#11)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primaryNavy, AppColors.royalBlue],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: Colors.white.withValues(alpha: 0.18),
                            child: const Icon(Icons.person_rounded, color: Colors.white, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  fullName,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: Colors.white,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'CIF: $cif',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24, color: Colors.white24),
                      Row(
                        children: [
                          Expanded(
                            child: _identityMeta('Tanggal Lahir', dob, Icons.cake_outlined),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _identityMeta('No. Handphone', phone, Icons.smartphone_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
                _sectionHeader(
                  title: 'Tabungan (${data.savings.length})',
                  icon: Icons.account_balance_wallet_rounded,
                  onTapAll: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const BalanceSummaryScreen()),
                  ),
                ),
                const SizedBox(height: 8),
                if (data.savings.isEmpty)
                  _emptyCard('Belum ada rekening tabungan aktif.')
                else
                  ...data.savings.map((acc) {
                    final no = _pickField(acc, ['account_number', 'no_rekening', 'rekening']);
                    final name = _pickField(acc, ['product_name', 'nama_produk', 'jenis_tabungan'],
                        fallback: 'Tabungan Bank DMB');
                    final bal = Money.tryParse(acc['balance'] ?? acc['saldo']) ?? Money.zero();
                    return _productCard(
                      title: name,
                      subtitle: 'No. Rek: $no',
                      trailing: CurrencyFormatter.formatRupiah(bal),
                      icon: Icons.savings_rounded,
                      color: AppColors.primaryNavy,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const BalanceSummaryScreen()),
                      ),
                    );
                  }),

                const SizedBox(height: 18),
                _sectionHeader(
                  title: 'Deposito (${data.deposits.length})',
                  icon: Icons.account_balance_rounded,
                  onTapAll: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DepositScreen()),
                  ),
                ),
                const SizedBox(height: 8),
                if (data.deposits.isEmpty)
                  _emptyCard('Anda belum memiliki rekening deposito.')
                else
                  ...data.deposits.map((dep) {
                    final no = _pickField(dep, ['account_number', 'no_bilyet', 'no_rekening']);
                    final name = _pickField(dep, ['product_name', 'nama_produk'], fallback: 'Deposito Berjangka');
                    final nominal = Money.tryParse(dep['nominal'] ?? dep['balance'] ?? dep['saldo']) ?? Money.zero();
                    return _productCard(
                      title: name,
                      subtitle: 'No. Bilyet: $no',
                      trailing: CurrencyFormatter.formatRupiah(nominal),
                      icon: Icons.verified_rounded,
                      color: const Color(0xFF0E7490),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const DepositScreen()),
                      ),
                    );
                  }),

                const SizedBox(height: 18),
                _sectionHeader(
                  title: 'Pinjaman / Kredit (${data.loans.length})',
                  icon: Icons.credit_score_rounded,
                  onTapAll: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LoanScreen()),
                  ),
                ),
                const SizedBox(height: 8),
                if (data.loans.isEmpty)
                  _emptyCard('Anda tidak memiliki fasilitas pinjaman aktif.')
                else
                  ...data.loans.map((loan) {
                    final no = _pickField(loan, ['account_number', 'no_rekening', 'no_pinjaman']);
                    final name = _pickField(loan, ['product_name', 'nama_produk', 'jenis_kredit'],
                        fallback: 'Fasilitas Kredit');
                    final outstanding = Money.tryParse(
                      loan['outstanding_balance'] ?? loan['baki_debet'] ?? loan['plafond'],
                    ) ?? Money.zero();
                    return _productCard(
                      title: name,
                      subtitle: 'No. Kredit: $no',
                      trailing: CurrencyFormatter.formatRupiah(outstanding),
                      icon: Icons.receipt_long_rounded,
                      color: const Color(0xFF1D4ED8),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const LoanScreen()),
                      ),
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _identityMeta(String label, String value, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF57DDD3), size: 17),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader({
    required String title,
    required IconData icon,
    required VoidCallback onTapAll,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(icon, size: 19, color: AppColors.primaryNavy),
            const SizedBox(width: 8),
            Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.titleDark,
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: onTapAll,
          child: const Text('Lihat Detail', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
      ],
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
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.titleDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  trailing,
                  style: TextStyle(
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
