import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Gubbi's short bird sounds (assets/sounds), made by tool/make_sounds.py.
/// Separate from her voice, so a chirp never cuts an answer short.
class Sfx {
  Sfx({this.enabled = true});

  /// Off in tests, where there is no audio player.
  final bool enabled;
  late final _player = AudioPlayer(playerId: 'gubbi-sfx');
  bool _muted = false;

  /// Silence while the mic listens, so the chirps aren't recorded.
  set muted(bool v) {
    _muted = v;
    if (v) stop();
  }

  Future<void> play(String name) => _go(AssetSource('sounds/$name.wav'));

  /// Plays a clip from the app's assets, for example a pre-made voice line.
  Future<void> playAsset(String path) => _go(AssetSource(path));

  Future<void> _go(Source src) async {
    if (!enabled || _muted) return;
    try {
      await _player.stop();
      await _player.play(src);
    } catch (e) {
      debugPrint('Gubbi sound failed: $e'); // a missing chirp must never break the app
    }
  }

  Future<void> stop() async {
    if (!enabled) return;
    try {
      await _player.stop();
    } catch (_) {}
  }
}
