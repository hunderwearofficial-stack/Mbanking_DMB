import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../widgets/auth_ui_kit.dart';
import 'camera_preview_box.dart';

/// Guided e-KTP camera capture + on-device ML Kit OCR auto-fill step.
class KtpScanStep extends StatefulWidget {
  const KtpScanStep({
    super.key,
    required this.initialName,
    required this.isLoading,
    required this.onCompleted,
  });

  final String initialName;
  final bool isLoading;
  final void Function(String ktpBase64, String nikOcr, String ocrName) onCompleted;

  @override
  State<KtpScanStep> createState() => _KtpScanStepState();
}

class _KtpScanStepState extends State<KtpScanStep> with SingleTickerProviderStateMixin {
  CameraController? _controller;
  bool _cameraReady = false;
  String? _cameraError;
  bool _capturing = false;

  String? _capturedPath;
  String? _ktpBase64;
  late final TextEditingController _nikController;
  late final TextEditingController _nameController;
  late final AnimationController _scanLineCtrl;
  final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

  @override
  void initState() {
    super.initState();
    _nikController = TextEditingController();
    _nameController = TextEditingController(text: widget.initialName);
    _scanLineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat(reverse: true);
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _cameraError = 'Kamera tidak tersedia pada perangkat ini.');
        return;
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final ctrl = CameraController(back, ResolutionPreset.medium, enableAudio: false);
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _cameraReady = true;
        _cameraError = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cameraError = 'Izin kamera diperlukan untuk memindai e-KTP.');
      }
    }
  }

  @override
  void dispose() {
    _scanLineCtrl.dispose();
    _controller?.dispose();
    _textRecognizer.close();
    _nikController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _captureAndRecognize() async {
    if (_controller == null || !_controller!.value.isInitialized || _capturing) return;
    setState(() => _capturing = true);
    try {
      final file = await _controller!.takePicture();
      final bytes = await File(file.path).readAsBytes();
      final b64 = 'data:image/jpeg;base64,${base64Encode(bytes)}';

      String detectedNik = '';
      String detectedName = widget.initialName;
      try {
        final input = InputImage.fromFilePath(file.path);
        final recognized = await _textRecognizer.processImage(input);
        final nikMatch = RegExp(r'\b\d{16}\b').firstMatch(recognized.text.replaceAll(' ', ''));
        if (nikMatch != null) {
          detectedNik = nikMatch.group(0) ?? '';
        }
        final lines = recognized.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        for (int i = 0; i < lines.length; i++) {
          final upper = lines[i].toUpperCase();
          if (upper.contains('NAMA')) {
            final afterColon = lines[i].split(':').last.trim();
            if (afterColon.length >= 3 && !afterColon.toUpperCase().contains('NAMA')) {
              detectedName = afterColon;
              break;
            } else if (i + 1 < lines.length && lines[i + 1].length >= 3) {
              detectedName = lines[i + 1];
              break;
            }
          }
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _capturedPath = file.path;
        _ktpBase64 = b64;
        if (detectedNik.isNotEmpty) _nikController.text = detectedNik;
        if (detectedName.isNotEmpty) _nameController.text = detectedName;
        _capturing = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _capturing = false;
          _cameraError = 'Gagal mengambil foto e-KTP. Silakan coba lagi.';
        });
      }
    }
  }

  void _retake() {
    setState(() {
      _capturedPath = null;
      _ktpBase64 = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = _ktpBase64 != null && _capturedPath != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Viewfinder / Captured Preview (ID-1 KTP aspect ratio 1.586:1)
        AspectRatio(
          aspectRatio: 1.586,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              color: const Color(0xFF0F172A),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasPhoto)
                    Image.file(File(_capturedPath!), fit: BoxFit.cover)
                  else if (_cameraReady && _controller != null)
                    AspectPreservingCameraPreview(controller: _controller!)
                  else
                    Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _cameraError != null ? Icons.videocam_off_rounded : Icons.credit_card_rounded,
                            color: Colors.white70,
                            size: 36,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _cameraError ?? 'Menyiapkan kamera...',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                          if (_cameraError != null) ...[
                            const SizedBox(height: 10),
                            TextButton(
                              onPressed: _initCamera,
                              child: const Text('Coba Lagi', style: TextStyle(color: Color(0xFF57DDD3))),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // Guide Border & Animated Scan Line
                  if (!hasPhoto)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF57DDD3), width: 2),
                        ),
                        child: AnimatedBuilder(
                          animation: _scanLineCtrl,
                          builder: (_, __) => Align(
                            alignment: Alignment(0, (_scanLineCtrl.value * 2) - 1),
                            child: Container(
                              height: 2,
                              margin: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF57DDD3),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF57DDD3).withValues(alpha: 0.6),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (!hasPhoto) ...[
          AuthGradientButton(
            label: _capturing ? 'Memproses Foto...' : 'Ambil Foto e-KTP',
            isLoading: _capturing,
            onPressed: _cameraReady && !_capturing ? _captureAndRecognize : null,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AuthUiTokens.softBlueBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AuthUiTokens.softBlueBorder),
            ),
            child: const Row(
              children: [
                Icon(Icons.shield_outlined, size: 18, color: AuthUiTokens.deepCobalt),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Foto e-KTP dienkripsi sementara untuk verifikasi petugas Bank DMB dan otomatis terhapus permanen setelah ditinjau.',
                    style: TextStyle(fontSize: 11.5, color: AuthUiTokens.titleDark, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AuthUiTokens.inputBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Hasil Scan e-KTP',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AuthUiTokens.deepCobalt),
                    ),
                    TextButton.icon(
                      onPressed: _retake,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Foto Ulang', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text('NIK (16 Digit)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                TextField(
                  controller: _nikController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(16)],
                  decoration: InputDecoration(
                    hintText: 'Masukkan 16 digit NIK sesuai e-KTP',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                const Text('Nama Sesuai e-KTP', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: 'Nama lengkap sesuai e-KTP',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AuthGradientButton(
            label: 'Lanjut Verifikasi Wajah',
            isLoading: widget.isLoading,
            onPressed: widget.isLoading
                ? null
                : () {
                    final nik = _nikController.text.trim();
                    final name = _nameController.text.trim();
                    if (nik.length != 16) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Pastikan NIK e-KTP terdiri dari 16 digit angka.')),
                      );
                      return;
                    }
                    if (name.length < 3) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Nama sesuai e-KTP wajib diisi.')),
                      );
                      return;
                    }
                    widget.onCompleted(_ktpBase64!, nik, name);
                  },
          ),
        ],
      ],
    );
  }
}
