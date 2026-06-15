import 'dart:typed_data';
import 'package:flutter/material.dart';

class PersonModel {
  final String id;
  String name;
  String relation;
  Uint8List? imageBytes;
  final Color g1, g2;
  bool archived;

  PersonModel({
    required this.id,
    required this.name,
    required this.relation,
    this.imageBytes,
    required this.g1,
    required this.g2,
    this.archived = false,
  });

  String get initial => name.isNotEmpty ? name[0] : '?';
}

const _kGradients = [
  (Color(0xFFBFAE9E), Color(0xFF8C7B6A)),
  (Color(0xFFC4AD98), Color(0xFF947A65)),
  (Color(0xFFB5A89A), Color(0xFF857568)),
  (Color(0xFFD4C0B0), Color(0xFF9E8778)),
  (Color(0xFFC0B0A0), Color(0xFF907060)),
  (Color(0xFFAEA090), Color(0xFF7E7060)),
  (Color(0xFFC8B8A8), Color(0xFF988070)),
  (Color(0xFFBAA898), Color(0xFF8A7868)),
];

class AppState extends ChangeNotifier {
  AppState._();
  static final instance = AppState._();

  final List<PersonModel> _people = [];
  List<PersonModel> get people => List.unmodifiable(_people);

  final Map<String, String> _answers = {};
  // personId → 오늘 답변한 날짜 (yyyy-MM-dd)
  final Map<String, String> _answeredDate = {};
  final Map<String, int> _answerCount = {};

  static String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2,'0')}-${n.day.toString().padLeft(2,'0')}';
  }

  void addPerson(String name, String relation) {
    final idx = _people.length % _kGradients.length;
    final (g1, g2) = _kGradients[idx];
    _people.add(PersonModel(
      id: '${DateTime.now().millisecondsSinceEpoch}_${_people.length}',
      name: name,
      relation: relation,
      g1: g1,
      g2: g2,
    ));
    notifyListeners();
  }

  void setArchived(String id) {
    final idx = _people.indexWhere((p) => p.id == id);
    if (idx != -1) {
      _people[idx].archived = true;
      notifyListeners();
    }
  }

  void updatePersonImage(String id, Uint8List bytes) {
    final idx = _people.indexWhere((p) => p.id == id);
    if (idx != -1) {
      _people[idx].imageBytes = bytes;
      notifyListeners();
    }
  }

  void updatePerson(String id, {String? name, String? relation}) {
    final idx = _people.indexWhere((p) => p.id == id);
    if (idx != -1) {
      if (name != null) _people[idx].name = name;
      if (relation != null) _people[idx].relation = relation;
      notifyListeners();
    }
  }

  void saveAnswer(String personId, String answer) {
    _answers[personId] = answer;
    _answeredDate[personId] = _today();
    _answerCount[personId] = (_answerCount[personId] ?? 0) + 1;
    notifyListeners();
  }

  void markAnsweredToday(String personId) {
    _answeredDate[personId] = _today();
    notifyListeners();
  }

  void setAnswerCount(String personId, int count) {
    _answerCount[personId] = count;
    notifyListeners();
  }

  String getAnswer(String personId) => _answers[personId] ?? '';
  bool hasAnswer(String personId) => _answeredDate[personId] == _today();
  int getAnswerCount(String personId) => _answerCount[personId] ?? 0;

  void clear() {
    _people.clear();
    _answers.clear();
    _answeredDate.clear();
    _answerCount.clear();
    notifyListeners();
  }

  void addPersonFromFirestore(String firestoreId, String name, String relation, {bool archived = false}) {
    if (_people.any((p) => p.id == firestoreId)) return;
    final idx = _people.length % _kGradients.length;
    final (g1, g2) = _kGradients[idx];
    _people.add(PersonModel(
      id: firestoreId,
      name: name,
      relation: relation,
      g1: g1,
      g2: g2,
      archived: archived,
    ));
    notifyListeners();
  }
}
