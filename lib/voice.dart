import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'ai/speech.dart';
import 'settings.dart';
import 'speech_end.dart';

/// Records the child's voice and speaks Gubbi's replies in a slow, calm voice.
class Voice {
  Voice([this.client]);
  final http.Client? client;
  late final _rec = AudioRecorder(); // created on first use
  final _tts = FlutterTts();
  late final _player = AudioPlayer();
  bool _playerUsed = false;
  bool _ready = false;
  String? _path;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    await _tts.awaitSpeakCompletion(true);
    await _tts.setPitch(1.1); // a little higher and softer, friendlier for small kids
  }

  Completer<void>? _stopEarly;
  bool _tapped = false;

  /// Records until the child stops talking (or a tap on the button), then
  /// returns the audio, or null if nothing was said.
  Future<Uint8List?> listenUntilQuiet() async {
    if (!await startListening()) return null;
    final detector = SpeechEndDetector();
    _tapped = false;
    final done = _stopEarly = Completer<void>();
    const step = Duration(milliseconds: 100);
    final sub = _rec.onAmplitudeChanged(step).listen((a) {
      if (detector.add(a.current, step) && !done.isCompleted) done.complete();
    });
    await done.future;
    await sub.cancel();
    _stopEarly = null;
    final audio = await stopListening();
    return detector.spoke || _tapped ? audio : null;
  }

  /// The child tapped the button again: stop listening now and use what was said.
  void finishListening() {
    final c = _stopEarly;
    if (c != null && !c.isCompleted) {
      _tapped = true;
      c.complete();
    }
  }

  Future<bool> startListening() async {
    if (!await _rec.hasPermission()) return false;
    await stopSpeaking();
    final dir = await getTemporaryDirectory();
    _path = '${dir.path}/ask.wav';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: _path!);
    return true;
  }

  /// Stops recording and returns the audio. The file is deleted straight away:
  /// the child's voice is never kept on the tablet.
  Future<Uint8List?> stopListening() async {
    final path = await _rec.stop();
    if (path == null) return null;
    final f = File(path);
    final bytes = await f.readAsBytes();
    await f.delete();
    return bytes;
  }

  /// Speaks [text]. Uses Gubbi's natural cloud voice when a Gemini key is set
  /// (saved on the tablet, so a repeated answer plays again offline), and the
  /// tablet's own voice otherwise. Returns false when nothing could be spoken,
  /// for example Kannada on a Fire tablet without a Gemini key.
  Future<bool> speak(String text, AppSettings s) async {
    await stopSpeaking();
    // A reason from an earlier answer must never be shown for this one.
    lastSpeechError = null;
    lastSpeechStack = null;
    final kannada = kannadaScript.hasMatch(text);
    try {
      // One request per answer: the free voice limit is small, so the answer is not split.
      // Built-in answers ship with their Google voice already made.
      final clip = voiceClipName(text);
      if (await _hasBundled(clip)) {
        await _playSource(AssetSource('voice/$clip'));
        return true;
      }
      final audio = await _cloudAudio(text, s);
      if (audio != null) {
        await _play(audio);
        return true;
      }
    } catch (e, st) {
      lastSpeechError = 'voice: $e';
      lastSpeechStack = st;
      debugPrint('Gubbi voice failed: $e\n$st');
    }
    try {
      await init();
      final lang = kannada ? 'kn-IN' : 'en-IN';
      if (kannada && await _tts.isLanguageAvailable(lang) != true) return false; // would only read the dots
      await _tts.setLanguage(lang);
      await _tts.setSpeechRate(s.speechRate);
      await _tts.speak(forSpeech(text));
      return true;
    } catch (_) {
      return false; // no voice engine: the answer is still on screen
    }
  }

  Future<bool> _hasBundled(String clip) => hasBundledClip(clip);

  Future<void> _play(File f) => _playSource(DeviceFileSource(f.path));

  Future<void> _playSource(Source src) async {
    _playerUsed = true;
    final Future<void> done = _player.onPlayerComplete.first.then((_) {});
    await _player.play(src);
    // Never wait forever if the player stops without saying so.
    await Future.any<void>([done, Future<void>.delayed(const Duration(minutes: 3))]);
  }

  /// Cloud voice audio for [text], from the tablet's cache or freshly made.
  Future<File?> _cloudAudio(String text, AppSettings s) async {
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/voice');
    final name = sha1.convert(utf8.encode('$defaultVoice|$text')).toString();
    final file = File('${dir.path}/$name.wav');
    if (await file.exists()) return file;
    final key = s.key(ProviderId.gemini);
    if (key == null) {
      lastSpeechError = 'no Gemini key';
      return null;
    }
    final wav = await geminiSpeech(text, apiKey: key, client: client);
    if (wav == null) return null;
    await dir.create(recursive: true);
    await file.writeAsBytes(wav);
    return file;
  }

  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
    if (_playerUsed) {
      try {
        await _player.stop();
      } catch (_) {}
    }
  }
}

Set<String>? _bundled;

/// True when the app ships the Google voice clip [clip] (a [voiceClipName]).
Future<bool> hasBundledClip(String clip) async {
  try {
    _bundled ??= (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets().toSet();
  } catch (_) {
    return false;
  }
  return _bundled!.contains('assets/voice/$clip');
}

/// The first sentence (or two short ones) and the rest, for faster speaking.
List<String> splitForSpeech(String text) {
  final ends = RegExp(r'(?<=[.?।])\s+').allMatches(text).map((m) => m.end).toList();
  for (final e in ends) {
    if (e >= 40 && e < text.length - 20) return [text.substring(0, e).trim(), text.substring(e).trim()];
  }
  return [text];
}
