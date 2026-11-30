import 'package:flutter/material.dart';

import 'activation_flow_data.dart';
import 'new_account_flow_data.dart';
import 'new_account_kyc_page.dart';
import 'widgets/ktp_scan_step.dart';

/// Page 4 of 7: Scan e-KTP Cepat.
class NewAccountKtpPage extends StatelessWidget {
  const NewAccountKtpPage({super.key, required this.flow});
  final NewAccountFlowData flow;

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 4,
      totalSteps: 7,
      heroIcon: Icons.credit_card_rounded,
      title: 'Siapkan e-KTP asli Anda',
      subtitle: 'Foto e-KTP digunakan untuk verifikasi identitas pembukaan rekening baru.',
      body: KtpScanStep(
        initialName: flow.ocrName,
        isLoading: false,
        onCompleted: (ktpBase64, nikOcr, ocrName) {
          flow.ktpBase64 = ktpBase64;
          flow.nikOcr = nikOcr;
          flow.ocrName = ocrName;
          Navigator.of(context).push(buildWondrPageRoute(NewAccountKycPage(flow: flow)));
        },
      ),
      bottomAction: const SizedBox.shrink(),
    );
  }
}
