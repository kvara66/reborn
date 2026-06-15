import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_state.dart';
import 'config.dart';

// ── 오늘의 질문 30개 목록 ──────────────────────────────────────────────────────
const _kDailyQuestions = [
  '고인이 생전에 가장 좋아하던 음식이나 함께 자주 먹었던 메뉴는 무엇인가요?',
  '고인이 평소에 가장 좋아하던 계절이나 날씨는 언제인가요?',
  '고인이 평소에 자주 듣던 노래나, 들으면 고인이 바로 떠오르는 음악이 있나요?',
  '고인이 유독 좋아하던 색깔이나, 고인의 분위기와 가장 잘 어울렸던 색은 무엇인가요?',
  '고인이 가장 소중하게 아끼고 손때를 묻혔던 물건이나 소지품은 무엇인가요?',
  '고인이 일상에서 작은 행복을 느끼던 순간은 언제였나요?',
  '고인을 생각하면 가장 먼저 떠오르는 특유의 미소나 표정은 어떤 모습인가요?',
  '고인이 평소에 가장 자주 쓰던 말버릇이나 다정한 표현이 있나요?',
  '고인이 외출할 때 좋아하던 옷차림이나 그 분만의 스타일이 기억나시나요?',
  '고인이 주변 사람들에게 마음이나 애정을 표현하던 그 분만의 방식은 무엇이었나요?',
  '고인이 하루 중 가장 평온하고 행복해 보이던 시간은 언제였나요?',
  '고인이 평소에 다른 사람을 대할 때 보여주었던 따뜻한 성품이나 행동이 있나요?',
  '고인이 살아오면서 가장 자랑스럽게 여기거나 열정을 쏟았던 일은 무엇인가요?',
  '고인이 평소에 자주 해주던 조언, 혹은 고인의 삶을 통해 배운 가장 큰 지혜는 무엇인가요?',
  '고인이 힘들거나 지칠 때 그것을 묵묵히 이겨내던 그 분만의 방법이 있었나요?',
  '고인이 생전에 "참 좋다"라며 감탄하고 좋아하던 풍경이나 장소는 어디인가요?',
  '고인의 젊은 날이나 과거의 기억 중, 들었을 때 가장 인상 깊었던 이야기가 있나요?',
  '고인과 함께 갔던 여행지나 나들이 장소 중 가장 기억에 남는 곳은 어디인가요?',
  '고인과 함께 보낸 시간 중, 생각하면 가슴이 가장 따뜻해지는 최고의 순간은 언제인가요?',
  '고인이 나를 위해 만들어주었거나 선물해 주었던 것 중 가장 그리운 것은 무엇인가요?',
  '고인과 나누었던 수많은 대화 중, 지금도 마음속에 가장 깊이 남아있는 한마디는 무엇인가요?',
  '고인과 함께 소리 내어 웃었던 가장 유쾌하고 즐거웠던 기억은 무엇인가요?',
  '고인에게 미처 다 전하지 못해 마음 한구석에 남아있는 고마움이나 미안함이 있나요?',
  '지금 고인을 하나의 단어나 문장으로 표현한다면 어떻게 기억하고 싶으신가요?',
  '고인이 내 삶에 남겨준 가장 큰 사랑이나 변화는 무엇이라고 생각하시나요?',
  '고인이 없는 지금도, 나에게 여전히 위로와 용기를 주는 고인과의 기억은 무엇인가요?',
  '고인이 남긴 흔적(사진, 글, 물건 등) 중에서 마주할 때마다 가장 마음이 뭉클해지는 것은 무엇인가요?',
  '꿈에서 고인을 다시 만난다면, 가장 먼저 함께 하고 싶은 일은 무엇인가요?',
  '고인이 지금 나의 모습을 본다면 어떤 말을 건넸을 것 같나요?',
  '오늘 고인에게 마음속으로 꼭 전하고 싶은 짧은 안부 인사는 무엇인가요?',
];

String getTodaysQuestion({DateTime? registeredAt, int answerCount = 0}) {
  final base = registeredAt ?? DateTime(2025, 1, 1);
  final daysSince = DateTime.now().difference(base).inDays.clamp(0, double.maxFinite.toInt());
  return _kDailyQuestions[(daysSince + answerCount) % _kDailyQuestions.length];
}

int getTodaysQuestionIndex({DateTime? registeredAt, int answerCount = 0}) {
  final base = registeredAt ?? DateTime(2025, 1, 1);
  return (DateTime.now().difference(base).inDays.clamp(0, double.maxFinite.toInt()) + answerCount) % _kDailyQuestions.length;
}

