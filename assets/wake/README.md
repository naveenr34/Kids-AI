Offline "Gubbi" wake word (sherpa-onnx keyword spotting, Apache 2.0).

- encoder/decoder/joiner .int8.onnx + tokens.txt: k2-fsa
  sherpa-onnx-kws-zipformer-gigaspeech-3.3M-2024-01-01 (English, GigaSpeech).
  https://github.com/k2-fsa/sherpa-onnx/releases/tag/kws-models
- keywords.txt: "Gubbi" spelled a few ways as BPE tokens, all reported as @GUBBY.
  Regenerate with tool/wake_keywords.py (needs the model's bpe.model).

Tested 2026-12-20 with 3 English synthetic voices: 10 of 12 "Gubby" clips
heard (threshold 0.1, score 2.5), 0 false wakes on 51 other sentences ("chubby", "Gopi", "good boy",
"gummy bear", "buddy", "Gabby"...). Real children's voices still need a check on the tablet.
