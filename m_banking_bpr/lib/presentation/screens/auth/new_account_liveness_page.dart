import 'package:flutter/material.dart';

import 'activation_flow_data.dart';
import 'new_account_flow_data.dart';
import 'new_account_schedule_page.dart';
import 'widgets/liveness_selfie_step.dart';

/// Page 6 of 7: Selfie Liveness Wajah.
class NewAccountLivenessPage extends StatelessWidget {
  const NewAccountLivenessPage({super.key, required this.flow});
  final NewAccountFlowData flow;

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 6,
      totalSteps: 7,
      heroIcon: Icons.face_retouching_natural_rounded,
      title: 'Verifikasi wajah Anda',
      subtitle: 'Pastikan pencahayaan terang dan wajah terlihat jelas di dalam bingkai.',
      body: LivenessSelfieStep(
        isLoading: false,
        onCompleted: (selfieBase64, livenessPassed, prompt) {
          flow.selfieBase64 = selfieBase64;
          flow.livenessPassed = livenessPassed;
          flow.livenessPrompt = prompt;
          Navigator.of(context).push(buildWondrPageRoute(NewAccountSchedulePage(flow: flow)));
        },
      ),
      bottomAction: const SizedBox.shrink(),
    );
  }
}
