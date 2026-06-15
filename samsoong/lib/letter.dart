import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_state.dart';
import 'config.dart';

class _LinedPaperPainter extends CustomPainter {
  const _LinedPaperPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFCDBD9A).withOpacity(0.38)
      ..strokeWidth = 0.6;
    const spacing = 28.0;
    for (double y = spacing; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _StemsPainter extends CustomPainter {
  final int count;
  const _StemsPainter(this.count);

  static const _pos = [
    [0.0, 0.0], [-22.0, 6.0], [22.0, 6.0],
    [-36.0, 18.0], [0.0, 22.0], [36.0, 18.0], [-16.0, 34.0],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF4E7230)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final cx = size.width / 2;
    final by = size.height;
    for (int i = 0; i < count && i < _pos.length; i++) {
      final p = _pos[i];
      final fx = cx + p[0];
      final fy = by - p[1] - 4;
      canvas.drawPath(
        Path()
          ..moveTo(cx + p[0] * 0.22, by)
          ..quadraticBezierTo(
            cx + p[0] * 0.55, by - (by - fy) * 0.45, fx, fy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StemsPainter old) => old.count != count;
}

// 국화 페인터
class _ChrysanthemumPainter extends CustomPainter {
  const _ChrysanthemumPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    // 바깥 꽃잎 (12장)
    _petalRing(canvas, c, r * 0.32, r * 0.88, 12, 0, const Color(0xFFFEFBF5));
    // 중간 꽃잎 (9장)
    _petalRing(canvas, c, r * 0.22, r * 0.66, 9, pi / 9, const Color(0xFFFCF7EC));
    // 안쪽 꽃잎 (6장)
    _petalRing(canvas, c, r * 0.14, r * 0.44, 6, pi / 6, const Color(0xFFF9F2E2));
    // 중앙 노란 수술
    canvas.drawCircle(c, r * 0.17,
        Paint()
          ..shader = RadialGradient(
            colors: [const Color(0xFFF8D84A), const Color(0xFFD4A818)],
          ).createShader(Rect.fromCircle(center: c, radius: r * 0.17)));
    canvas.drawCircle(c.translate(-r * 0.04, -r * 0.04), r * 0.07,
        Paint()..color = const Color(0xFFFCE878).withOpacity(0.7));
  }

  void _petalRing(Canvas canvas, Offset c, double inner, double outer,
      int n, double offset, Color color) {
    final fill = Paint()..color = color..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = const Color(0xFFDDD0B8).withOpacity(0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.35;
    final len = outer - inner;
    final pw = len * 0.30;
    for (int i = 0; i < n; i++) {
      final a = 2 * pi * i / n + offset;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(a);
      final path = Path()
        ..moveTo(0, -inner)
        ..cubicTo(-pw, -inner - len * 0.32, -pw * 0.85, -inner - len * 0.72, 0, -outer)
        ..cubicTo(pw * 0.85, -inner - len * 0.72, pw, -inner - len * 0.32, 0, -inner)
        ..close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// 꽃병 페인터 — 한국 백자 매병 스타일
class _VasePainter extends CustomPainter {
  const _VasePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 매병 실루엣 — 넓은 입구, 좁은 목, 풍성한 어깨, 둥근 몸통
    final path = Path()
      ..moveTo(w * 0.21, 0)
      ..quadraticBezierTo(w * 0.19, h * 0.05, w * 0.25, h * 0.10)
      ..lineTo(w * 0.28, h * 0.23)
      ..cubicTo(w * 0.22, h * 0.33, w * 0.02, h * 0.42, w * 0.02, h * 0.54)
      ..cubicTo(w * 0.01, h * 0.68, w * 0.07, h * 0.85, w * 0.18, h * 0.96)
      ..lineTo(w * 0.82, h * 0.96)
      ..cubicTo(w * 0.93, h * 0.85, w * 0.99, h * 0.68, w * 0.98, h * 0.54)
      ..cubicTo(w * 0.98, h * 0.42, w * 0.78, h * 0.33, w * 0.72, h * 0.23)
      ..lineTo(w * 0.75, h * 0.10)
      ..quadraticBezierTo(w * 0.81, h * 0.05, w * 0.79, 0)
      ..lineTo(w * 0.21, 0)
      ..close();

    // 그림자
    canvas.drawPath(
      path.shift(const Offset(0, 6)),
      Paint()
        ..color = Colors.black.withOpacity(0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // 본체 — 청백자 느낌의 맑은 크림
    canvas.drawPath(path, Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: const [
          Color(0xFFF9F5EE),
          Color(0xFFF2EDE3),
          Color(0xFFE6DFD2),
          Color(0xFFCFC5B4),
        ],
        stops: const [0.0, 0.30, 0.62, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h)));

    // 왼쪽 광택 (세로 하이라이트)
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.26, h * 0.12)
        ..cubicTo(w * 0.17, h * 0.30, w * 0.09, h * 0.52, w * 0.14, h * 0.72)
        ..cubicTo(w * 0.19, h * 0.60, w * 0.24, h * 0.38, w * 0.31, h * 0.12)
        ..close(),
      Paint()..color = Colors.white.withOpacity(0.26),
    );

    // 외곽선
    canvas.drawPath(path, Paint()
      ..color = const Color(0xFFB0A48E).withOpacity(0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8);

    // 입구 테두리 하이라이트
    canvas.drawArc(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.04), width: w * 0.56, height: h * 0.08),
      pi, pi, false,
      Paint()
        ..color = Colors.white.withOpacity(0.50)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}

// 원형 테이블 페인터 — 깔끔한 oval, 단순하되 비율 좋게
class _RoundTablePainter extends CustomPainter {
  const _RoundTablePainter();

  static const _cy = 0.695; // oval center Y (fraction of height)
  static const _ow = 0.86;  // oval width fraction
  static const _or = 0.195; // oval height/width ratio

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h * _cy;
    final ow = w * _ow;
    final oh = ow * _or;

    final oval = Rect.fromCenter(center: Offset(cx, cy), width: ow, height: oh);
    const edgeH = 14.0; // 테이블 두께

    // 낙하 그림자
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + oh * 0.25), width: ow * 0.92, height: oh * 0.5),
      Paint()
        ..color = Colors.black.withOpacity(0.13)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // 테이블 앞 두께 (edge) — 타원 아랫쪽에만 보임
    final edgeOval = oval.shift(Offset(0, edgeH));
    canvas.drawPath(
      Path()
        ..addArc(oval, 0, pi)          // 아래 반호
        ..lineTo(cx - ow / 2, cy + edgeH)
        ..addArc(edgeOval, pi, -pi)    // 아래로 이동한 반호
        ..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0xFF7E5228), Color(0xFF4E3010)],
        ).createShader(Rect.fromLTWH(0, cy, w, edgeH + oh / 2)),
    );

    // 상판 — 깔끔한 따뜻한 월넛
    canvas.drawOval(oval, Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: const [
          Color(0xFFE8C07A),
          Color(0xFFD4A858),
          Color(0xFFBE8E40),
          Color(0xFFA87830),
        ],
        stops: const [0.0, 0.32, 0.65, 1.0],
      ).createShader(oval));

    // 앞 모서리 하이라이트 (근거리 테두리가 살짝 밝게)
    canvas.drawArc(
      oval.deflate(3),
      pi * 0.88, pi * 1.24, false,
      Paint()
        ..color = Colors.white.withOpacity(0.20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    // 외곽선
    canvas.drawOval(oval, Paint()
      ..color = const Color(0xFF6A4218).withOpacity(0.40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8);
  }

  static double get tableTopFraction => _cy - (_ow * _or) / 2;

  @override
  bool shouldRepaint(_) => false;
}

// ── 편지 목록 (IndexedStack) ──────────────────────────────────────────────────
class LetterContent extends StatefulWidget {
  const LetterContent({super.key});
  @override
  State<LetterContent> createState() => _LetterContentState();
}

class _LetterContentState extends State<LetterContent> {
  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_rebuild);
  }
  @override
  void dispose() {
    AppState.instance.removeListener(_rebuild);
    super.dispose();
  }
  void _rebuild() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final people = AppState.instance.people.where((p) => !p.archived).toList();
    if (people.isEmpty) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.markunread_mailbox_outlined, size: 48, color: Color(0xFF8A7B6A)),
          SizedBox(height: 12),
          Text('연락처에 고인을 등록하면\n편지를 쓸 수 있어요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF8A7B6A), fontSize: 15)),
        ]),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
      itemCount: people.length,
      itemBuilder: (context, index) {
        final p = people[index];
        return GestureDetector(
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => VaseScreen(person: p))),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFDFAF4),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD9CDB8)),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.04),
                    blurRadius: 8, offset: const Offset(0, 2)),
              ],
            ),
            child: Column(children: [
              Container(
                height: 4,
                decoration: const BoxDecoration(
                  color: Color(0xFFD4B87A),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Row(children: [
                  _buildAvatar(p, 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${p.name}의 우편함',
                          style: const TextStyle(fontSize: 16,
                              fontWeight: FontWeight.w700, color: Color(0xFF2C1E14))),
                      const SizedBox(height: 3),
                      Text(p.relation,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF8A7B6A))),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Color(0xFF8A7B6A), size: 20),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildAvatar(PersonModel p, double size) {
    return Container(
      width: size, height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: p.imageBytes == null
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [p.g1, p.g2])
            : null,
      ),
      child: p.imageBytes != null
          ? Image.memory(p.imageBytes!, fit: BoxFit.cover)
          : Center(child: Text(p.initial,
              style: TextStyle(fontSize: size * 0.38,
                  fontWeight: FontWeight.w700, color: const Color(0xFF4A3728)))),
    );
  }
}

