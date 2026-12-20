import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kids_ai/wake.dart';

void main() {
  test('16-bit PCM becomes samples between -1 and 1', () {
    final pcm = Uint8List.fromList([0x00, 0x00, 0xff, 0x7f, 0x00, 0x80, 0x00, 0x40]);
    final f = pcm16ToFloat(pcm);
    expect(f.length, 4);
    expect(f[0], 0);
    expect(f[1], closeTo(1, 0.001));
    expect(f[2], -1);
    expect(f[3], 0.5);
  });

  test('wake word model files are bundled and every keyword is Gubbi', () {
    for (final n in ['encoder.int8.onnx', 'decoder.int8.onnx', 'joiner.int8.onnx', 'tokens.txt', 'keywords.txt']) {
      expect(File('assets/wake/$n').existsSync(), isTrue, reason: n);
    }
    final tokens = File('assets/wake/tokens.txt').readAsLinesSync().map((l) => l.split(' ').first).toSet();
    final lines = File('assets/wake/keywords.txt').readAsLinesSync().where((l) => l.trim().isNotEmpty);
    expect(lines, isNotEmpty);
    for (final l in lines) {
      expect(l, endsWith('@GUBBY'));
      for (final t in l.replaceAll(' @GUBBY', '').split(' ')) {
        expect(tokens, contains(t), reason: 'token $t in "$l"');
      }
    }
  });
}
