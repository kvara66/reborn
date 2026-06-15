import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'question.dart';
import 'letter.dart';
import 'setting.dart';
import 'call_log.dart';
import 'summon_screen.dart';
import 'app_state.dart';
import 'call_screen.dart';
import 'config.dart';
import 'farewell_screen.dart';

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _selectedNavIndex = 0;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  String _contactSearchQuery = '';

  final List<String> _navTitles = ['인연', '기록', '우편함', '설정'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: 0);
    _tabController.addListener(_rebuild);
    AppState.instance.addListener(_rebuild);
    _loadFromFirestore();
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_rebuild);
    _tabController.removeListener(_rebuild);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  Future<void> _loadFromFirestore() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid');
    if (uid == null) return;
    final snap = await FirebaseFirestore.instance
        .collection('users').doc(uid).collection('deceased')
        .orderBy('createdAt', descending: false).get();

    final today = DateTime.now().toIso8601String().substring(0, 10);

    for (final doc in snap.docs) {
      final data = doc.data();
      AppState.instance.addPersonFromFirestore(
        doc.id,
        data['name'] as String? ?? '',
        data['relation'] as String? ?? '',
        archived: data['archived'] == true,
      );

      // 고인 사진 로드 (faceStorageUrl 또는 serverFaceUrl)
      String faceUrl = data['faceStorageUrl'] as String? ?? '';
      if (faceUrl.isEmpty) faceUrl = data['serverFaceUrl'] as String? ?? '';
      if (faceUrl.isNotEmpty) {
        try {
          final resp = await http.get(Uri.parse(faceUrl));
          if (resp.statusCode == 200) {
            AppState.instance.updatePersonImage(doc.id, resp.bodyBytes);
          }
        } catch (_) {}
      }

      // 오늘 답변 로드 → AppState에 복원
      try {
        final answerSnap = await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(doc.id)
            .collection('daily_answers')
            .orderBy('createdAt', descending: true)
            .limit(1)
            .get();
        if (answerSnap.docs.isNotEmpty) {
          final d = answerSnap.docs.first.data();
          final ts = d['createdAt'] as Timestamp?;
          if (ts != null) {
            final dateStr = ts.toDate().toIso8601String().substring(0, 10);
            if (dateStr == today) {
              AppState.instance.saveAnswer(doc.id, d['answer'] as String? ?? '');
            }
          }
        }
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F0E8),
      appBar: _isSearching && _selectedNavIndex == 0
          ? _buildSearchAppBar()
          : _selectedNavIndex == 0 && _tabController.index == 2
          ? AppBar(
              backgroundColor: const Color(0xFFFDFAF4),
              elevation: 0,
              centerTitle: true,
              automaticallyImplyLeading: false,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF2C1E14), size: 20),
                onPressed: () => _tabController.animateTo(0),
              ),
              title: const Text('설정',
                  style: TextStyle(
                      color: Color(0xFF2C1E14),
                      fontSize: 16,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700)),
            )
          : _selectedNavIndex == 0
          ? _buildContactAppBar()
          : _selectedNavIndex == 3
          ? AppBar(
              backgroundColor: const Color(0xFFFDFAF4),
              elevation: 0,
              automaticallyImplyLeading: false,
            )
          : AppBar(
              backgroundColor: const Color(0xFFFDFAF4),
              elevation: 0,
              centerTitle: true,
              automaticallyImplyLeading: false,
              title: Text(
                _navTitles[_selectedNavIndex],
                style: const TextStyle(
                  color: Color(0xFF2C1E14),
                  fontSize: 16,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
      body: (_isSearching && _selectedNavIndex == 0)
          ? _buildSearchResults()
          : IndexedStack(
        index: _selectedNavIndex,
        children: [
          TabBarView(
            controller: _tabController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _buildEmptyTab(),
              _buildSummonTab(),
              SettingContent(),
            ],
          ),
          QuestionContent(),
          const LetterContent(),
          SettingContent(),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  PreferredSizeWidget _buildSearchAppBar() {
    return AppBar(
      backgroundColor: const Color(0xFFFDFAF4),
      elevation: 0,
      automaticallyImplyLeading: false,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Color(0xFF2C1E14)),
        onPressed: () {
          setState(() {
            _isSearching = false;
            _searchController.clear();
            _contactSearchQuery = '';
          });
        },
      ),
      title: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: (v) => setState(() => _contactSearchQuery = v),
        decoration: InputDecoration(
          hintText: '검색',
          hintStyle: const TextStyle(color: Color(0xFF8F9098), fontSize: 16, fontFamily: 'Inter'),
          border: InputBorder.none,
          filled: true,
          fillColor: const Color(0xFFEDE7D8),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
        ),
        style: const TextStyle(color: Color(0xFF2C1E14), fontSize: 16, fontFamily: 'Inter'),
      ),
    );
  }

  PreferredSizeWidget _buildContactAppBar() {
    return AppBar(
      backgroundColor: const Color(0xFFFDFAF4),
      elevation: 0,
      centerTitle: true,
      automaticallyImplyLeading: false,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(52),
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFEDE7D8),
            borderRadius: BorderRadius.circular(16),
          ),
          child: TabBar(
            controller: _tabController,
            indicator: BoxDecoration(color: const Color(0x892D3A5C), borderRadius: BorderRadius.circular(12)),
            indicatorSize: TabBarIndicatorSize.tab,
            labelColor: const Color(0xFF2C1E14),
            unselectedLabelColor: const Color(0xFF8A7B6A),
            labelStyle: const TextStyle(fontSize: 14, fontFamily: 'Inter', fontWeight: FontWeight.w700),
            dividerColor: Colors.transparent,
            onTap: (_) {},
            tabs: const [
              Tab(text: '연락처'),
              Tab(text: '추억 불러오기'),
              Tab(text: '설정'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    final query = _contactSearchQuery.trim().toLowerCase();
    final people = query.isEmpty
        ? AppState.instance.people
        : AppState.instance.people
            .where((p) => p.name.toLowerCase().contains(query) ||
                p.relation.toLowerCase().contains(query))
            .toList();

    if (people.isEmpty) {
      return Container(
        color: const Color(0xFFF5F0E8),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.search_off_rounded, size: 48, color: Color(0xFF8A7B6A)),
            const SizedBox(height: 12),
            Text(
              query.isEmpty ? '검색어를 입력해주세요.' : '\'$_contactSearchQuery\'에 대한 결과가 없습니다.',
              style: const TextStyle(color: Color(0xFF8A7B6A), fontSize: 15),
              textAlign: TextAlign.center,
            ),
          ]),
        ),
      );
    }

    return Container(
      color: const Color(0xFFF5F0E8),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: people.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 76, color: Color(0xFFD9CDB8)),
        itemBuilder: (context, i) {
          final p = people[i];
          return ListTile(
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => ContactDetailScreen(person: p))),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            leading: _buildAvatar(p, 48),
            title: Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF2C1E14))),
            subtitle: Text(p.relation, style: const TextStyle(fontSize: 13, color: Color(0xFF8A7B6A))),
            trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF8A7B6A), size: 20),
          );
        },
      ),
    );
  }

  Widget _buildEmptyTab() {
    final people = AppState.instance.people;
    if (people.isEmpty) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.person_outline, size: 48, color: Color(0xFF8A7B6A)),
          SizedBox(height: 12),
          Text('아직 추억을 불러온 사람이 없습니다.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF8A7B6A), fontSize: 15, fontWeight: FontWeight.w500)),
        ]),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.82,
      ),
      itemCount: people.length,
      itemBuilder: (context, i) {
        final p = people[i];
        return GestureDetector(
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => ContactDetailScreen(person: p))),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFDFAF4),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD9CDB8), width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                    child: p.imageBytes != null
                        ? Image.memory(p.imageBytes!, fit: BoxFit.cover)
                        : Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [p.g1, p.g2],
                              ),
                            ),
                            child: Center(
                              child: Text(p.initial,
                                  style: const TextStyle(
                                      fontSize: 40,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF4A3728))),
                            ),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF2C1E14))),
                        ),
                        if (p.archived)
                          const Text('⭐', style: TextStyle(fontSize: 12)),
                      ]),
                      const SizedBox(height: 2),
                      Text(p.relation,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF8A7B6A))),
                    ],
                  ),
                ),
              ],
            ),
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
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.g1, p.g2])
            : null,
      ),
      child: p.imageBytes != null
          ? Image.memory(p.imageBytes!, fit: BoxFit.cover)
          : Center(child: Text(p.initial,
              style: TextStyle(fontSize: size * 0.38, fontWeight: FontWeight.w700, color: const Color(0xFF4A3728)))),
    );
  }

  Widget _buildSummonTab() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('추억을 불러오세요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xA02C1E14), fontSize: 20, fontFamily: 'Inter', fontWeight: FontWeight.w800)),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SummonScreen())),
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              decoration: ShapeDecoration(
                color: const Color(0x892D3A5C),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('+ 추억 불러오기',
                  style: TextStyle(color: Colors.white, fontSize: 14, fontFamily: 'Inter', fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFFDFAF4),
        border: Border(top: BorderSide(color: Color(0xFFD9CDB8))),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              _buildNavItem('인연', Icons.favorite_border, Icons.favorite, 0),
              _buildNavItem('기록', Icons.history_edu_outlined, Icons.history_edu, 1),
              _buildNavItem('우편함', Icons.mail_outline_rounded, Icons.mail_rounded, 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(String label, IconData icon, IconData activeIcon, int index) {
    final isActive = _selectedNavIndex == index;
    const activeColor = Color(0xFF2D3A5C);
    const inactiveColor = Color(0xFF8A7B6A);
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _selectedNavIndex = index;
          _isSearching = false;
          _searchController.clear();
        }),
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isActive ? activeIcon : icon, color: isActive ? activeColor : inactiveColor, size: 22),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(
              color: isActive ? activeColor : inactiveColor,
              fontSize: 11,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            )),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: isActive ? 4 : 0,
              height: isActive ? 4 : 0,
              decoration: const BoxDecoration(color: activeColor, shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// 연락처 상세 화면
// ════════════════════════════════════════════════════════════════════════════
class ContactDetailScreen extends StatefulWidget {
  final PersonModel person;
  const ContactDetailScreen({super.key, required this.person});

  @override
  State<ContactDetailScreen> createState() => _ContactDetailScreenState();
}

class _ContactDetailScreenState extends State<ContactDetailScreen> {
  static const _bg     = Color(0xFFF5F0E8);
  static const _border = Color(0xFFD9CDB8);
  static const _s400   = Color(0xFF8A7B6A);
  static const _s500   = Color(0xFF7A6652);
  static const _s700   = Color(0xFF4A3728);
  static const _s800   = Color(0xFF2C1E14);
  static const _blue   = Color(0xFF2D3A5C);

  PersonModel get p => widget.person;
  Map<String, dynamic>? _firestoreData;

  @override
  void initState() {
    super.initState();
    _loadFirestoreData();
  }

  Future<void> _loadFirestoreData() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid');
    if (uid == null) return;
    final doc = await FirebaseFirestore.instance
        .collection('users').doc(uid).collection('deceased').doc(p.id).get();
    if (doc.exists && mounted) setState(() => _firestoreData = doc.data());
  }

  void _showSummoningDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFFFDFAF4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64, height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFD9CDB8),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.cloud_outlined, color: Color(0xFF8A7B6A), size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              '${p.name}님이 아직\n하늘에서 소환 중이에요',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF2C1E14), height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              '소환 준비가 완료되면 알림으로 알려드릴게요.\n조금만 기다려주세요 🙏',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Color(0xFF8A7B6A), height: 1.5),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  // 알림 신청 → Firestore에 기록
                  try {
                    final prefs = await SharedPreferences.getInstance();
                    final uid = prefs.getString('uid') ?? '';
                    if (uid.isNotEmpty) {
                      await FirebaseFirestore.instance
                          .collection('users').doc(uid)
                          .collection('deceased').doc(p.id)
                          .update({'notifyWhenReady': true});
                    }
                  } catch (_) {}
                  if (mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('준비되면 알림을 보내드릴게요!')),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2D3A5C),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('소환되면 알려주세요 🔔',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('닫기', style: TextStyle(color: Color(0xFF8A7B6A))),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logVideoCall() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid');
    if (uid == null) return;
    await FirebaseFirestore.instance
        .collection('users').doc(uid).collection('call_logs')
        .add({
      'name': p.name,
      'personId': p.id,
      'calledAt': FieldValue.serverTimestamp(),
      'type': 'video',
    });
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    AppState.instance.updatePersonImage(p.id, bytes);
    setState(() {});

    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) return;
      final ext = file.path.split('.').last.toLowerCase();
      final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
      final ref = FirebaseStorage.instance
          .ref('users/$uid/deceased/${p.id}/face.$ext');
      final task = await ref.putData(bytes, SettableMetadata(contentType: mime));
      final url = await task.ref.getDownloadURL();
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(p.id)
          .update({'faceStorageUrl': url});
    } catch (_) {}
  }

  Widget _actionButton(IconData icon, String label, Color color, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(children: [
        Container(
          width: 56, height: 56,
          decoration: BoxDecoration(color: color.withOpacity(0.12), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _firestoreData;
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(children: [
            Container(
              color: const Color(0xFFFDFAF4),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: Column(children: [
                Row(children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Row(children: [
                      Icon(Icons.chevron_left_rounded, color: _s400, size: 22),
                      Text('연락처', style: TextStyle(fontSize: 13, color: _s400)),
                    ]),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () async {
                      await Navigator.push(context, MaterialPageRoute(
                        builder: (_) => EditPersonScreen(person: p, firestoreData: _firestoreData),
                      ));
                      _loadFirestoreData();
                    },
                    child: const Text('수정', style: TextStyle(fontSize: 14, color: _blue)),
                  ),
                ]),
                const SizedBox(height: 20),
                GestureDetector(
                  onTap: _pickPhoto,
                  child: Stack(children: [
                    Container(
                      width: 100, height: 100,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: p.imageBytes == null
                            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                                colors: [p.g1, p.g2])
                            : null,
                        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1),
                            blurRadius: 16, offset: const Offset(0, 4))],
                      ),
                      child: p.imageBytes != null
                          ? Image.memory(p.imageBytes!, fit: BoxFit.cover)
                          : Center(child: Text(p.initial,
                              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: _s700))),
                    ),
                    Positioned(bottom: 0, right: 0,
                      child: Container(
                        width: 30, height: 30,
                        decoration: BoxDecoration(
                          color: _blue, shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(Icons.camera_alt_rounded, size: 15, color: Colors.white),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                Text(p.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: _s800)),
                const SizedBox(height: 4),
                Text(p.relation, style: const TextStyle(fontSize: 14, color: _s400)),
                const SizedBox(height: 24),
                if (p.archived)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F0E8),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD9CDB8)),
                    ),
                    child: const Center(child: Text('⭐ 하늘나라로 떠났어요 ⭐',
                        style: TextStyle(fontSize: 14, color: Color(0xFF8A7B6A), fontWeight: FontWeight.w500))),
                  ),
                if (!p.archived)
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _actionButton(Icons.mail_outlined, '편지', _blue, () {
                    Navigator.push(context,
                        MaterialPageRoute(builder: (_) => VaseScreen(person: p)));
                  }),
                  _actionButton(
                    Icons.videocam_rounded,
                    '향으로 만나다',
                    (_firestoreData?['voiceReady'] == true) ? const Color(0xFF22C55E) : _s400,
                    () async {
                      if (_firestoreData?['voiceReady'] != true) {
                        _showSummoningDialog();
                        return;
                      }
                      if (!mounted) return;
                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => const AlertDialog(
                          backgroundColor: Color(0xFFFDFAF4),
                          content: Row(mainAxisSize: MainAxisSize.min, children: [
                            CircularProgressIndicator(color: Color(0xFF2D3A5C)),
                            SizedBox(width: 16),
                            Text('연결 준비 중...', style: TextStyle(fontSize: 15)),
                          ]),
                        ),
                      );
                      try {
                        await http.get(Uri.parse('${AppConfig.httpBase}/warmup'))
                            .timeout(const Duration(seconds: 20));
                      } catch (_) {}
                      if (!mounted) return;
                      Navigator.pop(context);
                      await _logVideoCall();
                      if (mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CallScreen(
                              name: p.name,
                              serverHost: AppConfig.serverHost,
                              imageUrl: _firestoreData?['didImageUrl'] ?? '',
                              personId: p.id,
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  _actionButton(Icons.cloud_outlined, '보내주기', const Color(0xFF8A7B6A), () {
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => FarewellScreen(person: p, firestoreData: _firestoreData),
                    ));
                  }),
                ]),
              ]),
            ),

            const SizedBox(height: 12),

            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFFDFAF4),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border),
              ),
              child: Column(children: [
                _infoRow(Icons.favorite_outline_rounded, '관계', p.relation),
                if (d != null && (d['birth'] ?? '').toString().isNotEmpty) ...[
                  const Divider(height: 1, indent: 56, color: Color(0xFFD9CDB8)),
                  _infoRow(Icons.cake_outlined, '생년월일', d['birth']),
                ],
                if (d != null && (d['nickname'] ?? '').toString().isNotEmpty) ...[
                  const Divider(height: 1, indent: 56, color: Color(0xFFD9CDB8)),
                  _infoRow(Icons.person_outline_rounded, '호칭', d['nickname']),
                ],
              ]),
            ),

            if (d != null && ((d['intro'] ?? '').toString().isNotEmpty || (d['habits'] ?? '').toString().isNotEmpty)) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDFAF4),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _border),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if ((d['intro'] ?? '').toString().isNotEmpty) ...[
                    const Text('소개', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _s400)),
                    const SizedBox(height: 6),
                    Text(d['intro'], style: const TextStyle(fontSize: 14, color: _s700, height: 1.5)),
                  ],
                  if ((d['intro'] ?? '').toString().isNotEmpty && (d['habits'] ?? '').toString().isNotEmpty)
                    const SizedBox(height: 14),
                  if ((d['habits'] ?? '').toString().isNotEmpty) ...[
                    const Text('입버릇/말투', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _s400)),
                    const SizedBox(height: 6),
                    Text(d['habits'], style: const TextStyle(fontSize: 14, color: _s700, height: 1.5)),
                  ],
                ]),
              ),
            ],
            const SizedBox(height: 24),
          ]),
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(children: [
        Container(
          width: 32, height: 32,
          decoration: const BoxDecoration(color: Color(0xFFF0E8D5), shape: BoxShape.circle),
          child: Icon(icon, size: 16, color: const Color(0xFFB8965A)),
        ),
        const SizedBox(width: 12),
        SizedBox(width: 100, child: Text(label, style: const TextStyle(fontSize: 14, color: _s500))),
        Expanded(child: Text(value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _s700),
            textAlign: TextAlign.right)),
      ]),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// 고인 정보 수정 화면
