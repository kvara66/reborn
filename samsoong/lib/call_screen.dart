import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'config.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_webrtc/flutter_webrtc.dart';

enum _CallStatus { connecting, idle, recording, processing, speaking }

class CallScreen extends StatefulWidget {
  final String name;
  final String serverHost;
  final String imageUrl;
  final String? personId;

  const CallScreen({
    super.key,
    required this.name,
    required this.serverHost,
    this.imageUrl = '',
    this.personId,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  // 녹음
  final AudioRecorder _recorder = AudioRecorder();
  bool _isRecording = false;
  Completer<void>? _recorderStarted;

  // 오디오 재생
  final AudioPlayer _audioPlayer = AudioPlayer();
  final List<String> _audioQueue = [];
  bool _isPlayingAudio = false;

  // 비디오
  String _personPhotoUrl = '';

  // Simli WebRTC
  WebSocket? _simliWs;
  RTCPeerConnection? _simliPc;
  final RTCVideoRenderer _simliRenderer = RTCVideoRenderer();
  static const _simliApiKey = 'oz820vusaly2slwo6ho8n';
  static const _simliFaceId = '307204c6-9247-46db-8b2d-148d56aa9b35';

  // 상태
  _CallStatus _status = _CallStatus.idle;
  String _statusText = '';
  bool _showConnecting = true;

  bool _ttsReady = false;

  // WebSocket
  WebSocketChannel? _ws;
  bool _wsConnected = false;

  // 향 타이머 (5분)
  static const _incenseDuration = Duration(minutes: 5);
  Duration _remaining = _incenseDuration;
  Timer? _incenseTimer;

  @override
  void initState() {
    super.initState();
    _simliRenderer.initialize();
    _status = _CallStatus.connecting;
    _fetchPersonPhoto();
    _pollTtsReady();
    _connectWebSocket();
    _initSimli();
  }


  // ── 초기화 ──────────────────────────────────────────────

  Future<void> _fetchPersonPhoto() async {
    String photoUrl = widget.imageUrl;
    if (widget.personId != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final uid = prefs.getString('uid') ?? '';
        if (uid.isNotEmpty) {
          final doc = await FirebaseFirestore.instance
              .collection('users').doc(uid)
              .collection('deceased').doc(widget.personId).get();
          final data = doc.data() ?? {};
          final serverFace = data['serverFaceUrl'] as String? ?? '';
          final faceStorage = data['faceStorageUrl'] as String? ?? '';
          final didImage = data['didImageUrl'] as String? ?? '';
          final didImageHttp = didImage.startsWith('s3://')
              ? didImage.replaceFirst('s3://d-id-images-prod/', 'https://d-id-images-prod.s3.amazonaws.com/')
              : didImage;
          photoUrl = serverFace.isNotEmpty ? serverFace
              : faceStorage.isNotEmpty ? faceStorage
              : didImageHttp.isNotEmpty ? didImageHttp
              : photoUrl;
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _personPhotoUrl = photoUrl);
  }

  Future<void> _pollTtsReady() async {
    while (mounted && !_ttsReady) {
      try {
        final resp = await http.get(
          Uri.parse('${AppConfig.httpBase}/health'),
        ).timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          if (data['tts_ready'] == true) {
            if (mounted) setState(() => _ttsReady = true);
            return;
          }
        }
      } catch (_) {}
      await Future.delayed(const Duration(seconds: 3));
    }
  }

  void _connectWebSocket() async {
    final old = _ws;
    _ws = null;
    if (mounted) setState(() => _wsConnected = false);
    try { old?.sink.close(); } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    final uri = Uri.parse(
      '${AppConfig.wsBase}/ws/chat'
      '?person_id=${Uri.encodeComponent(widget.personId ?? '')}'
      '&uid=${Uri.encodeComponent(uid)}'
    );

    WebSocketChannel? ws;
    try {
      ws = WebSocketChannel.connect(uri);
      await ws.ready.timeout(const Duration(seconds: 12));
    } catch (_) {
      try { ws?.sink.close(); } catch (_) {}
      if (mounted) Future.delayed(const Duration(seconds: 4), () { if (mounted) _connectWebSocket(); });
      return;
    }
    _ws = ws;
    if (mounted) setState(() => _wsConnected = true);

    ws.stream.listen(
      (data) {
        final msg = jsonDecode(data as String) as Map<String, dynamic>;
        switch (msg['type']) {
          case 'stt':
            _setStatus(_CallStatus.processing, '"${msg['text']}"');
          case 'sentence':
            final simliB64 = msg['simli_pcm_b64'] as String?;
            if (simliB64 != null && simliB64.isNotEmpty) {
              // Simli WebRTC가 오디오 재생 — 별도 플레이어 사용 안 함
              _sendToSimli(base64Decode(simliB64));
            } else {
              final b64 = msg['audio_b64'] as String?;
              if (b64 != null && b64.isNotEmpty) {
                _saveTempAudio(b64, msg['audio_url'] as String);
              } else {
                _audioQueue.add('${AppConfig.httpBase}${msg['audio_url']}');
                if (!_isPlayingAudio) _playNextAudio();
              }
            }
          case 'done':
            if (_audioQueue.isEmpty && !_isPlayingAudio) _goIdle();
          case 'error':
            _setStatus(_CallStatus.idle, msg['message'] ?? '오류 발생');
        }
      },
      onError: (_) {
        if (mounted) {
          setState(() => _wsConnected = false);
          _setStatus(_CallStatus.idle, '');
          Future.delayed(const Duration(milliseconds: 500), () { if (mounted) _connectWebSocket(); });
        }
      },
      onDone: () {
        if (mounted) {
          setState(() => _wsConnected = false);
          _setStatus(_CallStatus.idle, '');
          Future.delayed(const Duration(milliseconds: 500), () { if (mounted) _connectWebSocket(); });
        }
      },
      cancelOnError: false,
    );
  }

  Future<void> _initSimli() async {
    try {
      final tokenRes = await http.post(
        Uri.parse('https://api.simli.ai/compose/token'),
        headers: {'Content-Type': 'application/json', 'x-simli-api-key': _simliApiKey},
        body: jsonEncode({'faceId': _simliFaceId, 'handleSilence': true, 'maxSessionLength': 3600, 'maxIdleTime': 300}),
      ).timeout(const Duration(seconds: 15));
      if (tokenRes.statusCode != 200) {
        print('[Simli] token fail: ${tokenRes.statusCode} ${tokenRes.body}');
        return;
      }
      final sessionToken = (jsonDecode(tokenRes.body) as Map<String, dynamic>)['session_token'] as String;
      print('[Simli] token ok');

      final iceRes = await http.get(
        Uri.parse('https://api.simli.ai/compose/ice'),
        headers: {'x-simli-api-key': _simliApiKey},
      ).timeout(const Duration(seconds: 10));
      final iceList = jsonDecode(iceRes.body) as List;
      final iceServers = iceList.map((s) => {
        'urls': s['urls'] is List ? s['urls'] : [s['urls']],
        if (s['username'] != null) 'username': s['username'],
        if (s['credential'] != null) 'credential': s['credential'],
      }).toList();
      print('[Simli] ICE servers: ${iceServers.length}');

      _simliPc = await createPeerConnection({'iceServers': iceServers, 'sdpSemantics': 'unified-plan'});

      // 리스너를 setLocalDescription 전에 등록해야 이벤트를 놓치지 않음
      final iceCompleter = Completer<void>();
      _simliPc!.onIceGatheringState = (state) {
        print('[Simli] ICE gathering: $state');
        if (state == RTCIceGatheringState.RTCIceGatheringStateComplete && !iceCompleter.isCompleted) {
          iceCompleter.complete();
        }
      };
      _simliPc!.onIceCandidate = (candidate) {
        if ((candidate.candidate == null || candidate.candidate!.isEmpty) && !iceCompleter.isCompleted) {
          iceCompleter.complete();
        }
      };
      _simliPc!.onTrack = (event) {
        print('[Simli] onTrack: ${event.track.kind}');
        if (event.streams.isNotEmpty && mounted) {
          setState(() {
            _simliRenderer.srcObject = event.streams[0];
            _showConnecting = false;
            if (_status == _CallStatus.connecting) _status = _CallStatus.idle;
          });
          _startIncenseTimer();
        }
      };

      await _simliPc!.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      await _simliPc!.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );

      final offer = await _simliPc!.createOffer();
      await _simliPc!.setLocalDescription(offer);
      print('[Simli] offer created, waiting for ICE...');

      await iceCompleter.future.timeout(const Duration(seconds: 8), onTimeout: () {
        print('[Simli] ICE gathering timeout, proceeding anyway');
      });

      final localDesc = await _simliPc!.getLocalDescription();
      if (localDesc == null) { print('[Simli] localDesc null!'); return; }
      print('[Simli] SDP ready, connecting WS...');

      _simliWs = await WebSocket.connect(
        'wss://api.simli.ai/compose/webrtc/p2p?session_token=$sessionToken&enableSFU=true',
      ).timeout(const Duration(seconds: 10));
      print('[Simli] WS connected, sending offer...');

      _simliWs!.add(jsonEncode({'type': localDesc.type, 'sdp': localDesc.sdp}));

      _simliWs!.listen((data) async {
        final preview = data.toString();
        print('[Simli] WS recv: ${preview.substring(0, preview.length.clamp(0, 80))}');
        if (data is String && data.trim().startsWith('{')) {
          try {
            final parsed = jsonDecode(data) as Map<String, dynamic>;
            if (parsed['type'] == 'answer') {
              await _simliPc!.setRemoteDescription(
                RTCSessionDescription(parsed['sdp'] as String, 'answer'),
              );
              print('[Simli] 연결 완료!');
            }
          } catch (e) { print('[Simli] WS parse err: $e'); }
        }
      }, onError: (e) { print('[Simli] WS error: $e'); }, onDone: () { print('[Simli] WS done'); });
      // 20초 안에 onTrack 안 오면 그냥 메인 화면으로
      Future.delayed(const Duration(seconds: 20), () {
        if (mounted && _showConnecting) {
          setState(() {
            _showConnecting = false;
            if (_status == _CallStatus.connecting) _status = _CallStatus.idle;
          });
          _startIncenseTimer();
        }
      });
    } catch (e, st) {
      print('[Simli] 초기화 실패: $e\n$st');
      if (mounted && _showConnecting) {
        setState(() {
          _showConnecting = false;
          if (_status == _CallStatus.connecting) _status = _CallStatus.idle;
        });
        _startIncenseTimer();
      }
    }
  }

  void _sendToSimli(Uint8List pcm16bytes) {
    try {
      if (_simliWs != null && _simliWs!.readyState == WebSocket.open) {
        const chunkSize = 6000;
        for (var i = 0; i < pcm16bytes.length; i += chunkSize) {
          final end = (i + chunkSize < pcm16bytes.length) ? i + chunkSize : pcm16bytes.length;
          _simliWs!.add(pcm16bytes.sublist(i, end));
        }
      }
    } catch (e) {
      print('[Simli] audio send error: $e');
    }
  }

  // ── 오디오 재생 큐 ────────────────────────────────────

  Future<void> _saveTempAudio(String b64, String audioUrl) async {
    try {
      final bytes = base64Decode(b64);
      final dir = await getTemporaryDirectory();
      final fname = audioUrl.split('/').last;
      final file = File('${dir.path}/$fname');
      await file.writeAsBytes(bytes);
      _audioQueue.add(file.path);
      if (!_isPlayingAudio) _playNextAudio();
    } catch (_) {
      _audioQueue.add('${AppConfig.httpBase}$audioUrl');
      if (!_isPlayingAudio) _playNextAudio();
    }
  }

  Future<void> _playNextAudio() async {
    if (_isPlayingAudio) return;
    _isPlayingAudio = true;
    _setStatus(_CallStatus.speaking, '');

    while (_audioQueue.isNotEmpty && mounted) {
      final path = _audioQueue.removeAt(0);
      try {
        if (path.startsWith('/') || path.startsWith('file://')) {
          await _audioPlayer.setFilePath(path.startsWith('file://') ? path.substring(7) : path);
        } else {
          await _audioPlayer.setUrl(path);
        }
        await _audioPlayer.play();
        await _audioPlayer.playerStateStream.firstWhere(
          (s) => s.processingState == ProcessingState.completed,
        ).timeout(const Duration(seconds: 30));
      } catch (_) {}
    }

    _isPlayingAudio = false;
    if (mounted) _goIdle();
  }

  // ── 녹음 ────────────────────────────────────────────────

  Future<void> _startRecording() async {
    if (_isRecording) return;
    if (_status != _CallStatus.idle) return;
    final micOk = await Permission.microphone.status;
    if (!micOk.isGranted) {
      final result = await Permission.microphone.request();
      if (!result.isGranted) {
        _setStatus(_CallStatus.idle, '마이크 권한이 필요해요');
        Future.delayed(const Duration(seconds: 2), () { if (mounted) _setStatus(_CallStatus.idle, ''); });
        return;
      }
    }
    if (!_wsConnected || !_ttsReady) {
      _setStatus(_CallStatus.idle, _ttsReady ? '연결 중...' : '아직 준비 중이에요...');
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) _setStatus(_CallStatus.idle, '');
      });
      return;
    }
    setState(() => _isRecording = true);
    _setStatus(_CallStatus.recording, '여쭙는 중...');
    _recorderStarted = Completer<void>();

    try {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.wav';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
        path: path,
      );
      _recorderStarted!.complete();
    } catch (e) {
      if (!(_recorderStarted?.isCompleted ?? true)) _recorderStarted!.completeError(e);
      setState(() => _isRecording = false);
      _setStatus(_CallStatus.idle, '');
    }
  }

  Future<void> _stopRecording() async {
    if (!_isRecording) return;
    setState(() => _isRecording = false);
    _setStatus(_CallStatus.processing, '처리 중...');

    try {
      // recorder.start()가 완전히 끝날 때까지 대기 (빠른 탭 대응)
      if (_recorderStarted != null && !_recorderStarted!.isCompleted) {
        await _recorderStarted!.future
            .timeout(const Duration(seconds: 5), onTimeout: () {})
            .catchError((_) {});
      }
      final path = await _recorder.stop();
      if (path != null) {
        final bytes = await File(path).readAsBytes();
        if (bytes.isNotEmpty && _wsConnected) {
          _ws!.sink.add(bytes);
        } else {
          _setStatus(_CallStatus.idle, '');
        }
      }
    } catch (_) {
      _setStatus(_CallStatus.idle, '');
    }
  }


  // ── 유틸 ────────────────────────────────────────────────

  void _startIncenseTimer() {
    _incenseTimer?.cancel();
    _incenseTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      if (_remaining.inSeconds <= 1) {
        t.cancel();
        _onIncenseBurntOut();
      } else {
        setState(() => _remaining -= const Duration(seconds: 1));
      }
    });
  }

  void _onIncenseBurntOut() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1208),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: const Color(0xFFD4A45A).withOpacity(0.3)),
        ),
        title: const Text('향이 다 타올랐습니다',
            style: TextStyle(color: Color(0xFFF5EDD8),
                fontWeight: FontWeight.w400, fontSize: 16, letterSpacing: 0.5)),
        content: Text(
          '${widget.name} 님께서 하늘로 돌아가실 시간입니다.\n소중한 시간이었습니다.',
          style: const TextStyle(
              color: Color(0xFF8A7B6A), height: 1.6, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text('작별을 고합니다',
                style: TextStyle(color: Color(0xFFD4A45A), fontSize: 13)),
          ),
        ],
      ),
    );
  }

  void _goIdle() {
    _setStatus(_CallStatus.idle, '');
  }

  void _setStatus(_CallStatus status, String text) {
    if (mounted) setState(() { _status = status; _statusText = text; });
  }

  @override
  void dispose() {
    _incenseTimer?.cancel();
    try { _ws?.sink.close(); } catch (_) {}
    try { _simliWs?.close(); } catch (_) {}
    _recorder.dispose();
    _audioPlayer.dispose();
    _simliPc?.close();
    _simliRenderer.dispose();
    super.dispose();
  }

  // ── UI ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _showConnecting
          ? _buildConnectingScreen()
          : Stack(
              children: [
                _buildVideo(),
                _buildTopGradient(),
                _buildTopBar(),
                _buildIncenseTimer(),
                if (_statusText.isNotEmpty) _buildStatusBubble(),
                _buildBottomBar(),
              ],
            ),
    );
  }

  Widget _buildConnectingScreen() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF080604), Color(0xFF120E08), Color(0xFF0A0806)],
        ),
      ),
      child: Stack(
        children: [
          // 배경 별
          ...List.generate(28, (i) => _ConnectingStar(index: i)),

          // 중앙 향 애니메이션
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _IncenseBurning(name: widget.name),
                const SizedBox(height: 36),
                Text(
                  widget.name,
                  style: const TextStyle(
                    color: Color(0xFFF5EDD8),
                    fontSize: 20,
                    fontWeight: FontWeight.w300,
                    letterSpacing: 2.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '향을 피워 모십니다',
                  style: TextStyle(
                    color: const Color(0xFFD4A45A).withOpacity(0.75),
                    fontSize: 13,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 6),
                const _ConnectingDots(),
                const SizedBox(height: 20),
                Text(
                  '하늘나라와 연결 중입니다',
                  style: TextStyle(
                    color: const Color(0xFF8A7B6A).withOpacity(0.80),
                    fontSize: 12,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '통신 지연이 발생할 수 있습니다',
                  style: TextStyle(
                    color: const Color(0xFF8A7B6A).withOpacity(0.55),
                    fontSize: 11,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          ),

          // 뒤로가기
          Positioned(
            top: MediaQuery.of(context).padding.top + 4,
            left: 8,
            child: IconButton(
              icon: const Icon(Icons.keyboard_arrow_down,
                  color: Color(0xFF8A7B6A), size: 32),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideo() {
    if (_simliRenderer.srcObject != null) {
      return SizedBox.expand(
        child: RTCVideoView(
          _simliRenderer,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
          mirror: false,
        ),
      );
    }
    if (_personPhotoUrl.isNotEmpty) {
      return SizedBox.expand(
        child: Image.network(
          _personPhotoUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildPhotoPlaceholder(),
        ),
      );
    }
    return _buildPhotoPlaceholder();
  }

  Widget _buildPhotoPlaceholder() {
    return Container(
      color: const Color(0xFF1A1208),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 120, height: 120,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF2A2010)),
            child: const Icon(Icons.person, color: Color(0xFF6A5A3A), size: 70),
          ),
          const SizedBox(height: 16),
          Text(widget.name, style: const TextStyle(color: Colors.white54, fontSize: 18)),
        ]),
      ),
    );
  }

  Widget _buildTopGradient() {
    return Positioned(
      top: 0, left: 0, right: 0,
      height: 160,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black.withOpacity(0.7), Colors.transparent],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 4,
      left: 0,
      right: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 32),
              onPressed: () => Navigator.pop(context),
            ),
            Expanded(
              child: Text(
                widget.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBubble() {
    return Positioned(
      bottom: 160,
      left: 24,
      right: 24,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.55),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Text(
            _statusText,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
        ),
      ),
    );
  }

  Widget _buildIncenseTimer() {
    final total = _incenseDuration.inSeconds;
    final left  = _remaining.inSeconds;
    final progress = left / total;
    final min = (left ~/ 60).toString().padLeft(2, '0');
    final sec = (left % 60).toString().padLeft(2, '0');
    final isWarning = left <= 60;

    return Positioned(
      top: MediaQuery.of(context).padding.top + 52,
      right: 16,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isWarning
                ? const Color(0xFFD4A45A).withOpacity(0.7)
                : Colors.white.withOpacity(0.12),
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 14, height: 14,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 1.5,
              backgroundColor: Colors.white.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation<Color>(
                isWarning
                    ? const Color(0xFFD4A45A)
                    : Colors.white.withOpacity(0.6),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$min:$sec',
            style: TextStyle(
              color: isWarning
                  ? const Color(0xFFD4A45A)
                  : Colors.white.withOpacity(0.7),
              fontSize: 12,
              fontWeight: FontWeight.w400,
              letterSpacing: 0.5,
            ),
          ),
        ]),
      ),
    );
  }


  Widget _buildBottomBar() {
    return Positioned(
      bottom: 0, left: 0, right: 0,
      child: Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom + 36,
          top: 24,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Colors.black.withOpacity(0.75), Colors.transparent],
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            // 통화 종료
            _CircleButton(
              size: 64,
              color: const Color(0xFFFF3B30),
              icon: Icons.call_end,
              onTap: () => Navigator.pop(context),
            ),

            // 듣기 버튼 (누르고 있는 동안 녹음)
            Listener(
              onPointerDown: (_) => _startRecording(),
              onPointerUp: (_) => _stopRecording(),
              onPointerCancel: (_) => _stopRecording(),
              child: Opacity(
                opacity: (!_ttsReady || !_wsConnected || (_status != _CallStatus.idle && !_isRecording)) ? 0.4 : 1.0,
                child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isRecording
                      ? const Color(0xFF006FFD)
                      : Colors.white.withOpacity(0.2),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: _isRecording
                      ? [BoxShadow(color: const Color(0xFF006FFD).withOpacity(0.5), blurRadius: 20, spreadRadius: 4)]
                      : [],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _isRecording ? Icons.hearing : Icons.hearing_outlined,
                      color: Colors.white,
                      size: 30,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isRecording ? '말하는 중' : '말하기',
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ],
                ),
              ),
              ),
            ),

            const SizedBox(width: 64, height: 64),
          ],
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  final double size;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  const _CircleButton({
    required this.size,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: size * 0.42),
      ),
    );
  }
}

