import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_state.dart';
import 'chatting.dart';

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: ChatContent(),
    );
  }
}

class ChatContent extends StatefulWidget {
  final String searchQuery;
  final bool isEditMode;
  final bool showSearchBar;
  final ValueChanged<bool>? onEditModeChanged;
  final VoidCallback? onSearchTap;

  const ChatContent({
    super.key,
    this.searchQuery = '',
    this.isEditMode = false,
    this.showSearchBar = true,
    this.onEditModeChanged,
    this.onSearchTap,
  });

  @override
  State<ChatContent> createState() => _ChatContentState();
}

class _ChatContentState extends State<ChatContent> {
  final Map<String, String> _lastMessages = {};

  @override
  void initState() {
    super.initState();
    AppState.instance.addListener(_rebuild);
    _loadLastMessages();
  }

  @override
  void dispose() {
    AppState.instance.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    _loadLastMessages();
  }

  Future<void> _loadLastMessages() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    if (uid.isEmpty) return;
    final updated = <String, String>{};
    for (final p in AppState.instance.people) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(p.id)
            .collection('chat').doc('history').get();
        updated[p.id] = doc.data()?['lastMessage'] ?? '';
      } catch (_) {
        updated[p.id] = '';
      }
    }
    if (mounted) setState(() => _lastMessages.addAll(updated));
  }

  @override
  Widget build(BuildContext context) {
    final people = AppState.instance.people.where((p) {
      if (p.archived) return false; // 하늘나라로 간 고인은 제외
      final q = widget.searchQuery.toLowerCase();
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          (_lastMessages[p.id] ?? '').toLowerCase().contains(q);
    }).toList();

    if (people.isEmpty && widget.searchQuery.isNotEmpty) {
      return Column(
        children: [
          if (widget.showSearchBar) _buildSearchBar(),
          const Expanded(
            child: Center(
              child: Text('검색 결과가 없습니다.',
                  style: TextStyle(color: Color(0xFF8F9098), fontSize: 16)),
            ),
          ),
        ],
      );
    }

    if (people.isEmpty) {
      return Column(
        children: [
          if (widget.showSearchBar) _buildSearchBar(),
          const Expanded(
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.message_outlined, size: 48, color: Color(0xFF94A3B8)),
                SizedBox(height: 12),
                Text('연락처에 고인을 등록하면\n문자를 시작할 수 있어요.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 15)),
              ]),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        if (widget.showSearchBar) _buildSearchBar(),
        Expanded(
          child: ListView.separated(
            itemCount: people.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, indent: 68, color: Color(0xFFF1F5F9)),
            itemBuilder: (context, index) {
              final p = people[index];
              final lastMsg = _lastMessages[p.id] ?? '';
              return _buildChatItem(p, lastMsg);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return GestureDetector(
      onTap: widget.onSearchTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            children: [
              SizedBox(width: 12),
              Icon(Icons.search, color: Color(0xFF8F9098), size: 20),
              SizedBox(width: 8),
              Text('검색', style: TextStyle(color: Color(0xFF8F9098), fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteChat(PersonModel p) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('대화 삭제', style: TextStyle(fontWeight: FontWeight.w700)),
        content: Text('${p.name}와의 대화 내역을 삭제할까요?\n대화 내용이 모두 사라집니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소', style: TextStyle(color: Color(0xFF8F9098))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제', style: TextStyle(color: Color(0xFFFF4949), fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid') ?? '';
    if (uid.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users').doc(uid)
            .collection('deceased').doc(p.id)
            .collection('chat').doc('history')
            .delete();
      } catch (_) {}
    }
    setState(() {
      _lastMessages[p.id] = '';
    });
  }

  Widget _buildChatItem(PersonModel p, String lastMsg) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.isEditMode
          ? null
          : () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Chat2(name: p.name, personId: p.id),
                ),
              );
              _loadLastMessages();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            if (widget.isEditMode) ...[
              GestureDetector(
                onTap: () => _deleteChat(p),
                child: Container(
                  width: 24, height: 24,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: const BoxDecoration(color: Color(0xFFFF4949), shape: BoxShape.circle),
                  child: const Icon(Icons.remove, color: Colors.white, size: 16),
                ),
              ),
            ],
            // 아바타
            Container(
              width: 48, height: 48,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: p.imageBytes == null
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [p.g1, p.g2],
                      )
                    : null,
              ),
              child: p.imageBytes != null
                  ? Image.memory(p.imageBytes!, fit: BoxFit.cover)
                  : Center(
                      child: Text(p.initial,
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF334155))),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name,
                      style: const TextStyle(
                          color: Color(0xFF1F2024),
                          fontSize: 15,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(
                    lastMsg.isEmpty ? '대화를 시작해보세요.' : lastMsg,
                    style: TextStyle(
                      color: lastMsg.isEmpty
                          ? const Color(0xFFB0B3BA)
                          : const Color(0xFF71727A),
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
