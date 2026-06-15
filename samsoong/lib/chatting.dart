import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_state.dart';
import 'config.dart';

class Chat2 extends StatefulWidget {
  final String name;
  final String? personId;
  const Chat2({super.key, this.name = '홍길동', this.personId});

  @override
  State<Chat2> createState() => _Chat2State();
}

class _Chat2State extends State<Chat2> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Map<String, dynamic>> _messages = [];
  final ImagePicker _picker = ImagePicker();
  Map<String, dynamic> _personInfo = {};

  @override
  void initState() {
    super.initState();
    _loadPersonInfo();
    _loadMessages();
  }

  Future<void> _loadPersonInfo() async {
    final pid = widget.personId;
    if (pid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) return;
      final doc = await FirebaseFirestore.instance
          .collection('users').doc(uid).collection('deceased').doc(pid).get();
      if (doc.exists && mounted) {
        setState(() => _personInfo = doc.data() ?? {});
      }
    } catch (_) {}
  }

  Future<void> _loadMessages() async {
    final pid = widget.personId;
    if (pid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) return;
      final doc = await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(pid)
          .collection('chat').doc('history').get();
      if (doc.exists && mounted) {
        final list = (doc.data()?['messages'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        setState(() => _messages.addAll(list));
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    } catch (_) {}
  }

  Future<void> _saveMessages() async {
    final pid = widget.personId;
    if (pid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) return;
      final textOnly = _messages.where((m) => m.containsKey('text')).toList();
      final trimmed = textOnly.length > 100
          ? textOnly.sublist(textOnly.length - 100)
          : textOnly;
      final lastMsg = trimmed.isNotEmpty ? (trimmed.last['text'] ?? '') : '';
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(pid)
          .collection('chat').doc('history')
          .set({'messages': trimmed, 'lastMessage': lastMsg});
    } catch (_) {}
  }

  Future<void> _pickImage() async {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('갤러리에서 선택'),
              onTap: () async {
                Navigator.pop(context);
                final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
                if (image != null) {
                  setState(() {
                    _messages.add({'image': image.path, 'isMe': true});
                  });
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('카메라로 촬영'),
              onTap: () async {
                Navigator.pop(context);
                final XFile? image = await _picker.pickImage(source: ImageSource.camera);
                if (image != null) {
                  setState(() {
                    _messages.add({'image': image.path, 'isMe': true});
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  bool _isLoading = false;
  bool _isTyping = false;

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _saveLastMessage(String text) async {
    final pid = widget.personId;
    if (pid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('uid') ?? '';
      if (uid.isEmpty) return;
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('deceased').doc(pid)
          .collection('chat').doc('history')
          .set({'lastMessage': text}, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isLoading) return;

    setState(() {
      _messages.add({'text': text, 'isMe': true});
      _controller.clear();
      _isLoading = true;
      _isTyping = true;
    });
    _saveLastMessage(text);
    _scrollToBottom();

    try {
      final safePersonInfo = {
        'name': _personInfo['name'] ?? '',
        'relation': _personInfo['relation'] ?? '',
        'nickname': _personInfo['nickname'] ?? '',
        'intro': _personInfo['intro'] ?? '',
        'habits': _personInfo['habits'] ?? '',
        'birth': _personInfo['birth'] ?? '',
      };

      final resp = await http.post(
        Uri.parse('${AppConfig.httpBase}/chat'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'text': text,
          'person_id': widget.personId ?? '',
          'person_info': safePersonInfo,
        }),
      ).timeout(const Duration(seconds: 30));

      // 5~10초 랜덤 딜레이 (타이핑 중 연출)
      final delay = 5 + Random().nextInt(6);
      await Future.delayed(Duration(seconds: delay));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        final aiResponse = data['response'] as String;
        if (mounted) setState(() {
          _isTyping = false;
          _messages.add({'text': aiResponse, 'isMe': false});
        });
        _saveMessages();

        // 채팅 내역 RAG 저장
        if (widget.personId != null) {
          unawaited(sendToRag(
            personId: widget.personId!,
            source: 'chat_history',
            memories: ['사용자: $text', '${widget.name}: $aiResponse'],
          ));
        }
      } else {
        if (mounted) setState(() {
          _isTyping = false;
          _messages.add({'text': '오류가 발생했어요.', 'isMe': false});
        });
      }
    } catch (_) {
      if (mounted) setState(() {
        _isTyping = false;
        _messages.add({'text': '서버에 연결할 수 없어요.', 'isMe': false});
      });
      _saveMessages();
    } finally {
      if (mounted) setState(() => _isLoading = false);
      _scrollToBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: Color(0xFF006FFD), size: 28),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.name,
          style: const TextStyle(
            color: Color(0xFF1F2024),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFFEAF2FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.person, color: Color(0xFFB3DAFF), size: 22),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: _messages.length + (_isTyping ? 1 : 0),
              itemBuilder: (context, index) {
                if (_isTyping && index == _messages.length) {
                  return const _TypingBubble();
                }
                final msg = _messages[index];
                if (msg.containsKey('image')) {
                  return _buildImageBubble(msg['image'], msg['isMe']);
                }
                return _buildBubble(msg['text'], msg['isMe']);
              },
            ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildImageBubble(String path, bool isMe) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        width: 200,
        height: 200,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: isMe ? const Radius.circular(20) : Radius.zero,
            bottomRight: isMe ? Radius.zero : const Radius.circular(20),
          ),
          image: DecorationImage(
            image: kIsWeb
                ? NetworkImage(path) as ImageProvider
                : FileImage(io.File(path)),
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    final pid = widget.personId;
    if (pid == null) {
      return CircleAvatar(
        radius: 18,
        backgroundColor: const Color(0xFFE8E9F1),
        child: Text(widget.name.isNotEmpty ? widget.name[0] : '?',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
      );
    }
    final person = AppState.instance.people.where((p) => p.id == pid).firstOrNull;
    if (person == null) {
      return CircleAvatar(
        radius: 18,
        backgroundColor: const Color(0xFFE8E9F1),
        child: Text(widget.name.isNotEmpty ? widget.name[0] : '?',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
      );
    }
    return Container(
      width: 36, height: 36,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: person.imageBytes == null
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [person.g1, person.g2])
            : null,
      ),
      child: person.imageBytes != null
          ? Image.memory(person.imageBytes!, fit: BoxFit.cover)
          : Center(child: Text(person.initial,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF334155)))),
    );
  }

  Widget _buildBubble(String text, bool isMe) {
    if (!isMe) {
      // AI 메시지 — 왼쪽에 아바타 표시
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _buildAvatar(),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF7F8FD),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                  ),
                ),
                child: Text(text,
                    style: const TextStyle(
                      color: Color(0xFF1F2024), fontSize: 15, fontWeight: FontWeight.w400)),
              ),
            ),
          ],
        ),
      );
    }
    // 사용자 메시지 — 오른쪽 정렬
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: const BoxDecoration(
          color: Color(0xFF006FFD),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
            bottomLeft: Radius.circular(20),
          ),
        ),
        child: Text(text,
            style: const TextStyle(
              color: Colors.white, fontSize: 15, fontWeight: FontWeight.w400)),
      ),
    );
  }

  Widget _buildInputBar() {

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFF7F8FD),
        border: Border(top: BorderSide(color: Color(0xFFE8E9F1))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.add, color: Color(0xFF006FFD), size: 24),
            onPressed: _pickImage,
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              style: const TextStyle(fontSize: 15, color: Colors.black),
              decoration: const InputDecoration(
                hintText: '메시지 입력...',
                hintStyle: TextStyle(color: Color(0xFF8F9098)),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
              ),
              onSubmitted: (_) => _sendMessage(),
            ),
          ),
          _isLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF006FFD)),
                )
              : IconButton(
                  icon: const Icon(Icons.send_rounded, color: Color(0xFF006FFD), size: 24),
                  onPressed: _sendMessage,
                ),
        ],
      ),
    );
  }
}

// 타이핑 중 애니메이션 버블
class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: const BoxDecoration(
          color: Color(0xFFF7F8FD),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
            bottomRight: Radius.circular(20),
          ),
        ),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (i) {
                final delay = i / 3;
                final value = ((_controller.value - delay) % 1.0).clamp(0.0, 1.0);
                final opacity = value < 0.5 ? value * 2 : (1 - value) * 2;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color.fromRGBO(31, 32, 36, opacity.clamp(0.3, 1.0)),
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}
