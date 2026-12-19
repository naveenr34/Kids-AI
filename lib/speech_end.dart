/// Decides when a child has finished speaking, from microphone loudness
/// readings (dBFS, about every 100 ms). It learns how loud the room is, so a
/// fan or TV in the background does not keep the recording going forever.
class SpeechEndDetector {
  SpeechEndDetector({
    this.quietAfterSpeech = const Duration(milliseconds: 1200),
    this.giveUpWithoutSpeech = const Duration(seconds: 6),
    this.maxLength = const Duration(seconds: 12),
  });
  final Duration quietAfterSpeech, giveUpWithoutSpeech, maxLength;

  double? _floor; // background loudness
  Duration _at = Duration.zero, _lastLoud = Duration.zero;
  int _loudRun = 0;
  bool spoke = false;

  /// Feed one reading taken [step] after the previous one. Returns true when listening should stop.
  bool add(double db, Duration step) {
    _at += step;
    if (db.isNaN || db.isInfinite) db = -100;
    // The floor follows quiet moments quickly and loud ones slowly, so speech does not raise it.
    final f = _floor;
    _floor = f == null ? db : (db < f ? f + (db - f) * 0.5 : f + (db - f) * 0.02);
    // The first 0.3 s only measures the room (she usually starts a moment after the tap).
    final loud = _at > const Duration(milliseconds: 300) && db > _floor! + 10 && db > -55;
    _loudRun = loud ? _loudRun + 1 : 0;
    if (_loudRun >= 2) spoke = true; // two readings in a row, so a click or bump is ignored
    if (loud) _lastLoud = _at;
    if (_at >= maxLength) return true;
    if (spoke) return _at - _lastLoud >= quietAfterSpeech;
    return _at >= giveUpWithoutSpeech;
  }
}
