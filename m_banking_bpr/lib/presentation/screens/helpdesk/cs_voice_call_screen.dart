import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_exception.dart';
import '../../blocs/auth/auth_cubit.dart';

/// Free self-hosted WebRTC In-App Voice Call screen (Nasabah <-> CS Backoffice).
class CsVoiceCallScreen extends StatefulWidget {
  const CsVoiceCallScreen({super.key});

  @override
  State<CsVoiceCallScreen> createState() => _CsVoiceCallScreenState();
}

class _CsVoiceCallScreenState extends State<CsVoiceCallScreen> {
  RTCPeerConnection? _peer;
  MediaStream? _localStream;
  String? _callId;
  int _nextCandidateIdx = 0;
  Timer? _pollTimer;
  Timer? _durationTimer;

  String _statusText = 'Menghubungkan ke CS Bank DMB...';
  bool _isConnected = false;
  bool _isEnded = false;
  bool _isMuted = false;
  bool _isSpeaker = true;
  int _elapsedSeconds = 0;
  bool _remoteDescSet = false;
  final List<RTCIceCandidate> _pendingRemoteCands = [];
  final List<RTCIceCandidate> _pendingLocalCands = [];

  @override
  void initState() {
    super.initState();
    _startCall();
  }

  Future<void> _startCall() async {
    try {
      final authRepo = context.read<AuthCubit>().authRepository;

      try {
        _localStream = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isEnded = true;
          _statusText = 'Izin mikrofon ditolak atau perangkat audio tidak tersedia.';
        });
        return;
      }

      try {
        await Helper.setSpeakerphoneOn(_isSpeaker);
      } catch (_) {}

      // ICE servers come only from the bank's server configuration (STUN_URLS / TURN_*),
      // no third-party server is hard-coded in the app (audit SEC-13).
      List<Map<String, dynamic>> iceServers = <Map<String, dynamic>>[];
      try {
        final iceRes = await authRepo.apiClient.get('/api/v1/cs/call/ice-servers');
        if (iceRes is Map<String, dynamic> && iceRes['ice_servers'] is List) {
          final parsed = (iceRes['ice_servers'] as List)
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
          if (parsed.isNotEmpty) iceServers = parsed;
        }
      } catch (_) {}

      final peer = await createPeerConnection({'iceServers': iceServers});
      _peer = peer;

      for (final track in _localStream!.getTracks()) {
        await peer.addTrack(track, _localStream!);
      }

      peer.onIceCandidate = (RTCIceCandidate cand) async {
        if (cand.candidate == null) return;
        final callId = _callId;
        if (callId == null) {
          _pendingLocalCands.add(cand);
          return;
        }
        await _sendLocalCandidate(authRepo, callId, cand);
      };