// ── Design tokens ─────────────────────────────────────────────────────────────
const _bg      = Color(0xFFF5F0E8);
const _border  = Color(0xFFD9CDB8);
const _divider = Color(0xFFD9CDB8);
const _blue50  = Color(0xFFF0E8D5);
const _blue100 = Color(0xFFE8D9BC);
const _blue200 = Color(0xFFD9C9A0);
const _blue400 = Color(0xFFB8965A);
const _blue500 = Color(0xFF2D3A5C);
const _s400    = Color(0xFF8A7B6A);
const _s500    = Color(0xFF7A6652);
const _s600    = Color(0xFF5C4A3A);
const _s700    = Color(0xFF4A3728);
const _s800    = Color(0xFF2C1E14);

// ── 이미지 선택 헬퍼 ─────────────────────────────────────────────────────────
// ── Shared widgets ────────────────────────────────────────────────────────────
class _Avatar extends StatelessWidget {
  final PersonModel person;
  final double size;
  const _Avatar({required this.person, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size, height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: person.imageBytes == null
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [person.g1, person.g2])
            : null,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.09),
            blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: person.imageBytes != null
          ? Image.memory(person.imageBytes!, fit: BoxFit.cover)
          : Center(child: Text(person.initial,
              style: TextStyle(fontSize: size * 0.38, fontWeight: FontWeight.w700, color: _s700))),
    );
  }
}

class _QuestionBanner extends StatelessWidget {
  final String? question;
  const _QuestionBanner({this.question});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_blue50, _blue100]),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _blue200),
    ),
    child: Row(
      children: [
        Container(
          width: 36, height: 36,
          decoration: const BoxDecoration(color: _blue100, shape: BoxShape.circle),
          child: const Center(child: Icon(Icons.favorite_rounded, color: _blue400, size: 16)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('오늘의 질문',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _blue400)),
            const SizedBox(height: 3),
            Text(question ?? getTodaysQuestion(),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _s600)),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded, color: _blue400, size: 18),
      ],
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  final bool answered;
  const _StatusBadge({required this.answered});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: answered ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: answered ? const Color(0xFFBBF7D0) : const Color(0xFFFDE68A)),
    ),
    child: Text(
      answered ? '완료' : '답변 대기',
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
          color: answered ? const Color(0xFF22C55E) : const Color(0xFFF59E0B)),
    ),
  );
}

// ════════════════════════════════════════════════════════════════════════════
// 화면 1 — 질문과 답변 (인물 그리드)
// ════════════════════════════════════════════════════════════════════════════
class QuestionScreen extends StatelessWidget {
  const QuestionScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: _bg, body: QuestionContent());
}

class QuestionContent extends StatefulWidget {
  const QuestionContent({super.key});

  @override
  State<QuestionContent> createState() => _QuestionContentState();
}

class _QuestionContentState extends State<QuestionContent> {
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Header ──
        Container(
          color: const Color(0xFFFDFAF4),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('질문과 답변',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: _s800)),
                SizedBox(height: 4),
                Text('고인과의 소중한 기억을 기록해보세요',
                    style: TextStyle(fontSize: 13, color: _s400)),
              ]),
              Container(
                width: 34, height: 34,
                decoration: const BoxDecoration(color: Color(0xFFD9CDB8), shape: BoxShape.circle),
                child: const Icon(Icons.edit_outlined, size: 15, color: _s400),
              ),
            ],
          ),
        ),
        // ── Body ──
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('오늘의 질문',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                        color: _s400, letterSpacing: 0.6)),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const TodayQuestionScreen())),
                  child: _QuestionBanner(
                    question: people.isNotEmpty
                        ? getTodaysQuestion(answerCount: AppState.instance.getAnswerCount(people[0].id))
                        : getTodaysQuestion(),
                  ),
                ),
                const SizedBox(height: 24),
                const Text('인물 선택',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                        color: _s400, letterSpacing: 0.6)),
                const SizedBox(height: 14),

                if (people.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDFAF4),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _border),
                    ),
                    child: const Column(children: [
                      Icon(Icons.person_add_alt_1_outlined, size: 40, color: _s400),
                      SizedBox(height: 12),
                      Text('연락처에서 인물을 추가해보세요',
                          style: TextStyle(fontSize: 14, color: _s400)),
                    ]),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.35,
                    ),
                    itemCount: people.length,
                    itemBuilder: (context, i) {
                      final p = people[i];
                      return GestureDetector(
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => PersonAnswerSummaryScreen(person: p))),
                        child: _PersonCard(person: p),
                      );
                    },
                  ),

              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── 인물 카드 ─────────────────────────────────────────────────────────────────
