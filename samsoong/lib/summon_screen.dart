import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'dart:convert';
import 'dart:io';
import 'app_state.dart';
import 'config.dart';

// ── 폼 데이터 모델 ────────────────────────────────────────────────────────────
class _QuestionData {
  final String name;
  final String relation;
  final String birth;
  final String deathDate;
  final String nickname;
  final String intro;
  final String habits;
  const _QuestionData({
    required this.name, required this.relation,
    required this.birth, required this.deathDate,
    required this.nickname, required this.intro, required this.habits,
  });
}

class _FaceEntry {
  File photo;
  String name;
  String relation;
  final TextEditingController nameCtrl;
  final TextEditingController relationCtrl;

  _FaceEntry({required this.photo, this.name = '', this.relation = ''})
      : nameCtrl = TextEditingController(),
        relationCtrl = TextEditingController();

  void dispose() {
    nameCtrl.dispose();
    relationCtrl.dispose();
  }
}

class _UploadData {
  final List<File> photos;
  final List<File> audios;
  final String text;
  final List<_FaceEntry> faces;
  const _UploadData({
    required this.photos,
    required this.audios,
    required this.text,
    required this.faces,
  });
}

// ════════════════════════════════════════════════════════════════════════════
// 1. 메인 화면 — 두 단계 완료 후 최종저장
// ════════════════════════════════════════════════════════════════════════════
class SummonScreen extends StatefulWidget {
  const SummonScreen({super.key});

  @override
  State<SummonScreen> createState() => _SummonScreenState();
}

class _SummonScreenState extends State<SummonScreen> {
  _QuestionData? _questionData;
  _UploadData? _uploadData;
  bool _isSaving = false;

  Future<void> _openQuestionForm() async {
    final result = await Navigator.push<_QuestionData>(
      context,
      MaterialPageRoute(builder: (_) => const QuestionFormScreen()),
    );
    if (result != null) setState(() => _questionData = result);
  }

  Future<void> _openUploadForm() async {
    final result = await Navigator.push<_UploadData>(
      context,
      MaterialPageRoute(builder: (_) => const UploadFormScreen()),
    );
    if (result != null) setState(() => _uploadData = result);
  }

