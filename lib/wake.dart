import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:porcupine_flutter/porcupine.dart';
import 'package:porcupine_flutter/porcupine_error.dart';
import 'package:porcupine_flutter/porcupine_manager.dart';

/// Listens on the tablet itself for "Gubbi" (Picovoice Porcupine).
/// No audio leaves the device while waiting for the wake word.
///
/// Needs a free Picovoice AccessKey (console.picovoice.ai) entered in the
/// grown-ups settings, and the trained "Gubbi" keyword files placed at
/// assets/wake/gubbi_android.ppn and assets/wake/gubbi_ios.ppn.
/// Until those files exist, the built-in word "Bumblebee" is used for testing.
class WakeWord {
  PorcupineManager? _mgr;
  bool usingGubbi = false;

  Future<String?> start(String accessKey, void Function() onWake) async {
    await stop();
    try {
      final custom = await _extract(Platform.isIOS ? 'assets/wake/gubbi_ios.ppn' : 'assets/wake/gubbi_android.ppn');
      if (custom != null) {
        _mgr = await PorcupineManager.fromKeywordPaths(accessKey, [custom], (_) => onWake(), sensitivities: [0.6]);
        usingGubbi = true;
      } else {
        _mgr = await PorcupineManager.fromBuiltInKeywords(accessKey, [BuiltInKeyword.BUMBLEBEE], (_) => onWake());
        usingGubbi = false;
      }
      await _mgr!.start();
      return null;
    } on PorcupineException catch (e) {
      _mgr = null;
      return e.message;
    }
  }

  Future<void> pause() async => _mgr?.stop();
  Future<void> resume() async => _mgr?.start();

  Future<void> stop() async {
    await _mgr?.delete();
    _mgr = null;
  }

  static Future<String?> _extract(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      final f = File('${(await getApplicationSupportDirectory()).path}/${asset.split('/').last}');
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return f.path;
    } catch (_) {
      return null; // keyword file not bundled yet
    }
  }
}
