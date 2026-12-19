import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../settings.dart';

/// Gubbi's offline knowledge: checked answers about Indian gods, epics,
/// festivals, history and everyday science, in English and Kannada.
/// Edit tool/knowledge_src.py and run it to rebuild assets/knowledge/pack.json.
class KnowledgePack {
  KnowledgePack._(this._entries, this._stopEn, this._stopKn);

  factory KnowledgePack.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final entries = [
      for (final e in j['entries'] as List)
        _Entry([for (final g in e['keys'] as List) (g as List).cast<String>()], e['en'] as String, e['kn'] as String),
    ];
    return KnowledgePack._(
      entries,
      (j['stop_en'] as List).cast<String>().toSet(),
      (j['stop_kn'] as List).cast<String>().toSet(),
    );
  }

  static Future<KnowledgePack> load() async =>
      KnowledgePack.fromJson(await rootBundle.loadString('assets/knowledge/pack.json'));

  final List<_Entry> _entries;
  final Set<String> _stopEn, _stopKn;

  int get length => _entries.length;

  /// The best answer for [question], or null when nothing fits.
  /// [KnowledgeHit.exact] is true when every word of the question is about
  /// that topic, so the answer can be used without asking the AI.
  KnowledgeHit? find(String question, Lang lang) {
    final words = _words(question);
    if (words.isEmpty) return null;
    _Entry? best;
    var bestScore = 0;
    Set<int> bestCovered = {};
    for (final e in _entries) {
      var score = 0;
      final covered = <int>{};
      var ok = true;
      for (final group in e.keys) {
        var groupBest = 0;
        for (var i = 0; i < words.length; i++) {
          for (final k in group) {
            if (_matches(words[i], k)) {
              covered.add(i);
              if (k.length > groupBest) groupBest = k.length;
            }
          }
        }
        if (groupBest == 0) {
          ok = false;
          break;
        }
        score += groupBest + 10; // more matched topics beat a longer single word
      }
      if (ok && score > bestScore) {
        best = e;
        bestScore = score;
        bestCovered = covered;
      }
    }
    if (best == null) return null;
    var exact = true;
    for (var i = 0; i < words.length; i++) {
      if (bestCovered.contains(i) || _stopEn.contains(words[i]) || _stopKn.contains(words[i])) continue;
      exact = false;
      break;
    }
    final kannada = _kannada.hasMatch(question) || lang == Lang.kn;
    return KnowledgeHit(kannada ? best.kn : best.en, exact: exact);
  }

  static final _kannada = RegExp(r'[\u0C80-\u0CFF]');

  static List<String> _words(String q) => q
      .toLowerCase()
      .replaceAll(RegExp(r"['’]"), '')
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
      .trim()
      .split(' ')
      .where((w) => w.isNotEmpty)
      .toList();

  /// English words match whole (plurals and "rama's" allowed); Kannada words
  /// match by stem, because Kannada adds endings: ರಾಮ, ರಾಮನ, ರಾಮನಿಗೆ.
  static bool _matches(String word, String key) {
    if (_kannada.hasMatch(key)) return word.startsWith(key);
    return word == key || word == '${key}s' || word == '${key}es';
  }
}

class _Entry {
  _Entry(this.keys, this.en, this.kn);
  final List<List<String>> keys;
  final String en, kn;
}

class KnowledgeHit {
  KnowledgeHit(this.text, {required this.exact});
  final String text;
  final bool exact;
}

String offlineReply(Lang lang) => lang == Lang.kn
    ? 'ಈಗ ಇಂಟರ್ನೆಟ್ ಇಲ್ಲ, ಅದಕ್ಕೆ ಆ ಪ್ರಶ್ನೆಗೆ ಉತ್ತರ ಹೇಳಲು ಆಗುತ್ತಿಲ್ಲ. ರಾಮ, ಕೃಷ್ಣ, ಹಬ್ಬಗಳು ಅಥವಾ ಪ್ರಾಣಿಗಳ ಬಗ್ಗೆ ಕೇಳು, ಅವು ನನಗೆ ಗೊತ್ತು.'
    : 'I cannot reach the internet right now, so I cannot answer that one. Ask me about Rama, Krishna, festivals, animals or the sky, and I can tell you.';
