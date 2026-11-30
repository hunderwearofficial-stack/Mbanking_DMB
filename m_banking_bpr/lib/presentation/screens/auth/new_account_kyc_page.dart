import 'package:flutter/material.dart';

import '../../widgets/auth_ui_kit.dart';
import 'activation_flow_data.dart';
import 'new_account_flow_data.dart';
import 'new_account_liveness_page.dart';

/// Page 5 of 7: Informasi Pekerjaan & Sumber Dana (APU-PPT OJK).
class NewAccountKycPage extends StatefulWidget {
  const NewAccountKycPage({super.key, required this.flow});
  final NewAccountFlowData flow;

  @override
  State<NewAccountKycPage> createState() => _NewAccountKycPageState();
}

class _NewAccountKycPageState extends State<NewAccountKycPage> {
  static const _jobs = [
    'Karyawan Swasta',
    'Wiraswasta',
    'ASN / BUMN',
    'Pelajar / Mahasiswa',
    'Ibu Rumah Tangga',
    'Lainnya',
  ];
  static const _incomes = [
    '< Rp 3 Juta / bln',
    'Rp 3 - 5 Juta / bln',
    'Rp 5 - 10 Juta / bln',
    '> Rp 10 Juta / bln',
  ];
  static const _sources = [
    'Gaji / Penghasilan',
    'Hasil Usaha',
    'Orang Tua / Keluarga',
    'Investasi',
  ];
  static const _purposes = [
    'Tabungan & Transaksi Harian',
    'Dana Pendidikan / Masa Depan',
    'Usaha / Bisnis',
  ];

  void _next() {
    Navigator.of(context).push(buildWondrPageRoute(NewAccountLivenessPage(flow: widget.flow)));
  }

  Widget _dropdownField(
    String label,
    String value,
    List<String> items,
    ValueChanged<String> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: value,
          isExpanded: true,
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 14))))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 5,
      totalSteps: 7,
      heroIcon: Icons.work_outline_rounded,
      title: 'Pekerjaan & sumber dana',
      subtitle: 'Diperlukan sesuai ketentuan APU-PPT OJK sebelum pembukaan rekening di cabang.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dropdownField('Pekerjaan', widget.flow.kycJob, _jobs, (v) => setState(() => widget.flow.kycJob = v)),
          const SizedBox(height: 14),
          _dropdownField(
            'Penghasilan per Bulan',
            widget.flow.kycIncome,
            _incomes,
            (v) => setState(() => widget.flow.kycIncome = v),
          ),
          const SizedBox(height: 14),
          _dropdownField(
            'Sumber Dana',
            widget.flow.kycSource,
            _sources,
            (v) => setState(() => widget.flow.kycSource = v),
          ),
          const SizedBox(height: 14),
          _dropdownField(
            'Tujuan Pembukaan Rekening',
            widget.flow.kycPurpose,
            _purposes,
            (v) => setState(() => widget.flow.kycPurpose = v),
          ),
        ],
      ),
      bottomAction: AuthGradientButton(
        label: 'Lanjut Verifikasi Wajah',
        onPressed: _next,
      ),
    );
  }
}
