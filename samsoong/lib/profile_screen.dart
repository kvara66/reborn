import 'package:flutter/material.dart';
import 'call_screen.dart';
import 'chatting.dart';

class DeceasedContact {
  final String name;
  final String relation;
  final String? photoPath;
  final String serverHost;
  final String didImageUrl;

  const DeceasedContact({
    required this.name,
    required this.relation,
    this.photoPath,
    this.serverHost = '192.168.0.1:8000',
    this.didImageUrl = '',
  });
}

class ProfileScreen extends StatelessWidget {
  final DeceasedContact contact;

  const ProfileScreen({super.key, required this.contact});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1F2024)),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          contact.name,
          style: const TextStyle(
            color: Color(0xFF1F2024),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Column(
        children: [
          const SizedBox(height: 32),

          // 프로필 사진
          Center(
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFEAF2FF),
                image: contact.photoPath != null
                    ? DecorationImage(
                        image: AssetImage(contact.photoPath!),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: contact.photoPath == null
                  ? const Icon(Icons.person, color: Color(0xFFB3DAFF), size: 60)
                  : null,
            ),
          ),

          const SizedBox(height: 16),

          // 이름
          Text(
            contact.name,
            style: const TextStyle(
              color: Color(0xFF1F2024),
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 6),

          // 관계
          Text(
            contact.relation,
            style: const TextStyle(
              color: Color(0xFF8F9098),
              fontSize: 15,
            ),
          ),

          const SizedBox(height: 48),

          // 버튼들
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Row(
              children: [
                // 영상통화 하기
                Expanded(
                  child: _ActionButton(
                    icon: Icons.videocam_rounded,
                    label: '영상통화 하기',
                    color: const Color(0xFF006FFD),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CallScreen(
                          name: contact.name,
                          serverHost: contact.serverHost,
                          imageUrl: contact.didImageUrl,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 16),

                // 메시지하기
                Expanded(
                  child: _ActionButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: '메시지하기',
                    color: const Color(0xFF34C759),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Chat2(name: contact.name),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(icon, color: Colors.white, size: 28),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
