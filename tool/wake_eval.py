"""Checks the "Gubbi" wake word on a folder of 16 kHz WAV clips, the same way the app does
(100 ms chunks, the Agc from lib/wake.dart, the model in assets/wake/).

Usage: python tool/wake_eval.py CLIPS_DIR [gain]
Clips whose name starts with "pos" should wake Gubbi, all others should not.
Needs: pip install sherpa-onnx soundfile numpy
"""
import glob
import os
import sys

import numpy as np
import sherpa_onnx
import soundfile as sf

M = "assets/wake/"
THRESHOLD, SCORE, PATHS = 0.1, 2.5, 8  # keep in sync with lib/wake.dart


class Agc:  # mirror of Agc in lib/wake.dart
    target, max_gain = 0.5, 30.0

    def __init__(self):
        self.peak = 0.0

    def __call__(self, x):
        p = float(np.abs(x).max()) if len(x) else 0.0
        d = 0.95 ** (len(x) / 1600)
        self.peak = p if p > self.peak else self.peak * d + p * (1 - d)
        g = min(self.max_gain, self.target / max(self.peak, 1e-4))
        return np.clip(x * g, -1, 1).astype(np.float32)


def main():
    folder, gain = sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
    kws = sherpa_onnx.KeywordSpotter(
        tokens=M + "tokens.txt", encoder=M + "encoder.int8.onnx", decoder=M + "decoder.int8.onnx",
        joiner=M + "joiner.int8.onnx", keywords_file=M + "keywords.txt",
        keywords_threshold=THRESHOLD, keywords_score=SCORE, max_active_paths=PATHS, num_threads=2)
    ok = bad = 0
    for f in sorted(glob.glob(os.path.join(folder, "*.wav"))):
        a, sr = sf.read(f, dtype="float32")
        assert sr == 16000, f
        x = np.concatenate([np.zeros(16000, np.float32), a * gain, np.zeros(16000, np.float32)]).astype(np.float32)
        s, agc, woke = kws.create_stream(), Agc(), False
        for i in range(0, len(x), 1600):
            s.accept_waveform(16000, agc(x[i:i + 1600]))
            while kws.is_ready(s):
                kws.decode_stream(s)
                if kws.get_result(s):
                    woke = True
        want = os.path.basename(f).startswith("pos")
        ok += woke == want
        bad += woke != want
        print(("ok  " if woke == want else "MISS" if want else "FALSE"), os.path.basename(f))
    print(f"{ok} right, {bad} wrong")


if __name__ == "__main__":
    main()
