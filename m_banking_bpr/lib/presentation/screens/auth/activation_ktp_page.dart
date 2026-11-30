import 'package:flutter/material.dart';

import 'activation_flow_data.dart';
import 'activation_liveness_page.dart';
import 'widgets/ktp_scan_step.dart';

/// Page 4 of 7: Scan e-KTP.
class ActivationKtpPage extends StatelessWidget {
  const ActivationKtpPage({super.key, required this.flow});
  final ActivationFlowData flow;

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 4,
      totalSteps: 7,
      heroIcon: Icons.credit_card_rounded,
      title: 'Siapkan e-KTP asli Anda',
      subtitle: 'Foto e-KTP digunakan untuk verifikasi identitas & mencegah penyalahgunaan akun.',
      body: KtpScanStep(
        initialName: flow.fullName,
        isLoading: false,
        onCompleted: (ktpBase64, nikOcr, ocrName) {
          flow.ktpBase64 = ktpBase64;
          flow.nikOcr = nikOcr;
          flow.ocrName = ocrName;
          Navigator.of(context).push(buildWondrPageRoute(ActivationLivenessPage(flow: flow)));
        },
      ),
      bottomAction: const SizedBox.shrink(),
    );
  }
}
