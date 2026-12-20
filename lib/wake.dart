import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

/// Listens on the tablet itself for "Gubbi" (sherpa-onnx keyword spotting,
/// free and open source, no account or key). No audio leaves the device and
/// nothing is saved while waiting for the wake word.
///
/// Model files live in assets/wake/ (see the README there).
class WakeWord {
  /// Lower = wakes more easily. Tuned on test voices: see assets/wake/README.md.
  static const threshold = 0.1;
  static const score = 2.5;
  static const _files = ['encoder.int8.onnx', 'decoder.int8.onnx', 'joiner.int8.onnx', 'tokens.txt', 'keywords.txt'];
  static bool _bindings = false;

  so.KeywordSpotter? _kws;
  so.OnlineStream? _stream;
  AudioRecorder? _rec;
  StreamSubscription<Uint8List>? _sub;
  void Function()? _onWake;
  bool _paused = false;

  bool get running => _kws != null;

  /// Starts listening. Returns an error message, or null when listening.
  Future<String?> start(void Function() onWake) async {
    await stop();
    try {
      final rec = AudioRecorder();
      if (!await rec.hasPermission()) {
        await rec.dispose();
        return 'Microphone permission is off.';
      }
      final dir = await _extract();
      if (!_bindings) {
        so.initBindings();
        _bindings = true;
      }
      _kws = so.KeywordSpotter(
        so.KeywordSpotterConfig(
          model: so.OnlineModelConfig(
            transducer: so.OnlineTransducerModelConfig(
              encoder: '$dir/encoder.int8.onnx',
              decoder: '$dir/decoder.int8.onnx',
              joiner: '$dir/joiner.int8.onnx',
            ),
            tokens: '$dir/tokens.txt',
            numThreads: 1,
            debug: false,
          ),
          keywordsFile: '$dir/keywords.txt',
          keywordsThreshold: threshold,
          keywordsScore: score,
        ),
      );
      _stream = _kws!.createStream();
      _rec = rec;
      _onWake = onWake;
      _paused = false;
      await _listen();
      return null;
    } catch (e) {
      await stop();
      return '$e';
    }
  }

  Future<void> _listen() async {
    final stream = await _rec!.startStream(
      const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1),
    );
    _sub = stream.listen(_feed);
  }

  void _feed(Uint8List pcm) {
    final kws = _kws, s = _stream;
    if (kws == null || s == null || _paused) return;
    s.acceptWaveform(samples: pcm16ToFloat(pcm), sampleRate: 16000);
    while (kws.isReady(s)) {
      kws.decode(s);
      if (kws.getResult(s).keyword.isNotEmpty) {
        kws.reset(s);
        _onWake?.call();
        return;
      }
    }
  }

  /// Frees the microphone so the question can be recorded.
  Future<void> pause() async {
    if (_rec == null || _paused) return;
    _paused = true;
    await _sub?.cancel();
    _sub = null;
    await _rec!.stop();
  }

  Future<void> resume() async {
    if (_rec == null || !_paused) return;
    // Start fresh so the end of the last question can't wake Gubbi again.
    _stream?.free();
    _stream = _kws!.createStream();
    _paused = false;
    await _listen();
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    final rec = _rec;
    _rec = null;
    if (rec != null) {
      await rec.stop();
      await rec.dispose();
    }
    _stream?.free();
    _stream = null;
    _kws?.free();
    _kws = null;
  }

  /// Copies the model out of the app bundle (native code needs real files).
  static Future<String> _extract() async {
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/wake');
    await dir.create(recursive: true);
    for (final name in _files) {
      final data = await rootBundle.load('assets/wake/$name');
      final f = File('${dir.path}/$name');
      await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    }
    return dir.path;
  }
}

/// 16-bit little-endian PCM to samples in [-1, 1].
Float32List pcm16ToFloat(Uint8List pcm) {
  final n = pcm.lengthInBytes ~/ 2;
  final bytes = ByteData.sublistView(pcm, 0, n * 2);
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    out[i] = bytes.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return out;
}
