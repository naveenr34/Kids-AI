import 'dart:typed_data';

import '../settings.dart';
import 'prompt.dart';
import 'providers.dart';

/// Thrown when every provider with a key has run out, so a grown-up must sign in or add a key.
class AllProvidersExhausted implements Exception {}

class NoKeys implements Exception {}

class Reply {
  Reply(this.text, {this.worry = false, this.provider});
  final String text;
  final bool worry;
  final ProviderId? provider;
}

/// Tries providers in the parent's order and falls back when one runs out.
class Brain {
  Brain(this.settings);
  final AppSettings settings;
  final List<ChatMsg> history = [];
  final Set<ProviderId> exhausted = {};

  Future<Reply> ask(String question) async {
    final lang = settings.lang;
    if (privateInfo.hasMatch(question)) return Reply(privateReply(lang));
    final usable = settings.order.where(settings.hasKey).toList();
    if (usable.isEmpty) throw NoKeys();
    history.add(ChatMsg(true, question));
    if (history.length > 10) history.removeRange(0, history.length - 10);
    while (history.isNotEmpty && !history.first.fromChild) {
      history.removeAt(0);
    }
    final system = buildSystemPrompt(settings.age, lang);
    for (final p in usable) {
      if (exhausted.contains(p)) continue;
      try {
        var text = await askProvider(p,
            apiKey: settings.key(p)!, model: settings.model(p), system: system, history: history);
        final worry = text.startsWith('[WORRY]');
        text = text.replaceFirst('[WORRY]', '').trim();
        history.add(ChatMsg(false, text));
        return Reply(text, worry: worry, provider: p);
      } on QuotaExceeded {
        exhausted.add(p);
      }
    }
    history.removeLast();
    throw AllProvidersExhausted();
  }

  Future<String?> listen(Uint8List wav) async {
    for (final p in [ProviderId.gemini, ProviderId.openai]) {
      if (!settings.hasKey(p) || exhausted.contains(p)) continue;
      try {
        return await transcribe(p, apiKey: settings.key(p)!, wav: wav);
      } on QuotaExceeded {
        exhausted.add(p);
      }
    }
    return null; // no speech service available: the child types instead
  }
}
