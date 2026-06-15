import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';

class AppConfig {
  static String _runpodUrl = 'antibody-abrasive-moonlight.ngrok-free.dev';

  static Future<void> init() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('serverConfig')
          .doc('main')
          .get()
          .timeout(const Duration(seconds: 5));
      final url = doc.data()?['cloudflareUrl'] as String?;
      if (url != null && url.isNotEmpty) {
        _runpodUrl = url;
      }
    } catch (_) {}
  }

  // 로컬 테스트용 (집 와이파이)
  static const String _localIp = '192.168.0.134';
  static const String _port = '8000';

  // true = RunPod 서버, false = 로컬 테스트
  static const bool _useRemote = true;

  static String get serverHost => _useRemote
      ? _runpodUrl
      : '$_localIp:$_port';

  static String get httpBase => _useRemote
      ? 'https://$_runpodUrl'
      : 'http://$_localIp:$_port';

  static String get wsBase => _useRemote
      ? 'wss://$_runpodUrl'
      : 'ws://$_localIp:$_port';
}

/// 서버 RAG DB에 기억 저장
Future<void> sendToRag({
  required String personId,
  required List<String> memories,
  String source = 'app',
}) async {
  try {
    final filtered = memories.where((m) => m.trim().isNotEmpty).toList();
    if (filtered.isEmpty) return;
    await http.post(
      Uri.parse('${AppConfig.httpBase}/memories'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'memories': filtered,
        'person_id': personId,
        'source': source,
      }),
    ).timeout(const Duration(seconds: 10));
  } catch (_) {}
}
