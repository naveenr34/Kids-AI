"""Writes assets/wake/keywords.txt for the sherpa-onnx wake word.

Usage: python tool/wake_keywords.py path/to/bpe.model
(bpe.model ships in sherpa-onnx-kws-zipformer-gigaspeech-3.3M-2024-01-01.)
"""
import sys

import sentencepiece as spm

# Ways a child (or an Indian accent) may say ಗುಬ್ಬಿ. All wake the app as GUBBY.
SPELLINGS = ["GUBBY", "GUBBI", "GOOBY", "GUBBEE"]  # not GABBY: a common name, woke the app

sp = spm.SentencePieceProcessor(model_file=sys.argv[1])
with open("assets/wake/keywords.txt", "w") as f:
    for w in SPELLINGS:
        f.write(" ".join(sp.encode(w, out_type=str)) + " @GUBBY\n")
