import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/content/app_content.dart';
import '../../../core/network/api_exception.dart';
import '../../blocs/auth/auth_cubit.dart';
import '../../widgets/app_validation_feedback.dart';
import '../../widgets/auth_ui_kit.dart';
import 'activation_flow_data.dart';
import 'new_account_flow_data.dart';

/// Page 7 of 7: Jadwalkan Kunjungan Kantor & Konfirmasi Booking.
class NewAccountSchedulePage extends StatefulWidget {
  const NewAccountSchedulePage({super.key, required this.flow});
  final NewAccountFlowData flow;

  @override
  State<NewAccountSchedulePage> createState() => _NewAccountSchedulePageState();
}

class _NewAccountSchedulePageState extends State<NewAccountSchedulePage> {
  static const _slots = ['Pagi (08:30 - 11:30 WIB)', 'Siang (13:00 - 15:00 WIB)'];
  late final List<({String name, String address})> _branches;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadBranches();
  }

  void _loadBranches() {
    final parsed = AppContent.text('company.branches')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .map((line) {
          final sepIdx = line.indexOf('|');
          if (sepIdx > 0) {
            return (
              name: line.substring(0, sepIdx).trim(),
              address: line.substring(sepIdx + 1).trim(),
            );
          }
          return (name: line, address: '');
        })
        .toList();
    _branches = parsed.isNotEmpty
        ? parsed
        : [(name: 'Kantor Pusat Bank DMB', address: 'Kantor Pusat Layanan Nasabah')];
    if (widget.flow.selectedBranch.isEmpty) {
      widget.flow.selectedBranch = _branches.first.name;
    }
  }

  Future<void> _submitBooking() async {
    if (widget.flow.selectedProduct == null || widget.flow.selectedBranch.isEmpty) return;
    final visitDateStr = DateFormat('yyyy-MM-dd').format(widget.flow.visitDate);

    setState(() => _isLoading = true);
    try {
      final res = await context.read<AuthCubit>().authRepository.submitNewAccountOnboarding(
            sessionId: widget.flow.sessionId,
            productCode: widget.flow.productCode,
            productName: widget.flow.productName,
            email: widget.flow.email,
            nikOcr: widget.flow.nikOcr,
            ocrName: widget.flow.ocrName,
            kycJob: widget.flow.kycJob,
            kycIncome: widget.flow.kycIncome,
            kycSource: widget.flow.kycSource,
            kycPurpose: widget.flow.kycPurpose,
            branchName: widget.flow.selectedBranch,
            visitDate: visitDateStr,
            visitSlot: widget.flow.visitSlot,
            livenessPassed: widget.flow.livenessPassed,
            livenessPrompt: widget.flow.livenessPrompt,
            ktpImageBase64: widget.flow.ktpBase64,
            selfieImageBase64: widget.flow.selfieBase64,
          );
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showBookingConfirmation(res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(context, ApiException.humanize(e), title: 'Jadwal Kunjungan');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.showError(
        context,
        ApiException.humanize(e, fallback: 'Gagal menjadwalkan pembukaan rekening.'),
        title: 'Jadwal Kunjungan',
      );
    }
  }

  void _showBookingConfirmation(Map<String, dynamic> res) {
    final bookingCode = (res['booking_code'] ?? '-').toString();
    final branch = (res['branch_name'] ?? widget.flow.selectedBranch).toString();
    final visitDate =
        (res['visit_date'] ?? DateFormat('yyyy-MM-dd').format(widget.flow.visitDate)).toString();
    final slot = (res['visit_slot'] ?? widget.flow.visitSlot).toString();
    final prodName = (res['product_name'] ?? widget.flow.productName).toString();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 92,
                height: 92,
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [Color(0xFF57DDD3), AuthUiTokens.royalBlue]),
                ),
                child: ClipOval(
                  child: Image.asset('assets/images/dmb_mascot_ekyc.jpg', fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Kunjungan Terjadwal!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AuthUiTokens.titleDark),
              ),
              const SizedBox(height: 6),
              const Text(
                'Pembukaan rekening akan diproses petugas saat Anda datang membawa e-KTP asli.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.4),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AuthUiTokens.softBlueBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AuthUiTokens.softBlueBorder),
                ),
                child: Column(
                  children: [
                    const Text(
                      'KODE BOOKING',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      bookingCode,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: AuthUiTokens.deepCobalt,
                        letterSpacing: 1,
                      ),
                    ),
                    const Divider(height: 18),
                    _infoRow('Produk', prodName),
                    _infoRow('Kantor', branch),
                    _infoRow('Tanggal', visitDate),
                    _infoRow('Sesi', slot),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              AuthGradientButton(
                label: 'Selesai',
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
            Flexible(
              child: Text(
                v,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return WondrStepScaffold(
      step: 7,
      totalSteps: 7,
      heroIcon: Icons.event_available_rounded,
      title: 'Jadwalkan kunjungan kantor',
      subtitle: 'Nomor rekening akan dibuka resmi oleh petugas Bank DMB saat Anda datang membawa e-KTP asli.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Pilih Kantor Pusat / Cabang',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
          ),
          const SizedBox(height: 8),
          ..._branches.map((b) {
            final selected = b.name == widget.flow.selectedBranch;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => setState(() => widget.flow.selectedBranch = b.name),
                borderRadius: BorderRadius.circular(18),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: selected ? AuthUiTokens.softBlueBg : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: selected ? AuthUiTokens.royalBlue : const Color(0xFFE2E8F0),
                      width: selected ? 1.8 : 1.2,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_city_rounded, color: AuthUiTokens.deepCobalt, size: 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.name,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AuthUiTokens.titleDark,
                              ),
                            ),
                            if (b.address.isNotEmpty)
                              Text(
                                b.address,
                                style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                          ],
                        ),
                      ),
                      Icon(
                        selected ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: selected ? AuthUiTokens.royalBlue : const Color(0xFFCBD5E1),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          const Text(
            'Tanggal Kunjungan',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: widget.flow.visitDate,
                firstDate: DateTime.now().add(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 30)),
              );
              if (picked != null && mounted) {
                setState(() => widget.flow.visitDate = picked);
              }
            },
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    DateFormat('EEEE, dd MMM yyyy', 'id_ID').format(widget.flow.visitDate),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
                  ),
                  const Icon(Icons.calendar_today_rounded, size: 18, color: AuthUiTokens.deepCobalt),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Sesi Kunjungan',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AuthUiTokens.titleDark),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: widget.flow.visitSlot,
            isExpanded: true,
            items: _slots
                .map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 14))))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => widget.flow.visitSlot = v);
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
      ),
      bottomAction: AuthGradientButton(
        label: _isLoading ? 'Menjadwalkan...' : 'Buat Jadwal Kunjungan',
        isLoading: _isLoading,
        onPressed: _isLoading ? null : _submitBooking,
      ),
    );
  }
}
