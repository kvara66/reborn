import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_state.dart';

class FarewellScreen extends StatefulWidget {
  final PersonModel person;
  final Map<String, dynamic>? firestoreData;
  const FarewellScreen({super.key, required this.person, this.firestoreData});

  @override
  State<FarewellScreen> createState() => _FarewellScreenState();
}

class _FarewellScreenState extends State<FarewellScreen>
    with TickerProviderStateMixin {
  final _msgCtrl = TextEditingController();
  bool _sent = false;
  bool _sending = false;

  late AnimationController _ascendCtrl;
  late AnimationController _particleCtrl;
  late Animation<double> _ascendAnim;
  late Animation<double> _fadeAnim;
  late Animation<double> _opacityAnim;

  static const _bg1 = Color(0xFFF5F0E8);
  static const _bg2 = Color(0xFFFDFAF4);
  static const _bg3 = Color(0xFFF0EBE0);
  static const _cream = Color(0xFF2C1E14);
  static const _gold  = Color(0xFFB8894A);
  static const _muted = Color(0xFF8A7B6A);
  static const _card  = Color(0xFFFFFFFF);
  static const _border = Color(0xFFD9CDB8);

  @override
  void initState() {
    super.initState();
    _ascendCtrl = AnimationController(
      vsync: this, duration: const Duration(seconds: 4),
    );
    _particleCtrl = AnimationController(
      vsync: this, duration: const Duration(seconds: 2),
    )..repeat();

    _ascendAnim = Tween<double>(begin: 0, end: -350).animate(
      CurvedAnimation(parent: _ascendCtrl, curve: Curves.easeIn),
    );
    _fadeAnim = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(parent: _ascendCtrl, curve: const Interval(0.5, 1.0)),
    );
    _opacityAnim = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _ascendCtrl,
          curve: const Interval(0.0, 0.3, curve: Curves.easeIn)),
    );
  }

  @override
  void dispose() {
    _ascendCtrl.dispose();
    _particleCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _farewell() async {
    if (_sending) return;
    setState(() => _sending = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(widget.person.id)
            .update({
          'archived': true,
          'farewellMessage': _msgCtrl.text.trim(),
          'farewellAt': FieldValue.serverTimestamp(),
        });
      }
      AppState.instance.setArchived(widget.person.id);
      setState(() { _sent = true; _sending = false; });
      _ascendCtrl.forward();

      await Future.delayed(const Duration(seconds: 4));
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (_) {
      if (mounted) setState(() => _sending = false);
    }
  }

  String get _name => widget.person.name;
  String get _relation =>
      widget.firestoreData?['relation'] as String? ?? widget.person.relation;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg1,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bg2, _bg1, _bg3],
          ),
        ),
        child: _sent ? _buildAscendAnimation() : _buildForm(),
      ),
    );
  }

  // ── 작별 폼 ──────────────────────────────────────────────
  Widget _buildForm() {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
        child: Column(children: [
          // 뒤로
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.chevron_left_rounded, color: _muted, size: 20),
                Text('돌아가기',
                    style: TextStyle(fontSize: 13, color: _muted.withOpacity(0.8))),
              ]),
            ),
          ),
          const SizedBox(height: 48),

          // 고인 이니셜
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: _gold.withOpacity(0.4), width: 1),
              color: _card,
            ),
            child: Center(
              child: Text(
                _name.isNotEmpty ? _name[0] : '?',
                style: const TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w300, color: _cream),
              ),
            ),
          ),
          const SizedBox(height: 20),

          Text(
            _name,
            style: const TextStyle(
                fontSize: 20, fontWeight: FontWeight.w600,
                color: _cream, letterSpacing: 2),
          ),
          if (_relation.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(_relation,
                style: TextStyle(fontSize: 13, color: _muted, letterSpacing: 1)),
          ],
          const SizedBox(height: 6),
          Container(width: 32, height: 1, color: _gold.withOpacity(0.35)),
          const SizedBox(height: 6),
          Text(
            '하늘로 돌려보내드립니다',
            style: TextStyle(
                fontSize: 13, color: _muted.withOpacity(0.8), letterSpacing: 1.5),
          ),

          const SizedBox(height: 40),

          // 마지막 말씀
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('마지막으로 전하고 싶은 말씀',
                  style: TextStyle(
                      fontSize: 11, color: _muted, letterSpacing: 1,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 14),
              TextField(
                controller: _msgCtrl,
                maxLines: 7,
                style: TextStyle(
                    color: _cream.withOpacity(0.85), fontSize: 15, height: 1.7),
                decoration: InputDecoration(
                  hintText: '$_name 님께 전하고 싶은 말씀을 적어주세요.',
                  hintStyle: TextStyle(color: _muted.withOpacity(0.5), fontSize: 14),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ]),
          ),
          const SizedBox(height: 24),

          // 안내
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Column(children: [
              _infoRow(Icons.bookmark_border_rounded,
                  '그동안 나누신 기억과 답변은 영원히 보존됩니다'),
              const SizedBox(height: 12),
              _infoRow(Icons.lock_outline_rounded,
                  '보내드린 후에는 새로운 대화를 나눌 수 없습니다'),
              const SizedBox(height: 12),
              _infoRow(Icons.star_border_rounded,
                  '연락처에 별도 표시되어 소중한 인연이 기억됩니다'),
            ]),
          ),
          const SizedBox(height: 36),

          // 작별 버튼
          GestureDetector(
            onTap: _showConfirmDialog,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 17),
              decoration: BoxDecoration(
                border: Border.all(color: _gold.withOpacity(0.6), width: 1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: _sending
                  ? Center(
                      child: SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(
                            color: _gold, strokeWidth: 1.5),
                      ),
                    )
                  : Text(
                      '작별을 고합니다',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: _gold.withOpacity(0.9), fontSize: 15,
                          fontWeight: FontWeight.w400, letterSpacing: 2),
                    ),
            ),
          ),
        ]),
      ),
    );
  }

  void _showConfirmDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: _border)),
        title: Text(
          '마지막 인사를 드리시겠습니까',
          style: const TextStyle(
              color: _cream, fontWeight: FontWeight.w500,
              fontSize: 16, letterSpacing: 0.5),
        ),
        content: Text(
          '$_name 님을 하늘로 돌려보내드립니다.\n\n그동안의 소중한 기억은 영원히 남아 있을 것입니다.',
          style: TextStyle(color: _muted, height: 1.7, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('잠시 더 함께하겠습니다',
                style: TextStyle(color: _muted.withOpacity(0.7), fontSize: 13)),
          ),
          TextButton(
            onPressed: () { Navigator.pop(context); _farewell(); },
            child: Text('작별을 고합니다',
                style: TextStyle(
                    color: _gold.withOpacity(0.9),
                    fontSize: 13, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }

  // ── 하늘로 올라가는 애니메이션 ────────────────────────────
  Widget _buildAscendAnimation() {
    return Stack(children: [
      // 은은한 파티클
      ...List.generate(18, (i) => _AscendParticle(index: i, ctrl: _particleCtrl)),

      // 중앙 아바타 상승
      AnimatedBuilder(
        animation: _ascendCtrl,
        builder: (_, __) {
          return Center(
            child: FadeTransition(
              opacity: _fadeAnim,
              child: Transform.translate(
                offset: Offset(0, _ascendAnim.value),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 88, height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: _gold.withOpacity(0.3 + _opacityAnim.value * 0.4),
                          width: 1),
                      color: _card,
                    ),
                    child: Center(
                      child: Text(
                        widget.person.initial,
                        style: const TextStyle(
                            fontSize: 34, fontWeight: FontWeight.w300,
                            color: _cream),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(_name,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w300,
                          color: _cream, letterSpacing: 2)),
                  const SizedBox(height: 8),
                  Text('하늘로 돌아가고 계십니다',
                      style: TextStyle(
                          fontSize: 13, color: _muted.withOpacity(0.7),
                          letterSpacing: 1)),
                ]),
              ),
            ),
          );
        },
      ),
    ]);
  }

  Widget _infoRow(IconData icon, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: _muted.withOpacity(0.6), size: 15),
      const SizedBox(width: 10),
      Expanded(
        child: Text(text,
            style: TextStyle(
                fontSize: 12, color: _muted.withOpacity(0.7), height: 1.5)),
      ),
    ],
  );
}

// ── 상승 파티클 ──────────────────────────────────────────────
class _AscendParticle extends StatelessWidget {
  final int index;
  final AnimationController ctrl;
  const _AscendParticle({required this.index, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final rng = Random(index * 17 + 3);
    final x = rng.nextDouble() * MediaQuery.of(context).size.width;
    final startY = MediaQuery.of(context).size.height * (0.4 + rng.nextDouble() * 0.5);
    final size = 1.0 + rng.nextDouble() * 2.0;
    final delay = rng.nextDouble();
    final baseOpacity = 0.25 + rng.nextDouble() * 0.35;

    return Positioned(
      left: x, top: startY,
      child: AnimatedBuilder(
        animation: ctrl,
        builder: (_, __) {
          final t = ((ctrl.value + delay) % 1.0);
          final opacity = (sin(t * pi) * baseOpacity).clamp(0.0, 1.0);
          return Opacity(
            opacity: opacity,
            child: Container(
              width: size, height: size,
              decoration: BoxDecoration(
                color: const Color(0xFFD4A45A),
                shape: BoxShape.circle,
              ),
            ),
          );
        },
      ),
    );
  }
}
