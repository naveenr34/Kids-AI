import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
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

  Stream<Uint8List> Function()? _source;
  final _agc = Agc();

  /// Audio chunks heard so far (lets tests check the microphone really streams).
  int chunks = 0;

  bool get running => _kws != null;

  /// Starts listening. Returns an error message, or null when listening.
  /// [audio] replaces the microphone (16 kHz mono PCM16), for tests.
  Future<String?> start(void Function() onWake, {Stream<Uint8List> Function()? audio}) async {
    await stop();
    try {
      final AudioRecorder? rec = audio == null ? AudioRecorder() : null;
      if (rec != null && !await rec.hasPermission()) {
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
          maxActivePaths: 8,
        ),
      );
      _stream = _kws!.createStream();
      _rec = rec;
      _source = audio;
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
    _agc.reset();
    final stream = _source != null
        ? _source!()
        : await _rec!.startStream(
            const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1),
          );
    _sub = stream.listen(_feed);
  }

  void _feed(Uint8List pcm) {
    final kws = _kws, s = _stream;
    if (kws == null || s == null || _paused) return;
    chunks++;
    s.acceptWaveform(samples: _agc.apply(pcm16ToFloat(pcm)), sampleRate: 16000);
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
    if (_kws == null || _paused) return;
    _paused = true;
    await _sub?.cancel();
    _sub = null;
    await _rec?.stop();
  }

  Future<void> resume() async {
    if (_kws == null || !_paused) return;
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
    _source = null;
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

/// Lifts quiet speech (a child a metre or two from the tablet) to a level the
/// model hears well. Fast attack, slow release; at most 30x so silence stays quiet.
/// Tested in tool/wake_eval.py: quiet clips went from 17 to 30 of 36 heard.
class Agc {
  static const target = 0.5, maxGain = 30.0;
  double _peak = 0;

  void reset() => _peak = 0;

  Float32List apply(Float32List x) {
    var p = 0.0;
    for (final v in x) {
      final a = v.abs();
      if (a > p) p = a;
    }
    final d = math.pow(0.95, x.length / 1600).toDouble(); // release time doesn't depend on chunk size
    _peak = p > _peak ? p : _peak * d + p * (1 - d);
    final g = math.min(maxGain, target / math.max(_peak, 1e-4));
    for (var i = 0; i < x.length; i++) {
      x[i] = (x[i] * g).clamp(-1.0, 1.0);
    }
    return x;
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