class _PersonCard extends StatelessWidget {
  final PersonModel person;
  const _PersonCard({required this.person});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFDFAF4),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _border),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06),
            blurRadius: 14, offset: const Offset(0, 2))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (person.imageBytes == null)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                    colors: [person.g1.withOpacity(0.22), person.g2.withOpacity(0.38)],
                  ),
                ),
              ),
            ),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 52, height: 52,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: person.imageBytes == null
                        ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                            colors: [person.g1, person.g2])
                        : null,
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1),
                        blurRadius: 6, offset: const Offset(0, 2))],
                  ),
                  child: person.imageBytes != null
                      ? Image.memory(person.imageBytes!, fit: BoxFit.cover)
                      : Center(child: Text(person.initial,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _s700))),
                ),
                const SizedBox(height: 8),
                Text(person.name,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _s700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// 화면 2 — 인물 상세 질문 (15개 항목)
// ════════════════════════════════════════════════════════════════════════════
class PersonQuestionScreen extends StatefulWidget {
  final String personId;
  const PersonQuestionScreen({super.key, required this.personId});

  @override
  State<PersonQuestionScreen> createState() => _PersonQuestionScreenState();
}

class _PersonQuestionScreenState extends State<PersonQuestionScreen> {
  static const _questions = [
    ('카카오톡이나 문자를 보낼 때 자주 쓰는 말투나 어미, 이모티콘 사용 습관이 있었나요?', '"ㅋㅋ" 자주 씀, "~해요" 체로 씀'),
    ('감정 상태에 따라 목소리 톤, 말 속도, 크기가 어떻게 달라졌나요?', '기쁠 때 목소리가 높아짐, 화날 때 말이 느려짐'),
    ('무의식적으로 자주 하던 입버릇이나 감탄사가 있었나요?', '"아이고~", "그렇지~", "어머나"'),
    ('상대방의 이야기를 들을 때 어떻게 반응하셨나요?', '고개를 끄덕이며 들음, 맞장구를 자주 침'),
    ('성향을 비유한다면 어떤 편이었나요?', '집에서 쉬는 걸 좋아하고 감성적인 편'),
    ('화가 나거나 속상할 때 어떻게 대처하셨나요?', '혼자 조용히 있음, 직접 말함, 한숨을 쉼'),
    ('일상에서의 분위기와 에너지 수준은 어떠했나요?', '항상 밝고 활기참, 조용하지만 따뜻함'),
    ('외모적 특징이나 자주 하던 행동 버릇이 있었나요?', '말할 때 손을 많이 씀'),
    ('즐겨 입던 옷 스타일이나 자주 쓰시던 향수/로션이 있었나요?', '항상 단정한 편, 꽃향기 나는 로션 쓰심'),
    ('가장 소중히 여기던 물건이나 즐겨 드시던 음식/음료가 있었나요?', '낡은 시계, 된장찌개, 믹스커피'),
    ('가족들을 부르는 호칭이 어떻게 되었나요?', '딸을 "우리 강아지", 아들을 "이 녀석"이라 부름'),
    ('주로 어떤 주제로 대화를 나누셨나요?', '건강, 날씨, 드라마, 손자손녀 이야기'),
    ('특별히 고집하거나 꼭 지키던 규칙이나 습관이 있었나요?', '밥은 꼭 같이 먹어야 한다'),
    ('자주 하시던 칭찬이나 격려의 말이 있었나요?', '"잘했어", "우리 딸 최고야"'),
    ('만났을 때나 헤어질 때 자주 하시던 말이 있었나요?', '"밥은 먹었나?", "잘 자라"'),
  ];

  late final List<TextEditingController> _controllers =
      List.generate(_questions.length, (_) => TextEditingController());

  PersonModel? get _person =>
      AppState.instance.people.where((p) => p.id == widget.personId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _loadAnswers();
  }

  @override
  void dispose() {
    for (final c in _controllers) c.dispose();
    super.dispose();
  }

  Future<void> _loadAnswers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) return;
      final snap = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(widget.personId)
          .collection('question_answers')
          .orderBy('savedAt', descending: true)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) return;
      final answers = snap.docs.first.data()['answers'] as Map<String, dynamic>? ?? {};
      for (int i = 0; i < _questions.length; i++) {
        final val = answers['q${i + 1}'];
        if (val != null && mounted) {
          _controllers[i].text = val as String;
        }
      }
    } catch (_) {}
  }

  Future<void> _saveAnswers() async {
    final answers = <String, String>{};
    for (int i = 0; i < _questions.length; i++) {
      final text = _controllers[i].text.trim();
      if (text.isNotEmpty) answers['q${i + 1}'] = text;
    }
    if (answers.isEmpty) {
      Navigator.pop(context);
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(widget.personId)
            .collection('question_answers')
            .add({
          'answers': answers,
          'savedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {}
    // RAG에도 저장
    await sendToRag(
      personId: widget.personId,
      source: 'qna_15',
      memories: answers.entries
          .map((e) => '${_questions[int.parse(e.key.substring(1)) - 1].$1}: ${e.value}')
          .toList(),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('저장되었습니다!')),
      );
      Navigator.pop(context);
    }
  }

  Future<QuerySnapshot> _loadDailyAnswers() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    if (uid.isEmpty) return FirebaseFirestore.instance.collection('_empty').get();
    return FirebaseFirestore.instance
        .collection('users').doc(uid)
        .collection('deceased').doc(widget.personId)
        .collection('daily_answers')
        .orderBy('createdAt', descending: false)
        .get();
  }

  @override
  Widget build(BuildContext context) {
    final p = _person;
    if (p == null) return const Scaffold(body: Center(child: Text('인물을 찾을 수 없습니다')));

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(children: [
          Container(
            color: const Color(0xFFFDFAF4),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(children: [
              Row(children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: const Row(children: [
                    Icon(Icons.chevron_left_rounded, color: _s400, size: 22),
                    Text('뒤로', style: TextStyle(fontSize: 13, color: _s400)),
                  ]),
                ),
                const Spacer(),
              ]),
              const SizedBox(height: 18),
              _Avatar(person: p, size: 70),
              const SizedBox(height: 10),
              Text(p.name,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _s800)),
              Text(p.relation, style: const TextStyle(fontSize: 13, color: _s400)),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 32),
              child: Column(children: [
                ...List.generate(_questions.length, (i) {
                  final (q, hint) = _questions[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDFAF4),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _border),
                        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04),
                            blurRadius: 8, offset: const Offset(0, 1))],
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Container(
                            width: 28, height: 28,
                            decoration: const BoxDecoration(color: _blue100, shape: BoxShape.circle),
                            child: Center(child: Text('${i + 1}',
                                style: const TextStyle(fontSize: 11,
                                    fontWeight: FontWeight.w700, color: _blue500))),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(q,
                              style: const TextStyle(fontSize: 13,
                                  fontWeight: FontWeight.w600, color: _s700, height: 1.5))),
                        ]),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _controllers[i],
                          minLines: 2, maxLines: null,
                          style: const TextStyle(fontSize: 14, color: _s700),
                          decoration: InputDecoration(
                            hintText: '예: $hint',
                            hintStyle: const TextStyle(color: _s400, fontSize: 13),
                            filled: true, fillColor: _bg,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: _divider)),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: _divider)),
                            focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: _blue400, width: 1.5)),
                          ),
                        ),
                      ]),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _s500,
                        side: const BorderSide(color: _divider),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: const Text('되돌아가기',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _saveAnswers,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _blue500,
                        foregroundColor: Colors.white,
                        elevation: 0, shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: const Text('저장하기',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ]),
                const SizedBox(height: 16),
                FutureBuilder<QuerySnapshot>(
                  future: _loadDailyAnswers(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const SizedBox();
                    final docs = snapshot.data!.docs;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Divider(color: Color(0xFFD9CDB8)),
                        const SizedBox(height: 8),
                        const Text('오늘의 질문 답변 기록',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _s700)),
                        const SizedBox(height: 10),
                        ...docs.map((doc) {
                          final data = doc.data() as Map<String, dynamic>;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFDFAF4),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: _border),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(data['question'] ?? '',
                                  style: const TextStyle(fontSize: 12,
                                      fontWeight: FontWeight.w600, color: _blue400)),
                              const SizedBox(height: 6),
                              Text(data['answer'] ?? '',
                                  style: const TextStyle(fontSize: 13, color: _s600)),
                            ]),
                          );
                        }),
                      ],
                    );
                  },
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// 화면 3 — 오늘의 질문 고인별 현황
// ════════════════════════════════════════════════════════════════════════════
class TodayQuestionScreen extends StatefulWidget {
  const TodayQuestionScreen({super.key});