// ── 꽃병 씬 ───────────────────────────────────────────────────────────────────
class VaseScreen extends StatefulWidget {
  final PersonModel person;
  const VaseScreen({super.key, required this.person});
  @override
  State<VaseScreen> createState() => _VaseScreenState();
}

class _VaseScreenState extends State<VaseScreen> {
  List<String> _letters = [];
  String _lastLetterDate = '';
  String _reply = '';
  bool _loading = true;
  bool _sendingReply = false;

  @override
  void initState() {
    super.initState();
    _loadCycle();
  }

  String get _today => DateTime.now().toIso8601String().substring(0, 10);
  bool get _wroteToday => _lastLetterDate == _today;
  bool get _hasReply => _reply.isNotEmpty;
  bool get _canWrite => _letters.length < 7 && !_hasReply;
  int get _flowerCount => _hasReply ? 0 : _letters.length;

  Future<void> _loadCycle() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    if (uid.isEmpty) { setState(() => _loading = false); return; }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(widget.person.id)
          .collection('letter_cycles').doc('current')
          .get();
      if (doc.exists) {
        final d = doc.data()!;
        final letters = List<String>.from(d['letters'] ?? []);
        final reply = d['reply'] as String? ?? '';
        setState(() {
          _letters = letters;
          _lastLetterDate = d['lastLetterDate'] as String? ?? '';
          _reply = reply;
          _loading = false;
        });
        // 7통인데 답장 없으면 자동 재시도
        if (letters.length == 7 && reply.isEmpty) {
          _autoFetchReply();
        }
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<Map<String, dynamic>> _loadPersonInfo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) return {};
      final doc = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(widget.person.id)
          .get();
      final raw = doc.data() ?? {};
      // Timestamp 등 JSON 직렬화 불가 타입 제거
      return Map.fromEntries(raw.entries.where((e) =>
          e.value is String || e.value is num || e.value is bool || e.value == null));
    } catch (_) { return {}; }
  }

  Future<void> _saveLetter(String text) async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    if (uid.isEmpty) return;
    final newLetters = [..._letters, text];
    await FirebaseFirestore.instance
        .collection('users').doc(uid)
        .collection('deceased').doc(widget.person.id)
        .collection('letter_cycles').doc('current')
        .set({'letters': newLetters, 'lastLetterDate': _today, 'reply': ''},
            SetOptions(merge: true));
    setState(() { _letters = newLetters; _lastLetterDate = _today; });
  }

  Future<String> _fetchReply(List<String> letters, Map<String, dynamic> personInfo) async {
    try {
      print('[Letter] POST ${AppConfig.httpBase}/letter_reply');
      final resp = await http.post(
        Uri.parse('${AppConfig.httpBase}/letter_reply'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'letters': letters,
          'person_id': widget.person.id,
          'person_info': personInfo,
        }),
      ).timeout(const Duration(seconds: 90));
      print('[Letter] reply status: ${resp.statusCode}');
      if (resp.statusCode == 200) {
        final text = jsonDecode(resp.body)['response'] as String? ?? '';
        print('[Letter] reply length: ${text.length}');
        return text;
      }
    } catch (e) {
      print('[Letter] fetch error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('오류: $e'), duration: const Duration(seconds: 5)));
      }
    }
    return '';
  }

  Future<void> _saveReply(String reply) async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    if (uid.isEmpty) return;
    await FirebaseFirestore.instance
        .collection('users').doc(uid)
        .collection('deceased').doc(widget.person.id)
        .collection('letter_cycles').doc('current')
        .set({'reply': reply}, SetOptions(merge: true));
    if (mounted) setState(() => _reply = reply);
  }

  Future<void> _resetCycle() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    if (uid.isEmpty) return;
    await FirebaseFirestore.instance
        .collection('users').doc(uid)
        .collection('deceased').doc(widget.person.id)
        .collection('letter_cycles').doc('current')
        .set({'letters': [], 'lastLetterDate': '', 'reply': ''});
    if (mounted) setState(() { _letters = []; _lastLetterDate = ''; _reply = ''; });
  }

  Future<void> _autoFetchReply() async {
    if (mounted) setState(() => _sendingReply = true);
    final personInfo = await _loadPersonInfo();
    if (!mounted) return;
    final reply = await _fetchReply(_letters, personInfo);
    if (reply.isNotEmpty) await _saveReply(reply);
    if (mounted) setState(() => _sendingReply = false);
  }

  Future<void> _onWriteTap() async {
    final personInfo = await _loadPersonInfo();
    if (!mounted) return;
    final letterText = await Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => ComposeLetterScreen(
          person: widget.person,
          currentCount: _letters.length,
        )));
    if (letterText == null || letterText.isEmpty) return;

    await _saveLetter(letterText);

    if (_letters.length == 7) {
      setState(() => _sendingReply = true);
      final reply = await _fetchReply(_letters, personInfo);
      if (reply.isNotEmpty) {
        await _saveReply(reply);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('편지 전송은 됐어요. 답장은 잠시 후 확인해주세요.')),
          );
        }
      }
      if (mounted) setState(() => _sendingReply = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFF0E6D2),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Color(0xFF4A3728), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('${widget.person.name}의 우편함',
            style: const TextStyle(color: Color(0xFF4A3728),
                fontWeight: FontWeight.w600, fontSize: 16)),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Stack(children: [
              _buildScene(),
              if (_sendingReply)
                Container(
                  color: Colors.black.withOpacity(0.45),
                  child: const Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox(width: 40, height: 40,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.5, color: Colors.white)),
                      SizedBox(height: 20),
                      Text('편지가 닿고 있어요...',
                          style: TextStyle(color: Colors.white,
                              fontSize: 16, fontWeight: FontWeight.w500)),
                      SizedBox(height: 6),
                      Text('잠시만 기다려 주세요.',
                          style: TextStyle(color: Colors.white70, fontSize: 13)),
                    ]),
                  ),
                ),
            ]),
      floatingActionButton: _canWrite
          ? FloatingActionButton.extended(
              onPressed: _onWriteTap,
              backgroundColor: const Color(0xFF2D3A5C),
              icon: const Icon(Icons.edit_outlined, color: Colors.white, size: 18),
              label: const Text('편지 쓰기',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            )
          : (!_hasReply && _letters.length == 7 && !_sendingReply)
              ? FloatingActionButton.extended(
                  onPressed: _autoFetchReply,
                  backgroundColor: const Color(0xFF7A5A3A),
                  icon: const Icon(Icons.mail_rounded, color: Colors.white, size: 18),
                  label: const Text('답장 받기',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                )
              : null,
    );
  }

  String get _sceneAsset {
    if (_hasReply) return 'assets/letter_7.png';
    if (_letters.isEmpty) return 'assets/letter_bg.png';
    final n = _letters.length.clamp(1, 7);
    return 'assets/letter_$n.png';
  }

  Widget _buildScene() {
    return Stack(children: [
      // 배경 이미지
      Positioned.fill(
        child: GestureDetector(
          onTap: _hasReply ? _onReplyTap : null,
          child: Image.asset(
            _sceneAsset,
            fit: BoxFit.cover,
          ),
        ),
      ),

      // 상태 안내
      Positioned(
        top: 28, left: 20, right: 20,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.70),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04),
                  blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Text(
              _hasReply
                  ? '${widget.person.name}의 답장이 도착했어요. 탭해서 읽기'
                  : _letters.isEmpty
                      ? '${widget.person.name}에게 첫 편지를 써보세요.'
                      : '${_letters.length} / 7   편지를 써주세요.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Color(0xFF7A6652),
                  fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ),

      // 쓴 편지 보기 버튼
      if (_letters.isNotEmpty)
        Positioned(
          bottom: 180, right: 20,
          child: GestureDetector(
            onTap: _onViewLettersTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.80),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFD9CDB8)),
              ),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.mail_outline_rounded, size: 16, color: Color(0xFF7A6652)),
                SizedBox(width: 6),
                Text('쓴 편지 보기', style: TextStyle(fontSize: 13, color: Color(0xFF7A6652))),
              ]),
            ),
          ),
        ),
    ]);
  }

  void _onReplyTap() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) =>
            LetterReplyScreen(reply: _reply, person: widget.person)));
    await _resetCycle();
  }

  void _onViewLettersTap() {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => LetterListScreen(letters: _letters, person: widget.person),
    ));
  }

}


