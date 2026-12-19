import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../settings.dart';

/// Gubbi's own memory: answers it has already given, kept on the tablet.
/// When the same question comes again (same language and age band), the
/// saved answer is used and no AI service is called.
abstract class AnswerStore {
  Future<String?> recall(String question, Lang lang, AgeBand age);
  Future<void> remember(String question, String answer, Lang lang, AgeBand age);
  Future<int> count();
  Future<void> forgetAll();
}

/// Simple store used in tests and as a fallback.
class InMemoryAnswers implements AnswerStore {
  final _m = <String, String>{};
  @override
  Future<String?> recall(String q, Lang l, AgeBand a) async => isRememberable(q) ? _m[keyFor(q, l, a)] : null;
  @override
  Future<void> remember(String q, String ans, Lang l, AgeBand a) async {
    if (isRememberable(q)) _m[keyFor(q, l, a)] = ans;
  }

  @override
  Future<int> count() async => _m.length;
  @override
  Future<void> forgetAll() async => _m.clear();
}

class AnswerMemory implements AnswerStore {
  AnswerMemory._(this._db);
  final Database _db;

  /// Answers older than this are asked again, so facts stay fresh.
  static const maxAge = Duration(days: 90);

  static Future<AnswerMemory> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'gubbi_memory.db'),
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE answers(
          key TEXT PRIMARY KEY,
          question TEXT NOT NULL,
          answer TEXT NOT NULL,
          lang TEXT NOT NULL,
          age TEXT NOT NULL,
          hits INTEGER NOT NULL DEFAULT 0,
          created INTEGER NOT NULL
        )'''),
    );
    return AnswerMemory._(db);
  }

  @override
  Future<String?> recall(String question, Lang lang, AgeBand age) async {
    if (!isRememberable(question)) return null;
    final rows = await _db.query('answers', where: 'key = ?', whereArgs: [keyFor(question, lang, age)]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final created = DateTime.fromMillisecondsSinceEpoch(row['created'] as int);
    if (DateTime.now().difference(created) > maxAge) return null;
    await _db.rawUpdate('UPDATE answers SET hits = hits + 1 WHERE key = ?', [row['key']]);
    return row['answer'] as String;
  }

  @override
  Future<void> remember(String question, String answer, Lang lang, AgeBand age) async {
    if (!isRememberable(question)) return;
    await _db.insert('answers', {
      'key': keyFor(question, lang, age),
      'question': question,
      'answer': answer,
      'lang': lang.name,
      'age': age.name,
      'hits': 0,
      'created': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<int> count() async => Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM answers')) ?? 0;

  @override
  Future<void> forgetAll() => _db.delete('answers');
}

/// Same words, ignoring case, punctuation and filler, give the same key.
String normalize(String q) => q
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true), ' ')
    .replaceAll(RegExp(r'\b(hey|gubbi|please|can you|could you|tell me)\b'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String keyFor(String q, Lang lang, AgeBand age) => '${lang.name}|${age.name}|${normalize(q)}';

/// Short follow-ups ("why?", "tell me more") depend on the conversation,
/// and questions about today or now go out of date, so those are not remembered.
bool isRememberable(String q) {
  final n = normalize(q);
  if (n.split(' ').length < 3) return false;
  if (RegExp(r'\b(today|tomorrow|yesterday|now|weather|time|news|more|again|that|it|this|he|she|they)\b').hasMatch(n)) {
    return false;
  }
  return true;
}