  Future<void> _finalSave() async {
    if (_questionData == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('기본 질문을 먼저 입력해주세요.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      final name = _questionData!.name;
      final relation = _questionData!.relation;

      if (uid.isNotEmpty) {
        final docRef = await FirebaseFirestore.instance
            .collection('users').doc(uid).collection('deceased')
            .add({
          'name': name,
          'relation': relation,
          'birth': _questionData!.birth,
          'deathDate': _questionData!.deathDate,
          'nickname': _questionData!.nickname,
          'intro': _questionData!.intro,
          'habits': _questionData!.habits,
          'hasUpload': _uploadData != null,
          'voiceReady': false,
          'didImageUrl': '',
          'voiceCheckpoint': '',
          'voiceModel': '',
          'createdAt': FieldValue.serverTimestamp(),
        });
        AppState.instance.addPersonFromFirestore(docRef.id, name, relation);

        // 등록 직후 사진 바로 표시
        if (_uploadData != null && _uploadData!.photos.isNotEmpty) {
          try {
            final bytes = await _uploadData!.photos[0].readAsBytes();
            AppState.instance.updatePersonImage(docRef.id, bytes);
          } catch (_) {}
        }

        // Firebase Storage에 사진/음성 업로드
        if (_uploadData != null) {
          final storageRef = FirebaseStorage.instance
              .ref('users/$uid/deceased/${docRef.id}');

          // 첫 번째 사진 → Flutter에서 Firebase Storage 직접 업로드 (서버 의존 없음)
          // 이후 서버에 D-ID 처리 요청 (백그라운드, 실패해도 무관)
          String faceStorageUrl = '';
          if (_uploadData!.photos.isNotEmpty) {
            try {
              final photoFile = _uploadData!.photos[0];
              final ext = photoFile.path.split('.').last.toLowerCase();
              final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
              final photoRef = storageRef.child('face.$ext');
              final task = await photoRef.putFile(
                photoFile,
                SettableMetadata(contentType: mime),
              );
              faceStorageUrl = await task.ref.getDownloadURL();
              await docRef.update({'faceStorageUrl': faceStorageUrl});
            } catch (e) {
              print('[face storage] 오류: $e');
            }

            // 서버에 D-ID 처리 요청 (백그라운드 — 실패해도 사진은 이미 저장됨)
            try {
              final req = http.MultipartRequest(
                'POST',
                Uri.parse('${AppConfig.httpBase}/face?uid=$uid&person_id=${docRef.id}'),
              );
              req.files.add(await http.MultipartFile.fromPath(
                'file', _uploadData!.photos[0].path,
                contentType: MediaType('image', 'jpeg'),
              ));
              req.send().timeout(const Duration(seconds: 30)).ignore();
            } catch (_) {}
          }
          final photoUrls = <String>[];

          final audioUrls = <String>[];
          for (int i = 0; i < _uploadData!.audios.length; i++) {
            try {
              final ext = _uploadData!.audios[i].path.split('.').last;
              final ref = storageRef.child('audio/audio_$i.$ext');
              await ref.putFile(_uploadData!.audios[i]);
              audioUrls.add(await ref.getDownloadURL());
            } catch (_) {}
          }

          // 지인/가족 얼굴 → 서버 직접 전송 (Storage 불필요)
          final faceList = <Map<String, String>>[];
          for (final face in _uploadData!.faces) {
            if (face.name.isEmpty) continue;
            try {
              final req = http.MultipartRequest(
                'POST',
                Uri.parse('${AppConfig.httpBase}/register_face_file'
                    '?person_id=${Uri.encodeComponent(docRef.id)}'
                    '&name=${Uri.encodeComponent(face.name)}'
                    '&relation=${Uri.encodeComponent(face.relation)}'),
              );
              req.files.add(await http.MultipartFile.fromPath(
                'file', face.photo.path,
                contentType: MediaType('image', 'jpeg'),
              ));
              await req.send().timeout(const Duration(seconds: 20));
              faceList.add({'name': face.name, 'relation': face.relation});
            } catch (_) {}
          }

          // URL Firestore에 저장
          await docRef.update({
            'photoUrls': photoUrls,
            'audioUrls': audioUrls,
            'uploadText': _uploadData!.text,
            'faces': faceList,
          });
        }

        final q = _questionData!;
        await sendToRag(
          personId: docRef.id,
          source: 'basic_info',
          memories: [
            '이름은 ${q.name}이고 사용자와 ${q.relation} 관계입니다.',
            if (q.birth.isNotEmpty) '생년월일은 ${q.birth}입니다.',
            if (q.deathDate.isNotEmpty) '기일(돌아가신 날)은 ${q.deathDate}입니다.',
            if (q.nickname.isNotEmpty) '사용자를 \'${q.nickname}\'라고 부릅니다.',
            if (q.intro.isNotEmpty) '소개: ${q.intro}',
            if (q.habits.isNotEmpty) '말버릇과 입버릇: ${q.habits}',
          ],
        );
      } else {
        AppState.instance.addPerson(name, relation);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('추억이 등록되었습니다!')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('저장 실패: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _questionData;
    final u = _uploadData;

    return Scaffold(
      backgroundColor: const Color(0xFFFDFAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFDFAF4),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF2C1E14)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('추억 불러오기',
            style: TextStyle(color: Color(0xFF2C1E14), fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('고인의 정보를 입력해주세요',
                style: TextStyle(fontSize: 14, color: Color(0xFF8A7B6A))),
            const SizedBox(height: 24),

            // ── 기본 질문 카드 ──
            _StepCard(
              step: '1',
              title: '기본 질문',
              subtitle: '고인에 대한 기본 정보를\n질문을 통해 입력합니다',
              icon: Icons.question_answer_outlined,
              isRequired: true,
              isDone: q != null,
              doneLabel: q != null ? '${q.name} · ${q.relation}' : null,
              onTap: _openQuestionForm,
            ),

            const SizedBox(height: 16),

            // ── 데이터 업로드 카드 ──
            _StepCard(
              step: '2',
              title: '데이터 업로드',
              subtitle: '사진, 음성, 텍스트 파일을\n직접 업로드합니다',
              icon: Icons.cloud_upload_outlined,
              isRequired: false,
              isDone: u != null,
              doneLabel: u != null
                  ? '사진 ${u.photos.length}개 · 음성 ${u.audios.length}개'
                  : null,
              onTap: _openUploadForm,
            ),

            const Spacer(),

            // ── 최종저장 버튼 ──
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: (_isSaving || q == null) ? null : _finalSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2D3A5C),
                  disabledBackgroundColor: const Color(0xFFA0A8C0),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _isSaving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('최종저장',
                        style: TextStyle(color: Colors.white, fontSize: 16,
                            fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
            if (q == null)
              const Center(
                child: Text('기본 질문을 먼저 입력해야 저장할 수 있어요.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF8A7B6A))),
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final String step;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isRequired;
  final bool isDone;
  final String? doneLabel;
  final VoidCallback onTap;

  const _StepCard({
    required this.step, required this.title, required this.subtitle,
    required this.icon, required this.isRequired, required this.isDone,
    required this.onTap, this.doneLabel,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDone ? const Color(0xFFF0E8D5) : const Color(0xFFF5F0E8),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDone ? const Color(0xFF2D3A5C) : const Color(0xFFD9CDB8),
            width: isDone ? 1.5 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: isDone ? const Color(0xFF2D3A5C) : const Color(0xFFF0E8D5),
                shape: BoxShape.circle,
              ),
              child: isDone
                  ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
                  : Icon(icon, color: const Color(0xFF2D3A5C), size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(title,
                        style: const TextStyle(fontSize: 16,
                            fontWeight: FontWeight.bold, color: Color(0xFF2C1E14))),
                    const SizedBox(width: 6),
                    if (isRequired)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5E8D5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('필수',
                            style: TextStyle(fontSize: 10, color: Color(0xFFB55A5A),
                                fontWeight: FontWeight.bold)),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    isDone && doneLabel != null ? doneLabel! : subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDone ? const Color(0xFF2D3A5C) : Color(0xFF8A7B6A),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: isDone ? const Color(0xFF2D3A5C) : const Color(0xFFB0B3BA)),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// 2. 기본 질문 화면 — 데이터 반환만 (저장 안 함)
// ════════════════════════════════════════════════════════════════════════════
class QuestionFormScreen extends StatefulWidget {
  const QuestionFormScreen({super.key});

  @override
  State<QuestionFormScreen> createState() => _QuestionFormScreenState();
}

class _QuestionFormScreenState extends State<QuestionFormScreen> {
  String _relation = '부모님';
  final List<String> _relations = ['부모님', '조부모', '자녀', '친인척', '친구', '기타'];
  final _nameController = TextEditingController();
  final _birthController = TextEditingController();
  final _deathDateController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _introController = TextEditingController();
  final _habitsController = TextEditingController();

  void _confirm() {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('고인의 이름을 입력해주세요.')),
      );
      return;
    }
    Navigator.pop(context, _QuestionData(
      name: _nameController.text.trim(),
      relation: _relation,
      birth: _birthController.text.trim(),
      deathDate: _deathDateController.text.trim(),
      nickname: _nicknameController.text.trim(),
      intro: _introController.text.trim(),
      habits: _habitsController.text.trim(),
    ));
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
        title: const Text('기본 질문',
            style: TextStyle(color: Color(0xFF2C1E14), fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('몇 가지 질문에 답변해주세요',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF2C1E14))),
            const SizedBox(height: 24),

            _label('고인의 이름 *'),
            _textField(_nameController, '예: 홍길동'),
            const SizedBox(height: 20),

            _label('생년월일'),
            _textField(_birthController, '예: 1950.01.01', inputType: TextInputType.datetime),
            const SizedBox(height: 20),

            _label('기일 (돌아가신 날)'),
            _textField(_deathDateController, '예: 2023.05.15', inputType: TextInputType.datetime),
            const SizedBox(height: 20),

            _label('고인과의 관계'),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFEDE7D8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: DropdownButton<String>(
                value: _relation,
                isExpanded: true,
                underline: const SizedBox(),
                icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF8A7B6A)),
                dropdownColor: const Color(0xFFFDFAF4),
                style: const TextStyle(color: Color(0xFF2C1E14), fontSize: 15),
                items: _relations.map((r) =>
                    DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(color: Color(0xFF2C1E14))))).toList(),
                onChanged: (v) => setState(() => _relation = v!),
              ),
            ),
            const SizedBox(height: 20),

            _label('당신을 부르는 호칭'),
            _textField(_nicknameController, '예: 우리딸, 지은아, 강아지'),
            const SizedBox(height: 20),

            _label('고인에 대해서 소개해주세요'),
            _textField(_introController, '고인의 성장, 배경 사용자님과의 추억..', minLines: 4),
            const SizedBox(height: 20),

            _label('기억나는 입버릇/말투'),
            _textField(_habitsController, '아이고 고맙다,"~~했나?","밥 묵었나?"', minLines: 3),
            const SizedBox(height: 40),

            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF8A7B6A)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('되돌아가기', style: TextStyle(color: Color(0xFF8A7B6A), fontSize: 15)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2D3A5C),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('확인', style: TextStyle(color: Colors.white, fontSize: 15)),
                ),
              ),
            ]),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(color: Color(0xFF2C1E14), fontSize: 15, fontWeight: FontWeight.w600)),
      );

  Widget _textField(TextEditingController controller, String hint,
      {TextInputType inputType = TextInputType.text, int minLines = 1}) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: Color(0xFF2C1E14)),
      keyboardType: inputType,
      minLines: minLines,
      maxLines: null,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF8A7B6A)),
        filled: true,
        fillColor: const Color(0xFFEDE7D8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// 3. 데이터 업로드 화면 — 데이터 반환만 (저장 안 함)
// ════════════════════════════════════════════════════════════════════════════
class UploadFormScreen extends StatefulWidget {
  const UploadFormScreen({super.key});

  @override
  State<UploadFormScreen> createState() => _UploadFormScreenState();
}

class _UploadFormScreenState extends State<UploadFormScreen> {
  final List<File> _photos = [];
  final List<File> _audios = [];
  final List<_FaceEntry> _faces = [];
  final _textController = TextEditingController();

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickMultiImage(imageQuality: 80);
    if (picked.isNotEmpty) {
      setState(() {
        _photos.addAll(picked.map((x) => File(x.path)));
      });
    }
  }

  Future<void> _pickAudio() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.audio,
    );
    if (result != null) {
      setState(() {
        _audios.addAll(result.paths.whereType<String>().map((p) => File(p)));
      });
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    for (final f in _faces) f.dispose();
    super.dispose();
  }

  Future<void> _addFace() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked == null) return;
    setState(() => _faces.add(_FaceEntry(photo: File(picked.path))));
  }

  void _confirm() {
    // controller 값을 face 객체에 반영
    for (final f in _faces) {
      f.name = f.nameCtrl.text.trim();
      f.relation = f.relationCtrl.text.trim();
    }
    Navigator.pop(context, _UploadData(
      photos: List.from(_photos),
      audios: List.from(_audios),
      text: _textController.text.trim(),
      faces: List.from(_faces),
    ));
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
        title: const Text('데이터 업로드',
            style: TextStyle(color: Color(0xFF2C1E14), fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('사진 (영정사진 및 증명사진 1장)',
                style: TextStyle(color: Color(0xFF2C1E14), fontSize: 13, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _pickPhoto,
              child: Container(
                width: double.infinity,
                height: 140,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE7D8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _photos.isEmpty
                    ? const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.cloud_upload_outlined, color: Color(0xFF8A7B6A), size: 36),
                        SizedBox(height: 8),
                        Text('업로드를 위해 파일을 클릭 혹은 드래그하세요',
                            style: TextStyle(color: Color(0xFF8A7B6A), fontSize: 13)),
                      ])
                    : Padding(
                        padding: const EdgeInsets.all(8),
                        child: Wrap(
                          spacing: 6, runSpacing: 6,
                          children: _photos.map((f) => Stack(children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(f, width: 60, height: 60, fit: BoxFit.cover),
                            ),
                            Positioned(top: 2, right: 2,
                              child: GestureDetector(
                                onTap: () => setState(() => _photos.remove(f)),
                                child: Container(
                                  width: 18, height: 18,
                                  decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                                  child: const Icon(Icons.close, size: 12, color: Colors.white),
                                ),
                              ),
                            ),
                          ])).toList(),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 20),

            const Text('음성 (고인의 통화녹음, 음성 5~20초 3~5개)',
                style: TextStyle(color: Color(0xFF2C1E14), fontSize: 13, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _pickAudio,
              child: Container(
                width: double.infinity,
                height: 120,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE7D8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _audios.isEmpty
                    ? const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.cloud_upload_outlined, color: Color(0xFF8A7B6A), size: 36),
                        SizedBox(height: 8),
                        Text('업로드를 위해 파일을 클릭 혹은 드래그하세요',
                            style: TextStyle(color: Color(0xFF8A7B6A), fontSize: 13)),
                      ])
                    : Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: _audios.map((f) => Row(children: [
                            const Icon(Icons.audio_file_outlined, size: 16, color: Color(0xFF8A7B6A)),
                            const SizedBox(width: 6),
                            Expanded(child: Text(f.path.split('/').last,
                                style: const TextStyle(color: Color(0xFF8A7B6A), fontSize: 12))),
                            GestureDetector(
                              onTap: () => setState(() => _audios.remove(f)),
                              child: const Icon(Icons.close, size: 16, color: Colors.red),
                            ),
                          ])).toList(),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 20),

            const Text('텍스트 (고인의 말투, 채팅내역, 성향과 말투 파악을 위함)',
                style: TextStyle(color: Color(0xFF2C1E14), fontSize: 13, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(color: const Color(0xFFEDE7D8), borderRadius: BorderRadius.circular(12)),
              child: TextField(
                controller: _textController,
                maxLines: 5,
                style: const TextStyle(color: Color(0xFF2C1E14)),
                decoration: const InputDecoration(
                  hintText: '고인의 말투, 채팅내역, 자주 쓰던 표현 등을 입력해주세요.',
                  hintStyle: TextStyle(color: Color(0xFF8A7B6A)),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.all(16),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // ── 지인/가족 얼굴 등록 ──
            const Text('지인 / 가족 얼굴 등록',
                style: TextStyle(color: Color(0xFF2C1E14), fontSize: 13, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            const Text('고인이 알던 사람들의 사진, 이름, 관계를 등록해주세요',
                style: TextStyle(color: Color(0xFF8A7B6A), fontSize: 12)),
            const SizedBox(height: 10),

            ..._faces.asMap().entries.map((entry) {
              final i = entry.key;
              final face = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F0E8),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFD9CDB8)),
                ),
                child: Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(face.photo, width: 56, height: 56, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(children: [
                      TextField(
                        controller: face.nameCtrl,
                        decoration: const InputDecoration(
                          hintText: '이름 (예: 홍길동)',
                          hintStyle: TextStyle(color: Color(0xFF8A7B6A), fontSize: 13),
                          isDense: true, border: InputBorder.none,
                        ),
                        style: const TextStyle(color: Color(0xFF2C1E14), fontSize: 14),
                        onChanged: (v) => _faces[i].name = v,
                      ),
                      const Divider(height: 8),
                      TextField(
                        controller: face.relationCtrl,
                        decoration: const InputDecoration(
                          hintText: '관계 (예: 딸, 친구, 동생)',
                          hintStyle: TextStyle(color: Color(0xFF8A7B6A), fontSize: 13),
                          isDense: true, border: InputBorder.none,
                        ),
                        style: const TextStyle(color: Color(0xFF2C1E14), fontSize: 14),
                        onChanged: (v) => _faces[i].relation = v,
                      ),
                    ]),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.red, size: 20),
                    onPressed: () => setState(() => _faces.removeAt(i)),
                  ),
                ]),
              );
            }),

            GestureDetector(
              onTap: _addFace,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F0E8),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF2D3A5C)),
                ),
                child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.add_a_photo_outlined, color: Color(0xFF2D3A5C), size: 18),
                  SizedBox(width: 8),
                  Text('사진 추가', style: TextStyle(color: Color(0xFF2D3A5C), fontSize: 14, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
            const SizedBox(height: 40),

            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF8A7B6A)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('되돌아가기', style: TextStyle(color: Color(0xFF8A7B6A), fontSize: 15)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2D3A5C),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('확인', style: TextStyle(color: Colors.white, fontSize: 15)),
                ),
              ),
            ]),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
