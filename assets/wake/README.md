Offline "Gubbi" wake word (sherpa-onnx keyword spotting, Apache 2.0).

- encoder/decoder/joiner .int8.onnx + tokens.txt: k2-fsa
  sherpa-onnx-kws-zipformer-gigaspeech-3.3M-2024-01-01 (English, GigaSpeech).
  https://github.com/k2-fsa/sherpa-onnx/releases/tag/kws-models
- keywords.txt: "Gubbi" spelled a few ways as BPE tokens, all reported as @GUBBY.
  Regenerate with tool/wake_keywords.py (needs the model's bpe.model).

Tested 2026-12-21 with tool/wake_eval.py on 153 Piper clips (3 voices, adult plus
child-pitched copies made with WORLD), played at 10% volume: 30 of 36 "Gubbi" clips
woke it, 4 of 117 other sentences did ("Goodbye daddy", "Gabby"). Settings: threshold 0.1,
score 2.5, 8 active paths, automatic gain (Agc in lib/wake.dart).
integration_test/wake_test.dart replays 7 of these clips on the Android emulator.
Real children's voices still need a check on the tablet.