      peer.onConnectionState = (RTCPeerConnectionState state) {
        if (!mounted) return;
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          Helper.setSpeakerphoneOn(_isSpeaker).catchError((_) {});
          setState(() {
            _isConnected = true;
            _statusText = 'Terhubung dengan Customer Service';
          });
          _startDurationTimer();
        } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          _endCall(notifyServer: true);
        }
      };

      final offer = await peer.createOffer({'offerToReceiveAudio': true});
      await peer.setLocalDescription(offer);

      final res = await authRepo.apiClient.post(
        '/api/v1/cs/call/start',
        // The caller identity comes from the session on the server (audit SEC-02).
        data: {
          'offer': {'type': offer.type, 'sdp': offer.sdp},
        },
      );

      if (!mounted) return;
      final data = res is Map<String, dynamic> ? res : <String, dynamic>{};
      final callId = (data['call_id'] ?? '').toString();
      if (callId.isEmpty) {
        setState(() {
          _isEnded = true;
          _statusText = 'Gagal memulai panggilan ke server CS.';
        });
        return;
      }

      _callId = callId;
      if (_pendingLocalCands.isNotEmpty) {
        final queued = List<RTCIceCandidate>.from(_pendingLocalCands);
        _pendingLocalCands.clear();
        for (final cand in queued) {
          unawaited(_sendLocalCandidate(authRepo, callId, cand));
        }
      }
      final qPos = (data['queue_position'] as num?)?.toInt() ?? 1;
      setState(() => _statusText = _ringingStatusText(qPos));
      _pollTimer = Timer.periodic(const Duration(milliseconds: 900), (_) => _pollServer());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isEnded = true;
        _statusText = ApiException.humanize(
          e,
          fallback: 'Gagal terhubung ke server panggilan CS. Pastikan server sudah diperbarui & koneksi stabil.',
        );
      });
    }
  }

  Future<void> _sendLocalCandidate(dynamic authRepo, String callId, RTCIceCandidate cand) async {
    try {
      await authRepo.apiClient.post(
        '/api/v1/cs/call/$callId/candidate',
        data: {
          'candidate': cand.candidate,
          'sdpMid': cand.sdpMid ?? '',
          'sdpMLineIndex': cand.sdpMLineIndex ?? 0,
        },
      );
    } catch (_) {}
  }

  Future<void> _pollServer() async {
    final callId = _callId;
    final peer = _peer;
    if (callId == null || peer == null || _isEnded) return;
    try {
      final api = context.read<AuthCubit>().authRepository.apiClient;
      final res = await api.get('/api/v1/cs/call/$callId/poll?since=$_nextCandidateIdx');
      if (!mounted || res is! Map<String, dynamic>) return;

      final status = (res['status'] ?? '').toString();
      if (status == 'ENDED') {
        await _endCall(notifyServer: false, message: 'Panggilan diakhiri.');
        return;
      }
      if (status == 'RINGING' && !_isConnected) {
        final qPos = (res['queue_position'] as num?)?.toInt() ?? 1;
        final nextText = _ringingStatusText(qPos);
        if (nextText != _statusText && mounted) {
          setState(() => _statusText = nextText);
        }
      }

      if (!_remoteDescSet && res['answer'] is Map<String, dynamic>) {
        final ans = res['answer'] as Map<String, dynamic>;
        final sdp = (ans['sdp'] ?? '').toString();
        final type = (ans['type'] ?? 'answer').toString();
        if (sdp.isNotEmpty) {
          await peer.setRemoteDescription(RTCSessionDescription(sdp, type));
          _remoteDescSet = true;
          for (final c in _pendingRemoteCands) {
            await peer.addCandidate(c);
          }
          _pendingRemoteCands.clear();
          if (mounted && !_isConnected) {
            setState(() {
              _isConnected = true;
              _statusText = 'Terhubung dengan Customer Service';
            });
            _startDurationTimer();
          }
        }
      }

      if (res['candidates'] is List) {
        for (final raw in (res['candidates'] as List)) {
          if (raw is Map<String, dynamic>) {
            final cand = RTCIceCandidate(
              (raw['candidate'] ?? '').toString(),
              (raw['sdpMid'] ?? '').toString(),
              (raw['sdpMLineIndex'] as num?)?.toInt() ?? 0,
            );
            if (_remoteDescSet) {
              await peer.addCandidate(cand);
            } else {
              _pendingRemoteCands.add(cand);
            }
          }
        }
      }
      if (res['next_idx'] is num) {
        _nextCandidateIdx = (res['next_idx'] as num).toInt();
      }
    } catch (_) {}
  }

  void _startDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds++);
    });
  }

  Future<void> _toggleMute() async {
    final stream = _localStream;
    if (stream == null) return;
    _isMuted = !_isMuted;
    for (final t in stream.getAudioTracks()) {
      t.enabled = !_isMuted;
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleSpeaker() async {
    _isSpeaker = !_isSpeaker;
    await Helper.setSpeakerphoneOn(_isSpeaker);
    if (mounted) setState(() {});
  }

  Future<void> _endCall({bool notifyServer = true, String message = 'Panggilan selesai.'}) async {
    if (_isEnded) return;
    _isEnded = true;
    _pollTimer?.cancel();
    _durationTimer?.cancel();
    final callId = _callId;
    if (notifyServer && callId != null) {
      try {
        await context.read<AuthCubit>().authRepository.apiClient.post('/api/v1/cs/call/$callId/end', data: {});
      } catch (_) {}
    }
    await _disposeMedia();
    if (mounted) {
      setState(() {
        _isConnected = false;
        _statusText = message;
      });
    }
  }

  Future<void> _disposeMedia() async {
    try {
      await _peer?.close();
    } catch (_) {}
    _peer = null;
    try {
      await _localStream?.dispose();
    } catch (_) {}
    _localStream = null;
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _durationTimer?.cancel();
    final callId = _callId;
    if (!_isEnded && callId != null) {
      context.read<AuthCubit>().authRepository.apiClient.post('/api/v1/cs/call/$callId/end', data: {}).catchError((_) {});
    }
    _disposeMedia();
    super.dispose();
  }

  String _ringingStatusText(int qPos) {
    if (qPos > 1) {
      return 'Anda di antrian ke-$qPos • Mohon menunggu, CS sedang melayani nasabah lain';
    }
    return 'Berdering... Antrian ke-1 (Menunggu CS menerima)';
  }

  String _formatDuration(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryNavy,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () async {
                    await _endCall();
                    if (mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
                ),
              ),
              const Spacer(),
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.14),
                  border: Border.all(color: const Color(0xFF57DDD3), width: 2.5),
                ),
                child: const Icon(Icons.headset_mic_rounded, color: Colors.white, size: 52),
              ),
              const SizedBox(height: 22),
              Text(
                'Customer Service Bank DMB',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isConnected ? _formatDuration(_elapsedSeconds) : _statusText,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF7DD3FC),
                  fontSize: _isConnected ? 20 : 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              // Audit SEC-10: the customer is told before talking that the call is recorded.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  'Untuk menjaga kualitas layanan dan keamanan Anda, panggilan ini direkam.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const Spacer(),
              if (!_isEnded)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _circleAction(
                      icon: _isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                      label: _isMuted ? 'Unmute' : 'Mute',
                      active: _isMuted,
                      onTap: _toggleMute,
                    ),
                    _circleAction(
                      icon: Icons.call_end_rounded,
                      label: 'Akhiri',
                      bgColor: const Color(0xFFDC2626),
                      onTap: () async {
                        await _endCall();
                        if (mounted) Navigator.of(context).pop();
                      },
                    ),
                    _circleAction(
                      icon: _isSpeaker ? Icons.volume_up_rounded : Icons.hearing_rounded,
                      label: 'Speaker',
                      active: _isSpeaker,
                      onTap: _toggleSpeaker,
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.primaryNavy,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                    ),
                    child: const Text('Tutup', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _circleAction({
    required IconData icon,
    required String label,
    Color? bgColor,
    bool active = false,
    required VoidCallback onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(32),
          child: Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: bgColor ?? (active ? Colors.white : Colors.white.withValues(alpha: 0.16)),
            ),
            child: Icon(
              icon,
              color: bgColor != null
                  ? Colors.white
                  : (active ? AppColors.primaryNavy : Colors.white),
              size: 28,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
