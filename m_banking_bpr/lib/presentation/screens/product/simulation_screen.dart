import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../widgets/auth_ui_kit.dart';
import '../deposit/deposit_application_bottom_sheet.dart';
import '../loan/loan_application_bottom_sheet.dart';

/// Simulasi Perhitungan Kredit & Deposito (Pak Franky #7).
class SimulationScreen extends StatefulWidget {
  const SimulationScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<SimulationScreen> createState() => _SimulationScreenState();
}

class _SimulationScreenState extends State<SimulationScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _rupiah = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  // Kredit inputs
  final _loanAmountCtrl = TextEditingController(text: '25000000');
  final _loanRateCtrl = TextEditingController(text: '12');
  int _loanTenorMonths = 12;
  bool _isAnnuity = false; // false = Flat, true = Anuitas

  // Deposito inputs
  final _depAmountCtrl = TextEditingController(text: '10000000');
  final _depRateCtrl = TextEditingController(text: '5.5');
  int _depTenorMonths = 6;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _loanAmountCtrl.dispose();
    _loanRateCtrl.dispose();
    _depAmountCtrl.dispose();
    _depRateCtrl.dispose();
    super.dispose();
  }

  double _parseNum(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      appBar: AppBar(
        backgroundColor: AppColors.primaryNavy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Simulasi Perhitungan',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF57DDD3),
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          tabs: const [
            Tab(text: 'Simulasi Kredit'),
            Tab(text: 'Simulasi Deposito'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildLoanSimulation(),
          _buildDepositSimulation(),
        ],
      ),
    );
  }

  Widget _buildLoanSimulation() {
    final principal = _parseNum(_loanAmountCtrl);
    final annualRate = _parseNum(_loanRateCtrl);
    final months = _loanTenorMonths;

    double monthlyInstallment = 0;
    double totalInterest = 0;
    double totalPayment = 0;

    if (principal > 0 && months > 0) {
      if (annualRate <= 0) {
        monthlyInstallment = principal / months;
        totalPayment = principal;
      } else if (!_isAnnuity) {
        // Flat rate
        totalInterest = principal * (annualRate / 100.0) * (months / 12.0);
        totalPayment = principal + totalInterest;
        monthlyInstallment = totalPayment / months;
      } else {
        // Annuity
        final r = (annualRate / 100.0) / 12.0;
        final factor = math.pow(1 + r, months);
        monthlyInstallment = principal * (r * factor) / (factor - 1);
        totalPayment = monthlyInstallment * months;
        totalInterest = totalPayment - principal;
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      children: [
        _inputCard(
          children: [
            _numberInput('Plafond Pinjaman (Rp)', _loanAmountCtrl, digitsOnly: true),
            const SizedBox(height: 14),
            _numberInput('Estimasi Suku Bunga (% per tahun)', _loanRateCtrl),
            const SizedBox(height: 14),
            const Text('Jangka Waktu (Tenor)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [6, 12, 18, 24, 36, 48].map((m) {
                final selected = _loanTenorMonths == m;
                return ChoiceChip(
                  label: Text('$m bln'),
                  selected: selected,
                  onSelected: (_) => setState(() => _loanTenorMonths = m),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            const Text('Skema Perhitungan Bunga', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Flat')),
                    selected: !_isAnnuity,
                    onSelected: (_) => setState(() => _isAnnuity = false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Anuitas')),
                    selected: _isAnnuity,
                    onSelected: (_) => setState(() => _isAnnuity = true),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        _resultCard(
          title: 'Estimasi Angsuran per Bulan',
          highlight: _rupiah.format(monthlyInstallment),
          rows: [
            ('Pokok Pinjaman', _rupiah.format(principal)),
            ('Total Estimasi Bunga', _rupiah.format(totalInterest)),
            ('Total Pengembalian', _rupiah.format(totalPayment)),
          ],
        ),
        const SizedBox(height: 16),
        AuthGradientButton(
          label: 'Ajukan Kredit Sekarang',
          onPressed: () => LoanApplicationBottomSheet.show(context),
        ),
      ],
    );
  }

  Widget _buildDepositSimulation() {
    final nominal = _parseNum(_depAmountCtrl);
    final annualRate = _parseNum(_depRateCtrl);
    final months = _depTenorMonths;

    final grossInterest = nominal * (annualRate / 100.0) * (months / 12.0);
    // Pajak PPh deposito 20% berlaku bila nominal > Rp 7.500.000
    final tax = nominal > 7500000 ? grossInterest * 0.20 : 0.0;
    final netInterest = grossInterest - tax;
    final maturityTotal = nominal + netInterest;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      children: [
        _inputCard(
          children: [
            _numberInput('Nominal Penempatan (Rp)', _depAmountCtrl, digitsOnly: true),
            const SizedBox(height: 14),
            _numberInput('Suku Bunga Deposito (% per tahun)', _depRateCtrl),
            const SizedBox(height: 14),
            const Text('Jangka Waktu Penempatan', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [1, 3, 6, 12].map((m) {
                final selected = _depTenorMonths == m;
                return ChoiceChip(
                  label: Text('$m bulan'),
                  selected: selected,
                  onSelected: (_) => setState(() => _depTenorMonths = m),
                );
              }).toList(),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _resultCard(
          title: 'Estimasi Bunga Bersih ($months Bulan)',
          highlight: _rupiah.format(netInterest),
          rows: [
            ('Pokok Penempatan', _rupiah.format(nominal)),
            ('Bunga Kotor', _rupiah.format(grossInterest)),
            ('Pajak PPh 20% (> Rp 7,5 Jt)', _rupiah.format(tax)),
            ('Total Saat Jatuh Tempo', _rupiah.format(maturityTotal)),
          ],
        ),
        const SizedBox(height: 16),
        AuthGradientButton(
          label: 'Ajukan Deposito Sekarang',
          onPressed: () => DepositApplicationBottomSheet.show(context),
        ),
      ],
    );
  }

  Widget _inputCard({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  Widget _numberInput(String label, TextEditingController controller, {bool digitsOnly = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: TextInputType.numberWithOptions(decimal: !digitsOnly),
          inputFormatters: digitsOnly ? [FilteringTextInputFormatter.digitsOnly] : null,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ],
    );
  }

  Widget _resultCard({
    required String title,
    required String highlight,
    required List<(String, String)> rows,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryNavy, AppColors.royalBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5)),
          const SizedBox(height: 4),
          Text(
            highlight,
            style: GoogleFonts.plusJakartaSans(
              color: const Color(0xFF57DDD3),
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          const Divider(height: 22, color: Colors.white24),
          ...rows.map(
            (r) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(r.$1, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5)),
                  Text(r.$2, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '*Simulasi bersifat estimasi. Perhitungan resmi mengikuti ketentuan Bank DMB.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11),
          ),
        ],
      ),
    );
  }
}