// ── 하늘 연결 중 — 링 펄스 애니메이션 ──────────────────────────────
class _ConnectingRing extends StatefulWidget {
  final String name;
  const _ConnectingRing({required this.name});
  @override
  State<_ConnectingRing> createState() => _ConnectingRingState();
}

class _ConnectingRingState extends State<_ConnectingRing>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
    _pulse = Tween<double>(begin: 1.0, end: 1.18)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (_, __) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 130 * _pulse.value, height: 130 * _pulse.value,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 2),
            ),
          ),
          Container(
            width: 105 * _pulse.value, height: 105 * _pulse.value,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withOpacity(0.22), width: 2),
            ),
          ),
          Container(
            width: 84, height: 84,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              ),
            ),
            child: Center(child: Text(
              widget.name.isNotEmpty ? widget.name[0] : '?',
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: Colors.white),
            )),
          ),
        ],
      ),
    );
  }
}

class _ConnectingDots extends StatefulWidget {
  const _ConnectingDots();
  @override
  State<_ConnectingDots> createState() => _ConnectingDotsState();
}

class _ConnectingDotsState extends State<_ConnectingDots>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Row(mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final t = (_ctrl.value - i * 0.2).clamp(0.0, 1.0);
          final opacity = (t < 0.5 ? t * 2 : (1 - t) * 2).clamp(0.2, 1.0);
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: 6, height: 6,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(opacity),
              shape: BoxShape.circle,
            ),
          );
        }),
      ),
    );
  }
}

