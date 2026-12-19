import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'settings.dart';

/// Records the child's voice and speaks Gubbi's replies in a slow, calm voice.
class Voice {
  final _rec = AudioRecorder();
  final _tts = FlutterTts();
  String? _path;

  Future<void> init() async {
    await _tts.awaitSpeakCompletion(true);
    await _tts.setPitch(1.1); // a little higher and softer, friendlier for small kids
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
    await _tts.setLanguage(s.lang == Lang.kn ? 'kn-IN' : 'en-IN');
    await _tts.setSpeechRate(s.speechRate);
    await _tts.speak(text);
  }

  Future<void> stopSpeaking() => _tts.stop();
}