// ════════════════════════════════════════════════════════════════════════════
class EditPersonScreen extends StatefulWidget {
  final PersonModel person;
  final Map<String, dynamic>? firestoreData;
  const EditPersonScreen({super.key, required this.person, this.firestoreData});

  @override
  State<EditPersonScreen> createState() => _EditPersonScreenState();
}

class _EditPersonScreenState extends State<EditPersonScreen> {
  static const _relations = ['부모님', '조부모', '자녀', '친인척', '친구', '기타'];

  late final _nameCtrl     = TextEditingController(text: widget.person.name);
  late final _birthCtrl    = TextEditingController(text: widget.firestoreData?['birth'] ?? '');
  late final _nicknameCtrl = TextEditingController(text: widget.firestoreData?['nickname'] ?? '');
  late final _introCtrl    = TextEditingController(text: widget.firestoreData?['intro'] ?? '');
  late final _habitsCtrl   = TextEditingController(text: widget.firestoreData?['habits'] ?? '');
  late String _relation    = widget.firestoreData?['relation'] ?? widget.person.relation;
  bool _isSaving = false;

  @override
  void dispose() {
    _nameCtrl.dispose(); _birthCtrl.dispose(); _nicknameCtrl.dispose();
    _introCtrl.dispose(); _habitsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('이름을 입력해주세요.')),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(widget.person.id)
            .update({
          'name': _nameCtrl.text.trim(),
          'relation': _relation,
          'birth': _birthCtrl.text.trim(),
          'nickname': _nicknameCtrl.text.trim(),
          'intro': _introCtrl.text.trim(),
          'habits': _habitsCtrl.text.trim(),
        });
        AppState.instance.updatePerson(
          widget.person.id,
          name: _nameCtrl.text.trim(),
          relation: _relation,
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('저장 실패: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFDFAF4),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF2C1E14)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('정보 수정',
            style: TextStyle(color: Color(0xFF2C1E14), fontWeight: FontWeight.w700)),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('저장', style: TextStyle(color: Color(0xFF2D3A5C), fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('이름 *'),
          _field(_nameCtrl, '예: 홍길동'),
          const SizedBox(height: 20),

          _label('관계'),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFEDE7D8),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFD9CDB8)),
            ),
            child: DropdownButton<String>(
              value: _relations.contains(_relation) ? _relation : _relations[0],
              isExpanded: true,
              underline: const SizedBox(),
              dropdownColor: const Color(0xFFFDFAF4),
              style: const TextStyle(color: Color(0xFF4A3728), fontSize: 15),
              items: _relations.map((r) =>
                  DropdownMenuItem(value: r, child: Text(r))).toList(),
              onChanged: (v) => setState(() => _relation = v!),
            ),
          ),
          const SizedBox(height: 20),

          _label('생년월일'),
          _field(_birthCtrl, '예: 1950.01.01'),
          const SizedBox(height: 20),

          _label('사용자를 부르는 호칭'),
          _field(_nicknameCtrl, '예: 우리딸, 강아지'),
          const SizedBox(height: 20),

          _label('소개'),
          _field(_introCtrl, '고인에 대한 소개를 입력해주세요', minLines: 4),
          const SizedBox(height: 20),

          _label('말버릇 / 입버릇'),
          _field(_habitsCtrl, '예: 아이고~, 밥은 먹었니?', minLines: 3),
          const SizedBox(height: 32),
        ]),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: const TextStyle(
        fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF4A3728))),
  );

  Widget _field(TextEditingController ctrl, String hint, {int minLines = 1}) =>
    TextField(
      controller: ctrl,
      minLines: minLines,
      maxLines: null,
      style: const TextStyle(color: Color(0xFF4A3728), fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF8A7B6A)),
        filled: true,
        fillColor: const Color(0xFFEDE7D8),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD9CDB8)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD9CDB8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF2D3A5C), width: 1.5),
        ),
      ),
    );
}
