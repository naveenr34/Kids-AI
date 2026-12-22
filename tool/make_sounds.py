"""Makes Gubbi's sparrow sounds (assets/sounds/*.wav) from code.

Our own synthesised chirps, so there is no licence to check. Deterministic:
running it again gives the same files. Run: python3 tool/make_sounds.py
"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds"


def chirp(f0, f1, dur, vol=0.5, vib=0.0, vib_hz=0.0):
    """One sweep from f0 to f1 Hz with a soft attack and decay, plus a quiet overtone."""
    n = int(RATE * dur)
    out, phase = [], 0.0
    for i in range(n):
        t = i / n
        f = f0 + (f1 - f0) * (t * t * (3 - 2 * t))  # smooth sweep
        if vib:
            f *= 1 + vib * math.sin(2 * math.pi * vib_hz * i / RATE)
        phase += 2 * math.pi * f / RATE
        env = min(1.0, t / 0.12) * (1 - t) ** 1.6
        out.append(vol * env * (math.sin(phase) + 0.18 * math.sin(2 * phase)))
    return out


def rest(dur):
    return [0.0] * int(RATE * dur)


def seq(*parts):
    s = []
    for p in parts:
        s.extend(p)
    return s


def save(name, samples):
    peak = max(1e-9, max(abs(x) for x in samples))
    k = 0.8 / peak if peak > 0.8 else 1.0
    tail = rest(0.03)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(x * k * 32767)) for x in samples + tail))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    rnd = random.Random(7)
    # Tap sounds: each tap picks one of these.
    save("chirp", seq(chirp(3200, 4600, 0.09), rest(0.04), chirp(3400, 4800, 0.08)))
    save("chirp_double", seq(chirp(4200, 3000, 0.07), rest(0.03), chirp(4400, 3100, 0.07), rest(0.05), chirp(3600, 5000, 0.1)))
    save("trill", seq(*[seq(chirp(3800 + rnd.randint(-200, 200), 4500, 0.045, 0.4), rest(0.015)) for _ in range(9)]))
    save("tweet_up", chirp(2200, 5200, 0.28, vib=0.03, vib_hz=28))
    save("whistle", seq(chirp(1800, 2600, 0.22, 0.45), rest(0.05), chirp(2600, 1900, 0.25, 0.45)))
    save("wheee", chirp(1500, 3800, 0.75, 0.45, vib=0.04, vib_hz=7))
    save("giggle", seq(*[seq(chirp(3600 - 180 * i, 3300 - 180 * i, 0.06, 0.5), rest(0.05)) for i in range(6)]))
    save("peep", chirp(5200, 5000, 0.06, 0.4))
    save("puff", seq(chirp(900, 600, 0.18, 0.35), rest(0.03), chirp(4000, 4600, 0.06, 0.4)))
    save("pop", chirp(1200, 2400, 0.05, 0.5))
    # Feelings: used by Gubbi's moods.
    save("puzzled", seq(chirp(2400, 2600, 0.12, 0.45), rest(0.06), chirp(2600, 3600, 0.2, 0.45)))
    save("sleepy", seq(chirp(2600, 1800, 0.35, 0.35), rest(0.08), chirp(1900, 1300, 0.45, 0.3)))
    save("hmm", chirp(1400, 1600, 0.3, 0.3, vib=0.02, vib_hz=6))
    save("finale", seq(chirp(2000, 3000, 0.12), chirp(3000, 4000, 0.12), chirp(4000, 5200, 0.12), rest(0.05),
                       *[seq(chirp(4800, 5400, 0.05, 0.4), rest(0.02)) for _ in range(5)], chirp(5200, 3000, 0.3)))
    save("soft_chirp", seq(chirp(3600, 4200, 0.07, 0.25), rest(0.05), chirp(3800, 4300, 0.06, 0.2)))


if __name__ == "__main__":
    main()
