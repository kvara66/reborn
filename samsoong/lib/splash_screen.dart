import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login_screen.dart';
import 'contact_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {

  late AnimationController _moonCtrl;   // 달 그려지기
  late AnimationController _starCtrl;   // 별 반짝임
  late AnimationController _logoCtrl;   // 로고 페이드인
  late AnimationController _glowCtrl;   // 달빛 글로우 pulse

  late Animation<double> _moonDraw;
  late Animation<double> _logoFade;
  late Animation<double> _logoSlide;
  late Animation<double> _glowPulse;

  @override
  void initState() {
    super.initState();

    _moonCtrl  = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
    _starCtrl  = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
    _logoCtrl  = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _glowCtrl  = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000))..repeat(reverse: true);

    _moonDraw  = CurvedAnimation(parent: _moonCtrl, curve: Curves.easeInOut);
    _logoFade  = CurvedAnimation(parent: _logoCtrl, curve: Curves.easeIn);
    _logoSlide = Tween<double>(begin: 18, end: 0)
        .animate(CurvedAnimation(parent: _logoCtrl, curve: Curves.easeOut));
    _glowPulse = Tween<double>(begin: 0.35, end: 0.65)
        .animate(CurvedAnimation(parent: _glowCtrl, curve: Curves.easeInOut));

    _startSequence();
  }

  Future<void> _startSequence() async {
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _moonCtrl.forward();

    await Future.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    _logoCtrl.forward();

    await Future.delayed(const Duration(milliseconds: 1800));
    if (!mounted) return;
    _navigate();
  }

  Future<void> _navigate() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid');
    if (!mounted) return;
    Navigator.pushReplacement(context, PageRouteBuilder(
      pageBuilder: (_, __, ___) => uid != null && uid.isNotEmpty
          ? const ContactScreen()
          : const LoginScreen(),
      transitionDuration: const Duration(milliseconds: 700),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
    ));
  }

  @override
  void dispose() {
    _moonCtrl.dispose();
    _starCtrl.dispose();
    _logoCtrl.dispose();
    _glowCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0A0704),
              Color(0xFF16100A),
              Color(0xFF1E160E),
              Color(0xFF0E0A06),
            ],
            stops: [0.0, 0.35, 0.70, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // ── 배경 별들 ────────────────────────────────────────
            ...List.generate(45, (i) => _WarmStar(index: i, ctrl: _starCtrl)),

            // ── 달빛 글로우 (배경) ───────────────────────────────
            AnimatedBuilder(
              animation: _glowCtrl,
              builder: (_, __) {
                return Positioned(
                  top: size.height * 0.18,
                  left: 0, right: 0,
                  child: Center(
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFD4A45A).withOpacity(_glowPulse.value * 0.25),
                            blurRadius: 80,
                            spreadRadius: 30,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),

            // ── 달 (붓으로 그리는 원) ────────────────────────────
            Positioned(
              top: size.height * 0.14,
              left: 0, right: 0,
              child: Center(
                child: AnimatedBuilder(
                  animation: _moonDraw,
                  builder: (_, __) {
                    return CustomPaint(
                      size: const Size(96, 96),
                      painter: _MoonPainter(progress: _moonDraw.value),
                    );
                  },
                ),
              ),
            ),

            // ── 로고 + 태그라인 ──────────────────────────────────
            AnimatedBuilder(
              animation: _logoCtrl,
              builder: (_, __) {
                return Positioned(
                  bottom: size.height * 0.22,
                  left: 0, right: 0,
                  child: Opacity(
                    opacity: _logoFade.value,
                    child: Transform.translate(
                      offset: Offset(0, _logoSlide.value),
                      child: Column(children: [
                        // RE:Born 로고
                        RichText(
                          textAlign: TextAlign.center,
                          text: const TextSpan(
                            children: [
                              TextSpan(
                                text: 'RE:',
                                style: TextStyle(
                                  color: Color(0xFFE8C87A),
                                  fontSize: 38,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2,
                                ),
                              ),
                              TextSpan(
                                text: 'Born',
                                style: TextStyle(
                                  color: Color(0xFFF5EDD8),
                                  fontSize: 38,
                                  fontWeight: FontWeight.w300,
                                  letterSpacing: 3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        // 구분선
                        Container(
                          width: 40,
                          height: 1,
                          color: const Color(0xFFD4A45A).withOpacity(0.5),
                        ),
                        const SizedBox(height: 10),
                        // 태그라인
                        Text(
                          '소중한 기억과 다시 만나다',
                          style: TextStyle(
                            color: const Color(0xFFF5EDD8).withOpacity(0.55),
                            fontSize: 13,
                            fontWeight: FontWeight.w300,
                            letterSpacing: 2.0,
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ── 달 (붓터치 원) ─────────────────────────────────────────
class _MoonPainter extends CustomPainter {
  final double progress;
  const _MoonPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width / 2 - 4;

    // 외곽 글로우
    final glowPaint = Paint()
      ..color = const Color(0xFFD4A45A).withOpacity(progress * 0.18)
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
    canvas.drawCircle(Offset(cx, cy), radius + 12, glowPaint);

    // 달 호 (붓으로 그리는 느낌)
    final arcPaint = Paint()
      ..color = Color.lerp(
          const Color(0xFFD4A45A), const Color(0xFFF0DCA8), progress)!
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    final sweepAngle = 2 * pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: radius),
      -pi / 2,
      sweepAngle,
      false,
      arcPaint,
    );

    // 다 그려지면 속이 약간 채워짐 (달빛 효과)
    if (progress > 0.85) {
      final fillOpacity = ((progress - 0.85) / 0.15).clamp(0.0, 1.0);
      final fillPaint = Paint()
        ..color = const Color(0xFFD4A45A).withOpacity(fillOpacity * 0.08)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(cx, cy), radius, fillPaint);
    }

    // 달 중심 작은 빛점
    if (progress > 0.6) {
      final dotOpacity = ((progress - 0.6) / 0.4).clamp(0.0, 1.0);
      final dotPaint = Paint()
        ..color = const Color(0xFFF0DCA8).withOpacity(dotOpacity * 0.9)
        ..style = PaintingStyle.fill
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      canvas.drawCircle(Offset(cx, cy), 3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_MoonPainter old) => old.progress != progress;
}

// ── 따뜻한 별 파티클 ───────────────────────────────────────
class _WarmStar extends StatelessWidget {
  final int index;
  final AnimationController ctrl;
  const _WarmStar({required this.index, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final rng = Random(index * 11 + 7);
    final x = rng.nextDouble() * MediaQuery.of(context).size.width;
    final y = rng.nextDouble() * MediaQuery.of(context).size.height * 0.85;
    final size = 0.8 + rng.nextDouble() * 2.2;
    final delay = rng.nextDouble();
    final baseOpacity = 0.25 + rng.nextDouble() * 0.55;

    // 별 색상: 따뜻한 호박빛 ~ 연한 크림
    final colorT = rng.nextDouble();
    final starColor = Color.lerp(
      const Color(0xFFE8C87A),
      const Color(0xFFF5EDD8),
      colorT,
    )!;

    return Positioned(
      left: x, top: y,
      child: AnimatedBuilder(
        animation: ctrl,
        builder: (_, __) {
          final t = ((ctrl.value + delay) % 1.0);
          final opacity = (sin(t * pi) * baseOpacity).clamp(0.04, 1.0);
          return Opacity(
            opacity: opacity,
            child: Container(
              width: size, height: size,
              decoration: BoxDecoration(
                color: starColor,
                shape: BoxShape.circle,
                boxShadow: size > 2.0
                    ? [BoxShadow(
                        color: starColor.withOpacity(0.6),
                        blurRadius: 4,
                      )]
                    : null,
              ),
            ),
          );
        },
      ),
    );
  }
}