  @override
  State<TodayQuestionScreen> createState() => _TodayQuestionScreenState();
}

class _TodayQuestionScreenState extends State<TodayQuestionScreen> {
  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_rebuild);
    _syncTodayAnswers();
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() => setState(() {});

  // 앱 재시작 후 총 답변 수 복원
  Future<void> _syncTodayAnswers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) return;
      for (final p in AppState.instance.people) {
        final snap = await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(p.id)
            .collection('daily_answers')
            .get();
        AppState.instance.setAnswerCount(p.id, snap.docs.length);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final people = AppState.instance.people.where((p) => !p.archived).toList();

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: const Color(0xFFFDFAF4),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: const Row(children: [
                    Icon(Icons.chevron_left_rounded, color: _s400, size: 22),
                    Text('뒤로', style: TextStyle(fontSize: 13, color: _s400)),
                  ]),
                ),
                const SizedBox(height: 16),
                const Text('오늘의 질문',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: _s800)),
                const SizedBox(height: 12),
                _QuestionBanner(
                  question: people.isNotEmpty
                      ? getTodaysQuestion(answerCount: AppState.instance.getAnswerCount(people[0].id))
                      : getTodaysQuestion(),
                ),
              ]),
            ),
            Expanded(
              child: people.isEmpty
                  ? const Center(
                      child: Text('연락처에 인물을 추가해보세요',
                          style: TextStyle(fontSize: 14, color: _s400)))
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: people.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final p = people[i];
                        final answerCount = AppState.instance.getAnswerCount(p.id);
                        final q = getTodaysQuestion(answerCount: answerCount);
                        return GestureDetector(
                          onTap: () async {
                            await Navigator.push(context,
                                MaterialPageRoute(builder: (_) => PersonAnswerScreen(person: p)));
                            setState(() {});
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFDFAF4),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: _border),
                              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05),
                                  blurRadius: 8, offset: const Offset(0, 1))],
                            ),
                            child: Row(children: [
                              _Avatar(person: p, size: 44),
                              const SizedBox(width: 12),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name,
                                      style: const TextStyle(fontSize: 14,
                                          fontWeight: FontWeight.w700, color: _s800)),
                                  const SizedBox(height: 3),
                                  Text(q,
                                      style: TextStyle(fontSize: 12, color: _s400),
                                      overflow: TextOverflow.ellipsis),
                                ],
                              )),
                              const SizedBox(width: 8),
                              const Icon(Icons.chevron_right_rounded, color: _s400, size: 18),
                            ]),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// 화면 4 — 고인별 개별 답변 입력
