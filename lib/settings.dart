import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which AI service a key belongs to.
enum ProviderId { claude, gemini, openai }

extension ProviderName on ProviderId {
  String get label => switch (this) {
    ProviderId.claude => 'Claude',
    ProviderId.gemini => 'Gemini',
    ProviderId.openai => 'ChatGPT (OpenAI)',
  };
}

enum AgeBand { young, older } // 3 to 5, 6 to 10

enum Lang { auto, en, kn, mix } // auto: reply in the language she speaks

/// Parent-controlled settings. API keys live in encrypted storage
/// (Android Keystore); everything else in shared preferences.
class AppSettings {
  AppSettings._(this._prefs);

  static const _secure = FlutterSecureStorage();
  final SharedPreferences _prefs;
  final Map<ProviderId, String> _keys = {};

  static Future<AppSettings> load() async {
    final s = AppSettings._(await SharedPreferences.getInstance());
    for (final p in ProviderId.values) {
      final k = await _secure.read(key: 'key_${p.name}');
      if (k != null && k.isNotEmpty) s._keys[p] = k;
    }
    s.picovoiceKey = await _secure.read(key: 'picovoice');
    return s;
  }

  AgeBand get age => AgeBand.values.byName(_prefs.getString('age') ?? 'young');
  set age(AgeBand v) => _prefs.setString('age', v.name);

  Lang get lang => Lang.values.byName(_prefs.getString('lang') ?? 'auto');
  set lang(Lang v) => _prefs.setString('lang', v.name);

  /// Speech rate for the soothing voice (0.3 slow to 0.6 normal on Android).
  double get speechRate => _prefs.getDouble('rate') ?? 0.4;
  set speechRate(double v) => _prefs.setDouble('rate', v);

  /// Order in which providers are tried; the next one is used when a key runs out.
  List<ProviderId> get order {
    final raw = _prefs.getStringList('order');
    if (raw == null) return [ProviderId.claude, ProviderId.gemini, ProviderId.openai];
    return raw.map(ProviderId.values.byName).toList();
  }

  set order(List<ProviderId> v) => _prefs.setStringList('order', v.map((e) => e.name).toList());

  String model(ProviderId p) => _prefs.getString('model_${p.name}') ?? defaultModel(p);
  Future<void> setModel(ProviderId p, String m) => _prefs.setString('model_${p.name}', m);

  static String defaultModel(ProviderId p) => switch (p) {
    ProviderId.claude => 'claude-haiku-5-5',
    ProviderId.gemini => 'gemini-3.5-flash-lite', // fast; others are tried if this one is not available
    ProviderId.openai => 'gpt-5-mini',
  };

  /// Wake word: listen for "Gubbi" on the tablet. Needs a Picovoice AccessKey.
  bool get wakeEnabled => _prefs.getBool('wake') ?? false;
  set wakeEnabled(bool v) => _prefs.setBool('wake', v);
  String? picovoiceKey;

  Future<void> setPicovoiceKey(String? v) async {
    picovoiceKey = (v == null || v.trim().isEmpty) ? null : v.trim();
    if (picovoiceKey == null) {
      await _secure.delete(key: 'picovoice');
    } else {
      await _secure.write(key: 'picovoice', value: picovoiceKey);
    }
  }

  String? key(ProviderId p) => _keys[p];
  bool hasKey(ProviderId p) => _keys.containsKey(p);

  Future<void> setKey(ProviderId p, String? value) async {
    if (value == null || value.trim().isEmpty) {
      _keys.remove(p);
      await _secure.delete(key: 'key_${p.name}');
    } else {
      _keys[p] = value.trim();
      await _secure.write(key: 'key_${p.name}', value: value.trim());
    }
  }
}
