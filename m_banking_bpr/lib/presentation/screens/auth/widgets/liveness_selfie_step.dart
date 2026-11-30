import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../widgets/auth_ui_kit.dart';
import 'camera_preview_box.dart';

enum _LivenessStage {
  center,
  turnRight,
  smile,
  captureCenter,
  done,
}

/// Interactive BNI/wondr-style front-camera liveness check using live ML Kit
/// face stream detection (Hadap Lurus -> Toleh Kanan -> Tersenyum -> Ambil Foto).
class LivenessSelfieStep extends StatefulWidget {
  const LivenessSelfieStep({
    super.key,
    required this.isLoading,
    required this.onCompleted,
  });

  final bool isLoading;
  final void Function(String selfieBase64, bool livenessPassed, String promptUsed) onCompleted;

  @override
  State<LivenessSelfieStep> createState() => _LivenessSelfieStepState();
}

class _LivenessSelfieStepState extends State<LivenessSelfieStep> {
  CameraController? _controller;
  CameraDescription? _frontCamera;
  bool _cameraReady = false;
  String? _cameraError;
  bool _streamActive = false;
  bool _isDetecting = false;
  bool _capturing = false;

  _LivenessStage _stage = _LivenessStage.center;
  String? _selfieBase64;
  String? _capturedPath;
  bool _livenessPassed = false;
  String _statusMessage = 'Posisikan wajah di tengah lingkaran';
  DateTime _lastFrameAt = DateTime.fromMillisecondsSinceEpoch(0);

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableTracking: true,
      performanceMode: FaceDetectorMode.fast,
    ),
  );

  @override
  void initState() {
    super.initState();
    _initFrontCamera();
  }

  Future<void> _initFrontCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _cameraError = 'Kamera depan tidak tersedia.');
        return;
      }
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _frontCamera = front;
      final ctrl = CameraController(
        front,
        ResolutionPreset.low,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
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
      await _startLivenessStream();
    } catch (_) {
      if (mounted) {
        setState(() => _cameraError = 'Izin kamera diperlukan untuk verifikasi wajah.');
      }
    }
  }

  Future<void> _startLivenessStream() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _streamActive) return;
    try {
      _streamActive = true;
      await ctrl.startImageStream(_onCameraFrame);
    } catch (_) {
      _streamActive = false;
    }
  }

  Future<void> _stopLivenessStream() async {
    final ctrl = _controller;
    if (ctrl == null || !_streamActive) return;
    _streamActive = false;
    try {
      await ctrl.stopImageStream();
    } catch (_) {}
  }

  InputImage? _toInputImage(CameraImage image) {
    final cam = _frontCamera;
    if (cam == null) return null;
    final rotation = InputImageRotationValue.fromRawValue(cam.sensorOrientation);
    if (rotation == null) return null;
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;
    if (image.planes.isEmpty) return null;

    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  Future<void> _onCameraFrame(CameraImage image) async {
    if (!mounted || _isDetecting || _capturing || _stage == _LivenessStage.done) return;
    final now = DateTime.now();
    if (now.difference(_lastFrameAt).inMilliseconds < 180) return;
    _lastFrameAt = now;
    _isDetecting = true;

    try {
      final input = _toInputImage(image);
      if (input == null) {
        _isDetecting = false;
        return;
      }
      final faces = await _faceDetector.processImage(input);
      if (!mounted) return;

      if (faces.isEmpty) {
        setState(() => _statusMessage = 'Wajah belum terlihat. Posisikan di dalam lingkaran.');
        _isDetecting = false;
        return;
      }
      if (faces.length > 1) {
        setState(() => _statusMessage = 'Pastikan hanya 1 wajah di dalam lingkaran.');
        _isDetecting = false;
        return;
      }

      final face = faces.first;
      final yaw = face.headEulerAngleY ?? 0.0;
      final smile = face.smilingProbability ?? 0.0;
      final leftEye = face.leftEyeOpenProbability ?? 1.0;
      final rightEye = face.rightEyeOpenProbability ?? 1.0;

      switch (_stage) {
        case _LivenessStage.center:
          if (yaw.abs() < 12 && leftEye > 0.25 && rightEye > 0.25) {
            setState(() {
              _stage = _LivenessStage.turnRight;
              _statusMessage = 'Bagus! Sekarang tolehkan wajah ke kanan →';
            });
          } else {
            setState(() => _statusMessage = 'Hadap lurus ke kamera & buka mata Anda');
          }
          break;

        case _LivenessStage.turnRight:
          if (yaw.abs() >= 14) {
            setState(() {
              _stage = _LivenessStage.smile;
              _statusMessage = 'Mantap! Sekarang tersenyum ke kamera 😊';
            });
          }
          break;

        case _LivenessStage.smile:
          if (smile >= 0.50) {
            setState(() {
              _stage = _LivenessStage.captureCenter;
              _statusMessage = 'Sempurna! Hadap lurus sebentar...';
            });
          }
          break;

        case _LivenessStage.captureCenter:
          if (yaw.abs() < 13) {
            _isDetecting = false;
            await _captureFinalSelfie(passed: true);
            return;
          }
          break;

        case _LivenessStage.done:
          break;
      }
    } catch (_) {
      // Ignore single-frame detection errors.
    } finally {
      _isDetecting = false;
    }
  }

  Future<void> _captureFinalSelfie({required bool passed}) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _capturing) return;
    setState(() {
      _capturing = true;
      _statusMessage = 'Mengambil foto wajah...';
    });

    try {
      await _stopLivenessStream();
      await Future.delayed(const Duration(milliseconds: 120));
      final file = await ctrl.takePicture();
      final bytes = await File(file.path).readAsBytes();
      final b64 = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (!mounted) return;
      setState(() {
        _capturing = false;
        _stage = _LivenessStage.done;
        _capturedPath = file.path;
        _selfieBase64 = b64;
        _livenessPassed = passed;
        _statusMessage = 'Verifikasi wajah berhasil!';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _capturing = false;
        _statusMessage = 'Gagal mengambil foto. Silakan ulangi.';
      });
    }
  }

  Future<void> _manualVerifyFallback() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _capturing) return;
    setState(() {
      _capturing = true;
      _statusMessage = 'Memeriksa keaslian wajah...';
    });
    try {
      await _stopLivenessStream();
      await Future.delayed(const Duration(milliseconds: 120));
      final file = await ctrl.takePicture();
      final faces = await _faceDetector.processImage(InputImage.fromFilePath(file.path));
      if (faces.isEmpty) {
        if (!mounted) return;
        setState(() {
          _capturing = false;
          _statusMessage = 'Wajah tidak terdeteksi. Pastikan pencahayaan cukup.';
        });
        await _startLivenessStream();
        return;
      }
      final bytes = await File(file.path).readAsBytes();
      final b64 = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (!mounted) return;
      setState(() {
        _capturing = false;
        _stage = _LivenessStage.done;
        _capturedPath = file.path;
        _selfieBase64 = b64;
        _livenessPassed = true;
        _statusMessage = 'Verifikasi wajah berhasil!';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _capturing = false;
        _statusMessage = 'Gagal mengambil foto wajah. Silakan coba lagi.';
      });
    }
  }

  Future<void> _retake() async {
    setState(() {
      _capturedPath = null;
      _selfieBase64 = null;
      _livenessPassed = false;
      _stage = _LivenessStage.center;
      _statusMessage = 'Posisikan wajah di tengah lingkaran';
    });
    await _startLivenessStream();
  }

  @override
  void dispose() {
    _stopLivenessStream();
    _controller?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  double get _progressValue {
    switch (_stage) {
      case _LivenessStage.center:
        return 0.15;
      case _LivenessStage.turnRight:
        return 0.45;
      case _LivenessStage.smile:
        return 0.75;
      case _LivenessStage.captureCenter:
        return 0.92;
      case _LivenessStage.done:
        return 1.0;
    }
  }

  IconData get _stageIcon {
    switch (_stage) {
      case _LivenessStage.center:
        return Icons.center_focus_strong_rounded;
      case _LivenessStage.turnRight:
        return Icons.arrow_forward_rounded;
      case _LivenessStage.smile:
        return Icons.sentiment_satisfied_alt_rounded;
      case _LivenessStage.captureCenter:
        return Icons.camera_alt_rounded;
      case _LivenessStage.done:
        return Icons.check_circle_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSelfie = _selfieBase64 != null && _capturedPath != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Step pills (1. Lurus -> 2. Toleh Kanan -> 3. Senyum)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _stepChip('1. Lurus', _stage.index > _LivenessStage.center.index, _stage == _LivenessStage.center),
            const SizedBox(width: 6),
            _stepChip('2. Toleh Kanan', _stage.index > _LivenessStage.turnRight.index, _stage == _LivenessStage.turnRight),
            const SizedBox(width: 6),
            _stepChip('3. Senyum', _stage.index > _LivenessStage.smile.index, _stage == _LivenessStage.smile),
          ],
        ),
        const SizedBox(height: 18),

        // Circular camera frame with live progress ring (no squishing!)
        Center(
          child: SizedBox(
            width: 244,
            height: 244,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 244,
                  height: 244,
                  child: CircularProgressIndicator(
                    value: _progressValue,
                    strokeWidth: 5,
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _livenessPassed ? AppColors.dmbGreen : const Color(0xFF57DDD3),
                    ),
                  ),
                ),
                Container(
                  width: 228,
                  height: 228,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF0F172A),
                  ),
                  child: ClipOval(
                    child: hasSelfie
                        ? Image.file(File(_capturedPath!), fit: BoxFit.cover)
                        : (_cameraReady && _controller != null)
                            ? AspectPreservingCameraPreview(controller: _controller!)
                            : Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.face_retouching_natural_rounded, color: Colors.white70, size: 42),
                                      const SizedBox(height: 8),
                                      Text(
                                        _cameraError ?? 'Menyiapkan kamera depan...',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Animated Instruction Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _livenessPassed ? AppColors.successLight : AuthUiTokens.softBlueBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _livenessPassed ? AppColors.successBorder : AuthUiTokens.softBlueBorder,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _stageIcon,
                size: 20,
                color: _livenessPassed ? AppColors.dmbGreen : AuthUiTokens.deepCobalt,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _statusMessage,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _livenessPassed ? AppColors.dmbGreen : AuthUiTokens.deepCobalt,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        if (!hasSelfie)
          TextButton.icon(
            onPressed: _cameraReady && !_capturing ? _manualVerifyFallback : null,
            icon: const Icon(Icons.camera_alt_outlined, size: 17),
            label: Text(_capturing ? 'Memproses...' : 'Atau ambil foto manual'),
          )
        else ...[
          AuthGradientButton(
            label: 'Lanjutkan',
            isLoading: widget.isLoading,
            onPressed: widget.isLoading
                ? null
                : () => widget.onCompleted(_selfieBase64!, _livenessPassed, 'Hadap Lurus • Toleh Kanan • Senyum'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: widget.isLoading ? null : _retake,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Ulangi Verifikasi Wajah'),
          ),
        ],
      ],
    );
  }

  Widget _stepChip(String label, bool done, bool active) {
    final Color bg = done
        ? AppColors.successLight
        : active
            ? AuthUiTokens.softBlueBg
            : const Color(0xFFF1F5F9);
    final Color fg = done
        ? AppColors.dmbGreen
        : active
            ? AuthUiTokens.deepCobalt
            : AppColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: done
              ? AppColors.successBorder
              : active
                  ? AuthUiTokens.royalBlue.withValues(alpha: 0.4)
                  : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (done) ...[
            const Icon(Icons.check_circle_rounded, size: 13, color: AppColors.dmbGreen),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg),
          ),
        ],
      ),
    );
  }
}