// ════════════════════════════════════════════════════════════════════════════
class PersonAnswerScreen extends StatefulWidget {
  final PersonModel person;
  const PersonAnswerScreen({super.key, required this.person});

  @override
  State<PersonAnswerScreen> createState() => _PersonAnswerScreenState();
}

class _PersonAnswerScreenState extends State<PersonAnswerScreen> {
  late TextEditingController _ctrl;
  late int _questionIndex;

  @override
  void initState() {
    super.initState();
    _questionIndex = AppState.instance.getAnswerCount(widget.person.id);
    _ctrl = TextEditingController();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() async {
    final answerText = _ctrl.text.trim();
    if (answerText.isEmpty) {
      Navigator.pop(context);
      return;
    }
    AppState.instance.saveAnswer(widget.person.id, answerText);

    final q = getTodaysQuestion(answerCount: _questionIndex);

    // RAG에도 저장
    unawaited(sendToRag(
      personId: widget.person.id,
      source: 'daily_answer',
      memories: ['오늘의 질문 답변 - $q: $answerText'],
    ));

    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(widget.person.id)
            .collection('daily_answers')
            .add({
          'question': q,
          'answer': answerText,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {}

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: const Color(0xFFFDFAF4),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: const Row(children: [
                    Icon(Icons.chevron_left_rounded, color: _s400, size: 22),
                    Text('뒤로', style: TextStyle(fontSize: 13, color: _s400)),
                  ]),
                ),
                const SizedBox(height: 18),
                Row(children: [
                  _Avatar(person: p, size: 48),
                  const SizedBox(width: 14),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('에게 전하는 말',
                        style: TextStyle(fontSize: 12, color: _s400)),
                    Text(p.name,
                        style: const TextStyle(fontSize: 18,
                            fontWeight: FontWeight.w700, color: _s800)),
                  ]),
                ]),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 24),
                child: Column(children: [
                  _QuestionBanner(question: getTodaysQuestion(answerCount: _questionIndex)),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDFAF4),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _divider),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06),
                          blurRadius: 12, offset: const Offset(0, 2))],
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      TextField(
                        controller: _ctrl,
                        minLines: 6, maxLines: null, maxLength: 500,
                        style: const TextStyle(fontSize: 14, color: _s600, height: 1.6),
                        decoration: const InputDecoration(
                          hintText: '답변을 입력해주세요...',
                          hintStyle: TextStyle(color: _s400),
                          border: InputBorder.none,
                          counterText: '',
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(height: 1, color: _border),
                      const SizedBox(height: 8),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _ctrl,
                        builder: (_, v, __) =>
                            Text('${v.text.length} / 500',
                                style: const TextStyle(fontSize: 11, color: _s400)),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              decoration: const BoxDecoration(
                  color: Color(0xFFFDFAF4), border: Border(top: BorderSide(color: _border))),
              child: Row(children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _blue500,
                      elevation: 0, shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    child: const Text('담아두기',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// 답변 모아보기 화면
// ════════════════════════════════════════════════════════════════════════════
class AnswerSummaryScreen extends StatefulWidget {
  const AnswerSummaryScreen({super.key});

  @override
  State<AnswerSummaryScreen> createState() => _AnswerSummaryScreenState();
}

class _AnswerSummaryScreenState extends State<AnswerSummaryScreen> {
  static const _green50  = Color(0xFFF0FDF4);
  static const _green100 = Color(0xFFBBF7D0);
  static const _green500 = Color(0xFF22C55E);

  // person_id → 답변 목록
  Map<String, List<Map<String, dynamic>>> _allAnswers = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_rebuild);
    _loadAllAnswers();
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() { _loadAllAnswers(); }

  Future<void> _loadAllAnswers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) { if (mounted) setState(() => _loading = false); return; }

      final result = <String, List<Map<String, dynamic>>>{};
      for (final p in AppState.instance.people) {
        final snap = await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(p.id)
            .collection('daily_answers')
            .orderBy('createdAt', descending: true)
            .get();
        result[p.id] = snap.docs.map((doc) {
          final d = doc.data();
          DateTime? dt;
          try { dt = (d['createdAt'] as dynamic).toDate(); } catch (_) {}
          return {'question': d['question'] ?? '', 'answer': d['answer'] ?? '', 'date': dt};
        }).toList();
      }
      if (mounted) setState(() { _allAnswers = result; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '';
    return '${dt.year}.${dt.month.toString().padLeft(2,'0')}.${dt.day.toString().padLeft(2,'0')}';
  }

  @override
  Widget build(BuildContext context) {
    final people = AppState.instance.people.where((p) => !p.archived).toList();
    final answered = people.where((p) => (_allAnswers[p.id]?.isNotEmpty ?? false)).toList();
    final pending  = people.where((p) => (_allAnswers[p.id]?.isEmpty ?? true)).toList();

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(children: [
          Container(
            color: const Color(0xFFFDFAF4),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Row(children: [
                  Icon(Icons.chevron_left_rounded, color: _s400, size: 22),
                  Text('뒤로', style: TextStyle(fontSize: 13, color: _s400)),
                ]),
              ),
              const SizedBox(height: 16),
              const Text('답변 모아보기',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: _s800)),
              const SizedBox(height: 4),
              Text('${answered.length}명 답변 완료 · ${pending.length}명 대기 중',
                  style: const TextStyle(fontSize: 13, color: _s400)),
            ]),
          ),
          if (people.isNotEmpty)
            Container(
              color: const Color(0xFFFDFAF4),
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: people.isEmpty ? 0 : answered.length / people.length,
                    minHeight: 8,
                    backgroundColor: const Color(0xFFD9CDB8),
                    valueColor: const AlwaysStoppedAnimation<Color>(_green500),
                  ),
                ),
                const SizedBox(height: 6),
                Text('${people.isEmpty ? 0 : (answered.length / people.length * 100).round()}% 완료',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _green500)),
              ]),
            ),
          Expanded(
            child: people.isEmpty
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: const [
                      Icon(Icons.inbox_outlined, size: 48, color: _s400),
                      SizedBox(height: 12),
                      Text('아직 인물이 없습니다', style: TextStyle(fontSize: 14, color: _s400)),
                    ]),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (answered.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(children: [
                            const Text('완료된 답변',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                                    color: _green500, letterSpacing: 0.5)),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: _green50, borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: _green100),
                              ),
                              child: Text('${answered.length}',
                                  style: const TextStyle(fontSize: 10,
                                      fontWeight: FontWeight.w700, color: _green500)),
                            ),
                          ]),
                        ),
                        ...answered.map((p) => _AnswerCard(person: p, hasAnswer: true, answers: _allAnswers[p.id] ?? [])),
                        const SizedBox(height: 20),
                      ],
                      if (pending.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(children: [
                            const Text('답변 대기',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                                    color: _s400, letterSpacing: 0.5)),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFFFDE68A)),
                              ),
                              child: Text('${pending.length}',
                                  style: const TextStyle(fontSize: 10,
                                      fontWeight: FontWeight.w700, color: Color(0xFFF59E0B))),
                            ),
                          ]),
                        ),
                        ...pending.map((p) => _AnswerCard(person: p, hasAnswer: false, answers: [])),
                      ],
                    ],
                  ),
          ),
        ]),
      ),
    );
  }
}

