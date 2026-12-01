import 'package:flutter/material.dart';
import '../../widgets/dmb_robot_loading.dart';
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
import '../../widgets/auth_ui_kit.dart';
import '../../widgets/empty_state_view.dart';
import 'deposit_application_bottom_sheet.dart';
import 'deposit_detail_screen.dart';

class DepositScreen extends StatefulWidget {
  const DepositScreen({super.key});

  @override
  State<DepositScreen> createState() => _DepositScreenState();
}

class _DepositScreenState extends State<DepositScreen> {
  static const Color titleDark = AppColors.titleDark;
  static const Color textMuted = AppColors.textMuted;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _deposits = [];
  int _selectedFilterIndex = 0; // 0: Semua, 1: Aktif, 2: Non-Aktif / Lainnya

  @override
  void initState() {
    super.initState();
    _fetchDepositData();
  }

  Future<void> _fetchDepositData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authState = context.read<AuthCubit>().state;
      String? cif;
      if (authState is AuthAuthenticated) {
        cif = authState.user.cif;
      }
      if (cif == null || cif.isEmpty) {
        final storage = context.read<AuthCubit>().authRepository.secureStorage;
        cif = await storage.getCIF();
      }
      if (cif == null || cif.isEmpty) {
        if (mounted) {
          setState(() {
            _deposits = [];
            _isLoading = false;
          });
        }
        return;
      }

      if (!mounted) return;
      final repo = context.read<AccountRepository>();
      final items = await repo.getDeposits(cifNumber: cif);

      if (mounted) {
        setState(() {
          _deposits = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = ApiException.humanize(
            e,
            fallback: 'Layanan sedang mengalami gangguan. Silakan coba kembali beberapa saat lagi.',
          );
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Money? totalDana = const Money.zero();
    int countAktif = 0;
    int countLainnya = 0;

    for (final item in _deposits) {
      final nominal = Money.tryParse(item['nominal']);
      totalDana = (totalDana == null || nominal == null) ? null : totalDana + nominal;
      final status = item['status_rekening_keterangan']?.toString().toLowerCase() ?? '';
      if (status == 'aktif') {
        countAktif++;
      } else {
        countLainnya++;
      }
    }

    final filteredList = _deposits.where((item) {
      final status = item['status_rekening_keterangan']?.toString().toLowerCase() ?? '';
      if (_selectedFilterIndex == 1) return status == 'aktif';
      if (_selectedFilterIndex == 2) return status != 'aktif';
      return true;
    }).toList();

    return AuthSwooshCanvas(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            DmbPageHeader(
              title: 'Deposito',
              subtitle: 'Simpanan berjangka Bank DMB dijamin LPS',
              actionIcon: Icons.refresh_rounded,
              onAction: _fetchDepositData,
            ),

            Expanded(
              child: RefreshIndicator(
                onRefresh: _fetchDepositData,
                color: const Color(0xFF033172),
                child: _isLoading
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DmbRobotLoading(size: 64),
                            SizedBox(height: 16),
                            Text('Memuat data bilyet deposito...', style: TextStyle(color: textMuted)),
                          ],
                        ),
                      )
                    : _errorMessage != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.cloud_off_rounded, size: 48, color: textMuted),
                                  const SizedBox(height: 14),
                                  Text(
                                    _errorMessage!,
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: titleDark,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton(
                                    onPressed: _fetchDepositData,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF033172),
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    child: const Text('Coba Lagi'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : _deposits.isEmpty
                            ? EmptyStateView(
                                icon: Icons.savings_outlined,
                                title: 'Belum Ada Bilyet Deposito',
                                subtitle: 'Buka bilyet deposito berjangka dengan suku bunga kompetitif dan dijamin oleh LPS.',
                                actionLabel: 'Buka Deposito Baru',
                                onAction: () => DepositApplicationBottomSheet.show(
                                  context,
                                  onSuccess: _fetchDepositData,
                                ),
                              )
                            : ListView(
                                padding: const EdgeInsets.fromLTRB(18, 4, 18, 96),
                                children: [
                                  _buildSummaryBanner(totalDana, countAktif),
                                  const SizedBox(height: 16),

                                  if (countLainnya > 0) ...[
                                    _buildFilterTabs(_deposits.length, countAktif, countLainnya),
                                    const SizedBox(height: 14),
                                  ],

                                  ...filteredList.map((item) => _buildDepositCard(item)),

                                  const SizedBox(height: 6),
                                  Text(
                                    'Simpanan dijamin LPS sesuai ketentuan yang berlaku.',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: textMuted,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
              ),
            ),
            if (!_isLoading && _errorMessage == null && _deposits.isNotEmpty)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: () => DepositApplicationBottomSheet.show(
                        context,
                        onSuccess: _fetchDepositData,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF033172),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: Text(
                        'Buka Deposito',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryBanner(Money? totalDana, int activeCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
      decoration: BoxDecoration(
        color: const Color(0xFF033172),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF033172).withOpacity(0.20),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total deposito',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white.withOpacity(0.80),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            CurrencyFormatter.formatRupiah(totalDana),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 27,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$activeCount deposito aktif',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white.withOpacity(0.80),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTabs(int all, int aktif, int lainnya) {
    return Row(
      children: [
        _buildFilterChip(0, 'Semua ($all)'),
        const SizedBox(width: 8),
        _buildFilterChip(1, 'Aktif ($aktif)'),
        const SizedBox(width: 8),
        _buildFilterChip(2, 'Lainnya ($lainnya)'),
      ],
    );
  }

  Widget _buildFilterChip(int index, String label) {
    final isSelected = _selectedFilterIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedFilterIndex = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8.5, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF033172) : Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isSelected ? Colors.white : titleDark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDepositCard(Map<String, dynamic> item) {
    final prodName = item['nama_produk']?.toString() ?? '-';
    final nominal = Money.tryParse(item['nominal']);
    final jatuhTempo = item['tanggal_jatuh_tempo']?.toString() ?? '-';
    final statusKet = item['status_rekening_keterangan']?.toString() ?? '';
    final isAktif = statusKet.toLowerCase() == 'aktif';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () async {
            final res = await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DepositDetailScreen(initialItem: item),
              ),
            );
            if (res == true && mounted) {
              _fetchDepositData();
            }
          },
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isAktif ? const Color(0xFFDDF7EC) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    color: isAktif ? const Color(0xFF0F9D76) : textMuted,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prodName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: titleDark,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Jatuh tempo $jatuhTempo',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  CurrencyFormatter.formatRupiah(nominal),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: titleDark,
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
