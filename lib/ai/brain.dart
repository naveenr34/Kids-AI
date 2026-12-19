import 'dart:async';
import 'dart:io' show SocketException;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../settings.dart';
import 'answer_memory.dart';
import 'knowledge.dart';
import 'prompt.dart';
import 'providers.dart';

/// Thrown when every provider with a key has run out, so a grown-up must sign in or add a key.
class AllProvidersExhausted implements Exception {}

class NoKeys implements Exception {}

class Reply {
  Reply(
    this.text, {
    this.worry = false,
    this.provider,
    this.fromMemory = false,
    this.fromPack = false,
    this.blocked = false,
  });

  /// Answered from Gubbi's built-in offline knowledge.
  final bool fromPack;
  final bool blocked;
  final String text;
  final bool worry;
  final ProviderId? provider;
  final bool fromMemory;
}

/// Tries providers in the parent's order and falls back when one runs out.
class Brain {
  Brain(this.settings, [this.memory, this.client, this.knowledge]);
  final KnowledgePack? knowledge;
  final http.Client? client;
  final AppSettings settings;
  final AnswerStore? memory;
  final List<ChatMsg> history = [];
  final Set<ProviderId> exhausted = {};

  Future<Reply> ask(String question) async {
    final lang = settings.lang;
    if (privateInfo.hasMatch(question)) return Reply(privateReply(lang));
    final saved = await memory?.recall(question, lang, settings.age);
    if (saved != null) {
      history
        ..add(ChatMsg(true, question))
        ..add(ChatMsg(false, saved));
      return Reply(saved, fromMemory: true);
    }
    // Built-in answers first: instant, checked, and they work with no internet.
    final known = knowledge?.find(question, lang);
    Reply fromPack(String text) {
      history
        ..add(ChatMsg(true, question))
        ..add(ChatMsg(false, text));
      return Reply(text, fromPack: true);
    }

    if (known != null && known.exact) return fromPack(known.text);
    final usable = settings.order.where(settings.hasKey).toList();
    if (usable.isEmpty) {
      if (known != null) return fromPack(known.text);
      throw NoKeys();
    }
    history.add(ChatMsg(true, question));
    if (history.length > 10) history.removeRange(0, history.length - 10);
    while (history.isNotEmpty && !history.first.fromChild) {
      history.removeAt(0);
    }
    final system = buildSystemPrompt(settings.age, lang);
    for (final p in usable) {
      if (exhausted.contains(p)) continue;
      try {
        var text = await askProvider(
          p,
          apiKey: settings.key(p)!,
          model: settings.model(p),
          system: system,
          history: history,
          client: client,
        );
        final worry = text.startsWith('[WORRY]');
        text = text.replaceFirst('[WORRY]', '').trim();
        if (looksUnsafe(text)) {
          history.removeLast(); // drop the question so a jailbreak can't build on it
          return Reply(unsafeReply(lang), worry: worry, provider: p, blocked: true);
        }
        history.add(ChatMsg(false, text));
        if (!worry) await memory?.remember(question, text, lang, settings.age);
        return Reply(text, worry: worry, provider: p);
      } on QuotaExceeded {
        exhausted.add(p);
      } on SocketException {
        return _offline(known, lang);
      } on http.ClientException {
        return _offline(known, lang);
      } on TimeoutException {
        return _offline(known, lang);
      }
    }
    history.removeLast();
    if (known != null) return Reply(known.text, fromPack: true);
    throw AllProvidersExhausted();
  }

  /// No internet: give the closest built-in answer, or say so kindly.
  Reply _offline(KnowledgeHit? known, Lang lang) {
    history.removeLast();
    return known != null ? Reply(known.text, fromPack: true) : Reply(offlineReply(lang));
  }

  /// A spoken question. With a Gemini key, hearing and answering happen in one
  /// call (the slow part on a tablet is waiting for the internet, so one trip
  /// instead of two). Returns what was heard and Gubbi's reply, or null if
  /// nothing could be heard.
  Future<({String heard, Reply reply})?> askVoice(Uint8List wav) async {
    final lang = settings.lang;
    if (settings.hasKey(ProviderId.gemini) && !exhausted.contains(ProviderId.gemini)) {
      try {
        final out = await askGeminiByVoice(
          apiKey: settings.key(ProviderId.gemini)!,
          model: settings.model(ProviderId.gemini),
          system: buildSystemPrompt(settings.age, lang),
          history: history,
          wav: wav,
          client: client,
        );
        if (out.heard.isEmpty) return null;
        final heard = out.heard;
        // Private details and built-in answers are handled the same as typed questions.
        if (privateInfo.hasMatch(heard)) return (heard: heard, reply: Reply(privateReply(lang)));
        final known = knowledge?.find(heard, lang);
        if (known != null && known.exact) {
          history
            ..add(ChatMsg(true, heard))
            ..add(ChatMsg(false, known.text));
          return (heard: heard, reply: Reply(known.text, fromPack: true));
        }
        var text = out.reply;
        final worry = text.startsWith('[WORRY]');
        text = text.replaceFirst('[WORRY]', '').trim();
        if (looksUnsafe(text)) {
          return (
            heard: heard,
            reply: Reply(unsafeReply(lang), worry: worry, provider: ProviderId.gemini, blocked: true),
          );
        }
        history
          ..add(ChatMsg(true, heard))
          ..add(ChatMsg(false, text));
        if (history.length > 10) history.removeRange(0, history.length - 10);
        if (!worry) await memory?.remember(heard, text, lang, settings.age);
        return (heard: heard, reply: Reply(text, worry: worry, provider: ProviderId.gemini));
      } on QuotaExceeded {
        exhausted.add(ProviderId.gemini);
      } on SocketException {
        return (heard: '', reply: Reply(offlineReply(lang)));
      } on http.ClientException {
        return (heard: '', reply: Reply(offlineReply(lang)));
      } on TimeoutException {
        return (heard: '', reply: Reply(offlineReply(lang)));
      }
    }
    // No Gemini: hear with OpenAI, then answer with whichever helper is next.
    final heard = await listen(wav);
    if (heard == null || heard.isEmpty) return null;
    return (heard: heard, reply: await ask(heard));
  }

  Future<String?> listen(Uint8List wav) async {
    for (final p in [ProviderId.gemini, ProviderId.openai]) {
      if (!settings.hasKey(p) || exhausted.contains(p)) continue;
      try {
        return await transcribe(p, apiKey: settings.key(p)!, wav: wav, client: client);
      } on QuotaExceeded {
        exhausted.add(p);
      }
    }
    return null; // no speech service available: the child types instead
  }
}