class _AnswerCard extends StatefulWidget {
  final PersonModel person;
  final bool hasAnswer;
  final List<Map<String, dynamic>> answers;
  const _AnswerCard({required this.person, required this.hasAnswer, required this.answers});

  @override
  State<_AnswerCard> createState() => _AnswerCardState();
}

// ════════════════════════════════════════════════════════════════════════════
// 인물별 질문 모아보기
// ════════════════════════════════════════════════════════════════════════════
class PersonAnswerSummaryScreen extends StatefulWidget {
  final PersonModel person;
  const PersonAnswerSummaryScreen({super.key, required this.person});

  @override
  State<PersonAnswerSummaryScreen> createState() => _PersonAnswerSummaryScreenState();
}

class _PersonAnswerSummaryScreenState extends State<PersonAnswerSummaryScreen> {
  List<Map<String, dynamic>> _dailyAnswers = [];
  Map<String, String> _qaAnswers = {};
  bool _loading = true;

  static const _questions15 = [
    '카카오톡이나 문자를 보낼 때 자주 쓰는 말투나 어미, 이모티콘 사용 습관이 있었나요?',
    '감정 상태에 따라 목소리 톤, 말 속도, 크기가 어떻게 달라졌나요?',
    '무의식적으로 자주 하던 입버릇이나 감탄사가 있었나요?',
    '상대방의 이야기를 들을 때 어떻게 반응하셨나요?',
    '성향을 비유한다면 어떤 편이었나요?',
    '화가 나거나 속상할 때 어떻게 대처하셨나요?',
    '일상에서의 분위기와 에너지 수준은 어떠했나요?',
    '외모적 특징이나 자주 하던 행동 버릇이 있었나요?',
    '즐겨 입던 옷 스타일이나 자주 쓰시던 향수/로션이 있었나요?',
    '가장 소중히 여기던 물건이나 즐겨 드시던 음식/음료가 있었나요?',
    '가족들을 부르는 호칭이 어떻게 되었나요?',
    '주로 어떤 주제로 대화를 나누셨나요?',
    '특별히 고집하거나 꼭 지키던 규칙이나 습관이 있었나요?',
    '자주 하시던 칭찬이나 격려의 말이 있었나요?',
    '만났을 때나 헤어질 때 자주 하시던 말이 있었나요?',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    if (uid.isEmpty) { setState(() => _loading = false); return; }

    try {
      final pid = widget.person.id;

      // 오늘의 질문 답변 기록
      final dailySnap = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(pid)
          .collection('daily_answers')
          .orderBy('createdAt', descending: true)
          .get();

      // 15개 질문 최신 답변
      final qaSnap = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(pid)
          .collection('question_answers')
          .orderBy('savedAt', descending: true)
          .limit(1)
          .get();

      final daily = dailySnap.docs.map((doc) {
        final d = doc.data();
        DateTime? dt;
        try { dt = (d['createdAt'] as dynamic).toDate(); } catch (_) {}
        return {'question': d['question'] ?? '', 'answer': d['answer'] ?? '', 'date': dt};
      }).toList();

      final qa = <String, String>{};
      if (qaSnap.docs.isNotEmpty) {
        final answers = qaSnap.docs.first.data()['answers'] as Map<String, dynamic>? ?? {};
        answers.forEach((k, v) { qa[k] = v as String; });
      }

      if (mounted) setState(() { _dailyAnswers = daily; _qaAnswers = qa; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '';
    return '${dt.year}.${dt.month.toString().padLeft(2,'0')}.${dt.day.toString().padLeft(2,'0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    final hasDaily = _dailyAnswers.isNotEmpty;
    final hasQa = _qaAnswers.isNotEmpty;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(children: [
          Container(
            color: const Color(0xFFFDFAF4),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(children: [
              Row(children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: const Row(children: [
                    Icon(Icons.chevron_left_rounded, color: _s400, size: 22),
                    Text('뒤로', style: TextStyle(fontSize: 13, color: _s400)),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              _Avatar(person: p, size: 70),
              const SizedBox(height: 10),
              Text(p.name,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _s800)),
              Text(p.relation, style: const TextStyle(fontSize: 13, color: _s400)),
              const SizedBox(height: 4),
              Text(
                '${(hasDaily ? _dailyAnswers.length : 0) + (hasQa ? _qaAnswers.length : 0)}개의 기록이 있어요',
                style: const TextStyle(fontSize: 12, color: _blue400),
              ),
            ]),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : (!hasDaily && !hasQa)
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.inbox_outlined, size: 48, color: _s400),
                      const SizedBox(height: 12),
                      Text('${p.name}에 대한 기록이 아직 없어요.',
                          style: const TextStyle(fontSize: 14, color: _s400)),
                      const SizedBox(height: 4),
                      const Text('오늘의 질문에 답변해보세요.',
                          style: TextStyle(fontSize: 13, color: _s400)),
                    ]),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // 오늘의 질문 답변 기록
                      if (hasDaily) ...[
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: Text('오늘의 질문 답변',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                                  color: _s400, letterSpacing: 0.6)),
                        ),
                        ..._dailyAnswers.map((a) => Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDFAF4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _border),
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04),
                                blurRadius: 8, offset: const Offset(0, 1))],
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: _blue50, borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: _blue200),
                                ),
                                child: Text(_formatDate(a['date'] as DateTime?),
                                    style: const TextStyle(fontSize: 10,
                                        color: _blue500, fontWeight: FontWeight.w600)),
                              ),
                            ]),
                            const SizedBox(height: 6),
                            Text(a['question'] as String,
                                style: const TextStyle(fontSize: 13,
                                    fontWeight: FontWeight.w600, color: _s600)),
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _bg, borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _border),
                              ),
                              child: Text(a['answer'] as String,
                                  style: const TextStyle(fontSize: 13, color: _s700, height: 1.4)),
                            ),
                          ]),
                        )),
                        const SizedBox(height: 16),
                      ],

                      // 15개 질문 답변
                      if (hasQa) ...[
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: Text('기본 질문 답변',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                                  color: _s400, letterSpacing: 0.6)),
                        ),
                        ...List.generate(_questions15.length, (i) {
                          final key = 'q${i + 1}';
                          final answer = _qaAnswers[key];
                          if (answer == null || answer.isEmpty) return const SizedBox();
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFDFAF4),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: _border),
                              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04),
                                  blurRadius: 8, offset: const Offset(0, 1))],
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_questions15[i],
                                  style: const TextStyle(fontSize: 13,
                                      fontWeight: FontWeight.w600, color: _s600)),
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: _bg, borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: _border),
                                ),
                                child: Text(answer,
                                    style: const TextStyle(fontSize: 13, color: _s700, height: 1.4)),
                              ),
                            ]),
                          );
                        }),
                      ],
                    ],
                  ),
          ),
        ]),
      ),
    );
  }
}