class _ConnectingStar extends StatefulWidget {
  final int index;
  const _ConnectingStar({required this.index});
  @override
  State<_ConnectingStar> createState() => _ConnectingStarState();
}

class _ConnectingStarState extends State<_ConnectingStar>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(widget.index * 13 + 7);
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 1500 + rng.nextInt(1500)),
    )..repeat(reverse: true);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final rng = math.Random(widget.index * 13 + 7);
    final x = rng.nextDouble() * MediaQuery.of(context).size.width;
    final y = rng.nextDouble() * MediaQuery.of(context).size.height;
    final size = 1.5 + rng.nextDouble() * 2.5;
    return Positioned(
      left: x, top: y,
      child: FadeTransition(
        opacity: _ctrl,
        child: Container(
          width: size, height: size,
          decoration: BoxDecoration(
            color: const Color(0xFFD4A45A).withOpacity(0.7),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

// ── 향 타는 애니메이션 ──────────────────────────────────────
class _IncenseBurning extends StatefulWidget {
  final String name;
  const _IncenseBurning({required this.name});
  @override
  State<_IncenseBurning> createState() => _IncenseBurningState();
}

class _IncenseBurningState extends State<_IncenseBurning>
    with TickerProviderStateMixin {
  late AnimationController _appearCtrl;
  late AnimationController _flameCtrl;
  late AnimationController _smokeCtrl;
  late Animation<double> _appearAnim;
  late Animation<double> _flameAnim;

  @override
  void initState() {
    super.initState();
    _appearCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
    _flameCtrl  = AnimationController(vsync: this, duration: const Duration(milliseconds: 600))..repeat(reverse: true);
    _smokeCtrl  = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

    _appearAnim = CurvedAnimation(parent: _appearCtrl, curve: Curves.easeOut);
    _flameAnim  = Tween<double>(begin: 0.85, end: 1.15)
        .animate(CurvedAnimation(parent: _flameCtrl, curve: Curves.easeInOut));

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _appearCtrl.forward();
    });
  }

  @override
  void dispose() {
    _appearCtrl.dispose();
    _flameCtrl.dispose();
    _smokeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_appearCtrl, _flameCtrl, _smokeCtrl]),
      builder: (_, __) {
        return SizedBox(
          width: 80,
          height: 220,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              // 향 받침대 (원형 접시)
              Positioned(
                bottom: 0,
                child: Opacity(
                  opacity: _appearAnim.value,
                  child: Container(
                    width: 48, height: 8,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4A3728),
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD4A45A).withOpacity(0.2),
                          blurRadius: 12, spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 향 막대기
              Positioned(
                bottom: 6,
                child: Opacity(
                  opacity: _appearAnim.value,
                  child: Container(
                    width: 3,
                    height: 160,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Color(0xFF6B4C2A),
                          Color(0xFF8B6A40),
                          Color(0xFFD4A45A),
                        ],
                        stops: [0.0, 0.6, 1.0],
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),

              // 연기 파티클들
              ...List.generate(5, (i) {
                final delay = i * 0.2;
                final t = ((_smokeCtrl.value + delay) % 1.0);
                final opacity = (t < 0.3
                    ? t / 0.3
                    : t < 0.7
                        ? 1.0
                        : (1.0 - t) / 0.3)
                    .clamp(0.0, 1.0) * 0.35 * _appearAnim.value;
                final yOffset = -t * 90;
                final xOffset = math.sin(t * math.pi * 2 + i) * 8;
                final smokeSize = 4.0 + t * 10;

                return Positioned(
                  bottom: 168 - yOffset,
                  left: 40 + xOffset - smokeSize / 2,
                  child: Opacity(
                    opacity: opacity,
                    child: Container(
                      width: smokeSize,
                      height: smokeSize,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5EDD8),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                );
              }),

              // 불꽃
              Positioned(
                bottom: 166,
                child: Opacity(
                  opacity: _appearAnim.value,
                  child: Transform.scale(
                    scale: _flameAnim.value,
                    child: CustomPaint(
                      size: const Size(10, 14),
                      painter: _FlamePainter(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FlamePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [Color(0xFFFF8C00), Color(0xFFFFD700), Color(0xFFFFFDE7)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);

    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..cubicTo(size.width * 0.9, size.height * 0.4,
          size.width, size.height * 0.8,
          size.width / 2, size.height)
      ..cubicTo(0, size.height * 0.8,
          size.width * 0.1, size.height * 0.4,
          size.width / 2, 0)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_FlamePainter old) => false;
}
