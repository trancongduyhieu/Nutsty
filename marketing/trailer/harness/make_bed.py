#!/usr/bin/env python3
"""Build public/music/bed-arct.wav, the cinematic trailer's music bed.

"Cinematic Intro" by arctsound (Pixabay) is ~7 s short of the trailer, so one boom cycle is
spliced in: the track plays to its 30.941 s boom and continues from its 23.650 s boom, with the
join (a 20 ms crossfade) hidden under the boom. Booms then land every ~7.3 s and the final hit at
54.254 s (frame 1628), which is where Cinematic.tsx puts its cuts and the logo.
Run from marketing/trailer: python3 harness/make_bed.py
"""
import subprocess
import wave

import numpy as np

SR = 48000
SRC = "public/music/arctsound-cinematic-intro.mp3"
OUT = "public/music/bed-arct.wav"

raw = subprocess.run(["ffmpeg", "-v", "error", "-i", SRC, "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"],
                     capture_output=True, check=True).stdout
x = np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)
a, b, k = int((30.941 - 0.010) * SR), int((23.650 - 0.010) * SR), int(0.020 * SR)
w = np.linspace(0, 1, k)[:, None]
head, tail = x[:a].copy(), x[b:].copy()
head[-k:] = head[-k:] * (1 - w) + tail[:k] * w
y = np.clip(np.concatenate([head, tail[k:]]), -1, 1)
with wave.open(OUT, "wb") as f:
    f.setnchannels(2)
    f.setsampwidth(2)
    f.setframerate(SR)
    f.writeframes((y * 32767).astype(np.int16).tobytes())
print(f"{OUT}: {len(y) / SR:.2f} s")
