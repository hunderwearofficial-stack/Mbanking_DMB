import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../widgets/app_validation_feedback.dart';
import 'activation_flow_data.dart';
import 'activation_password_page.dart';
import 'activation_reactivate_password_page.dart';
import 'widgets/liveness_selfie_step.dart';

/// Page 5 of 7: Selfie Liveness Wajah.
class ActivationLivenessPage extends StatefulWidget {
  const ActivationLivenessPage({super.key, required this.flow});
  final ActivationFlowData flow;

  @override
  State<ActivationLivenessPage> createState() => _ActivationLivenessPageState();
}

class _ActivationLivenessPageState extends State<ActivationLivenessPage> {
  bool _isLoading = false;

  Future<void> _submitEkyc(String selfieBase64, bool livenessPassed, String prompt) async {
    setState(() => _isLoading = true);
    try {
      await context.read<AuthCubit>().authRepository.submitActivationEKYC(
            sessionId: widget.flow.sessionId,
            nikOcr: widget.flow.nikOcr,
            ocrName: widget.flow.ocrName,
            livenessPassed: livenessPassed,
            livenessPrompt: prompt,
            ktpImageBase64: widget.flow.ktpBase64,
            selfieImageBase64: selfieBase64,
          );
      if (!mounted) return;
      setState(() => _isLoading = false);
      final nextPage = widget.flow.isReactivation
          ? ActivationReactivatePasswordPage(flow: widget.flow)
          : ActivationPasswordPage(flow: widget.flow);
      Navigator.of(context).push(buildWondrPageRoute(nextPage));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Verifikasi Wajah');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Gagal mengirim verifikasi e-KTP & wajah.'),
        title: 'Verifikasi Wajah',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 5,
      totalSteps: 7,
      heroIcon: Icons.face_retouching_natural_rounded,
      title: 'Verifikasi wajah Anda',
      subtitle: 'Pastikan pencahayaan terang dan wajah terlihat jelas di dalam bingkai.',
      body: LivenessSelfieStep(
        isLoading: _isLoading,
        onCompleted: _submitEkyc,
      ),
      bottomAction: const SizedBox.shrink(),
    );
  }
}
