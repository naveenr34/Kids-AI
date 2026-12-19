import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'settings.dart';

/// Records the child's voice and speaks Gubbi's replies in a slow, calm voice.
class Voice {
  late final _rec = AudioRecorder(); // created on first use
  final _tts = FlutterTts();
  String? _path;

  Future<void> init() async {
    await _tts.awaitSpeakCompletion(true);
    await _tts.setPitch(1.1); // a little higher and softer, friendlier for small kids
  }

  /// Records until the child stops talking (or 8 seconds), for hands-free use
  /// after the wake word. Returns the audio, or null if nothing was said.
  Future<Uint8List?> listenUntilQuiet() async {
    if (!await startListening()) return null;
    var spoke = false;
    var quietSince = DateTime.now();
    final started = DateTime.now();
    final done = Completer<void>();
    final sub = _rec.onAmplitudeChanged(const Duration(milliseconds: 200)).listen((a) {
      final now = DateTime.now();
      if (a.current > -35) {
        spoke = true;
        quietSince = now;
      }
      final quietFor = now.difference(quietSince);
      if ((spoke && quietFor > const Duration(milliseconds: 1500)) ||
          (!spoke && quietFor > const Duration(seconds: 5)) ||
          now.difference(started) > const Duration(seconds: 8)) {
        if (!done.isCompleted) done.complete();
      }
    });
    await done.future;
    await sub.cancel();
    final audio = await stopListening();
    return spoke ? audio : null;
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

  Future<void> speak(String text, AppSettings s) async {
    try {
      await _tts.setLanguage(RegExp(r'[\u0C80-\u0CFF]').hasMatch(text) ? 'kn-IN' : 'en-IN');
      await _tts.setSpeechRate(s.speechRate);
      await _tts.speak(text);
    } catch (_) {
      // No voice engine (or no Kannada voice): the answer is still on screen.
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