// ── 편지 쓰기 ─────────────────────────────────────────────────────────────────
class ComposeLetterScreen extends StatefulWidget {
  final PersonModel person;
  final int currentCount;
  const ComposeLetterScreen({
    super.key,
    required this.person,
    required this.currentCount,
  });
  @override
  State<ComposeLetterScreen> createState() => _ComposeLetterScreenState();
}

class _ComposeLetterScreenState extends State<ComposeLetterScreen> {
  final TextEditingController _bodyCtrl = TextEditingController();

  @override
  void dispose() {
    _bodyCtrl.dispose();
    super.dispose();
  }

  String get _todayLabel {
    final now = DateTime.now();
    return '${now.year}년 ${now.month}월 ${now.day}일';
  }

  void _send() {
    final body = _bodyCtrl.text.trim();
    if (body.isEmpty) return;
    Navigator.pop(context, body);
  }

  @override
  Widget build(BuildContext context) {
    final keyboardPadding = MediaQuery.of(context).viewInsets.bottom;
    final letterNum = widget.currentCount + 1;
    final isLast = letterNum == 7;

    return Scaffold(
      backgroundColor: const Color(0xFFD8D0C4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFD8D0C4),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Color(0xFF4A3728)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          isLast
              ? '${widget.person.name}에게 · 마지막 편지'
              : '${widget.person.name}에게 · $letterNum번째 편지',
          style: const TextStyle(color: Color(0xFF4A3728),
              fontWeight: FontWeight.w600, fontSize: 15),
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _send,
              child: Text(
                isLast ? '보내기 ✉' : '보내기',
                style: const TextStyle(color: Color(0xFF2D3A5C),
                    fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, keyboardPadding + 24),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8F0),
            borderRadius: BorderRadius.circular(3),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.14),
                  blurRadius: 12, offset: const Offset(2, 5)),
              BoxShadow(color: Colors.black.withOpacity(0.06),
                  blurRadius: 3, offset: const Offset(0, 1)),
            ],
          ),
          child: CustomPaint(
            painter: const _LinedPaperPainter(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('To. ${widget.person.name}에게',
                        style: const TextStyle(fontSize: 14, color: Color(0xFF8A7B6A),
                            fontStyle: FontStyle.italic, height: 1.5)),
                    Text(_todayLabel,
                        style: const TextStyle(fontSize: 13,
                            color: Color(0xFF8A7B6A), height: 1.5)),
                  ],
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _bodyCtrl,
                  maxLines: null,
                  minLines: 16,
                  autofocus: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(
                      fontSize: 15, color: Color(0xFF4A3728), height: 1.87),
                  decoration: InputDecoration(
                    hintText: '마음을 담아 써주세요...',
                    hintStyle: const TextStyle(
                        color: Color(0xFFBBAA98), fontSize: 15, height: 1.87),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    isDense: true,
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ── 쓴 편지 목록 ──────────────────────────────────────────────────────────────
class LetterListScreen extends StatelessWidget {
  final List<String> letters;
  final PersonModel person;
  const LetterListScreen({super.key, required this.letters, required this.person});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFD8D0C4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFD8D0C4),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF4A3728), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('${person.name}에게 쓴 편지',
            style: const TextStyle(color: Color(0xFF4A3728),
                fontWeight: FontWeight.w600, fontSize: 16)),
        centerTitle: true,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        itemCount: letters.length,
        itemBuilder: (context, i) => GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => _LetterDetailScreen(
              letter: letters[i], index: i + 1, person: person),
          )),
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF8F0),
              borderRadius: BorderRadius.circular(3),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.12),
                    blurRadius: 10, offset: const Offset(2, 4)),
              ],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${i + 1}번째 편지',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF8A7B6A),
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(
                letters[i].length > 60
                    ? '${letters[i].substring(0, 60)}...'
                    : letters[i],
                style: const TextStyle(fontSize: 14, color: Color(0xFF4A3728), height: 1.6),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _LetterDetailScreen extends StatelessWidget {
  final String letter;
  final int index;
  final PersonModel person;
  const _LetterDetailScreen({required this.letter, required this.index, required this.person});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFD8D0C4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFD8D0C4),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF4A3728), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('$index번째 편지',
            style: const TextStyle(color: Color(0xFF4A3728),
                fontWeight: FontWeight.w600, fontSize: 16)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8F0),
            borderRadius: BorderRadius.circular(3),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.14),
                  blurRadius: 12, offset: const Offset(2, 5)),
            ],
          ),
          child: CustomPaint(
            painter: const _LinedPaperPainter(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 28, 28, 44),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('To. ${person.name}에게',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF8A7B6A),
                        fontStyle: FontStyle.italic)),
                const SizedBox(height: 22),
                Text(letter,
                    style: const TextStyle(fontSize: 15, color: Color(0xFF4A3728), height: 1.87)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ── 답장 보기 ─────────────────────────────────────────────────────────────────
class LetterReplyScreen extends StatelessWidget {
  final String reply;
  final PersonModel person;
  const LetterReplyScreen({super.key, required this.reply, required this.person});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFD8D0C4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFD8D0C4),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Color(0xFF4A3728), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('하늘에서 온 편지',
            style: TextStyle(color: Color(0xFF4A3728),
                fontWeight: FontWeight.w600, fontSize: 16)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
        child: Column(children: [
          // 헤더
          Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('🌤️', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 10),
            Text('${person.name}의 편지',
                style: const TextStyle(fontSize: 14, color: Color(0xFF7A6652),
                    fontStyle: FontStyle.italic)),
          ]),
          const SizedBox(height: 28),

          // 편지지
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFFAF3E4),
              borderRadius: BorderRadius.circular(3),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.12),
                    blurRadius: 10, offset: const Offset(2, 4)),
                BoxShadow(color: Colors.black.withOpacity(0.05),
                    blurRadius: 3, offset: const Offset(0, 1)),
              ],
            ),
            child: CustomPaint(
              painter: const _LinedPaperPainter(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 28, 28, 44),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5EDD8),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('From. ${person.name}',
                        style: const TextStyle(fontSize: 12,
                            fontWeight: FontWeight.w600, color: Color(0xFFB8965A))),
                  ),
                  const SizedBox(height: 22),
                  Text(reply,
                      style: const TextStyle(
                          fontSize: 15, color: Color(0xFF4A3728), height: 1.87)),
                ]),
              ),
            ),
          ),

          const SizedBox(height: 28),
          const Text('편지를 닫으면 꽃병이 다시 비워져요.',
              style: TextStyle(fontSize: 13, color: Color(0xFF8A7B6A))),
        ]),
      ),
    );
  }
}