class _AnswerCardState extends State<_AnswerCard> {
  bool _expanded = false;

  String _formatDate(DateTime? dt) {
    if (dt == null) return '';
    return '${dt.month}/${dt.day}';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.hasAnswer
          ? () => setState(() => _expanded = !_expanded)
          : () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => PersonAnswerScreen(person: widget.person))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFDFAF4),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: widget.hasAnswer ? const Color(0xFFBBF7D0) : const Color(0xFFD9CDB8)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04),
              blurRadius: 8, offset: const Offset(0, 1))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _Avatar(person: widget.person, size: 36),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.person.name,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _s800)),
              Text(widget.hasAnswer ? '답변 ${widget.answers.length}개 저장됨' : '아직 답변이 없어요',
                  style: const TextStyle(fontSize: 11, color: _s400)),
            ])),
            _StatusBadge(answered: widget.hasAnswer),
            if (widget.hasAnswer)
              Icon(_expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  color: _s400, size: 18),
          ]),

          // 펼치면 전체 답변 기록
          if (_expanded) ...[
            const SizedBox(height: 12),
            const Divider(color: _border),
            const SizedBox(height: 8),
            ...widget.answers.map((a) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _blue50, borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _blue200),
                    ),
                    child: Text(_formatDate(a['date'] as DateTime?),
                        style: const TextStyle(fontSize: 10, color: _blue500, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(a['question'] as String,
                      style: const TextStyle(fontSize: 12, color: _s600, fontWeight: FontWeight.w500),
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _bg, borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Text(a['answer'] as String,
                      style: const TextStyle(fontSize: 13, color: _s700, height: 1.4)),
                ),
              ]),
            )),
            GestureDetector(
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => PersonAnswerScreen(person: widget.person))),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _blue50, borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _blue200),
                ),
                child: const Center(child: Text('오늘 답변하기',
                    style: TextStyle(fontSize: 13, color: _blue500, fontWeight: FontWeight.w600))),
              ),
            ),
          ] else if (!widget.hasAnswer) ...[
            const SizedBox(height: 10),
            const Text('탭해서 오늘의 질문에 답변해보세요.',
                style: TextStyle(fontSize: 12, color: _s400)),
          ],
        ]),
      ),
    );
  }
}
