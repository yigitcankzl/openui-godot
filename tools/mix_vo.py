#!/usr/bin/env python3
"""Lays voice-over lines over a music bed and ducks the music under them.

    mix_vo.py music.wav vo_dir out.wav key@seconds [key@seconds ...]

vo_dir/<key>.wav are the levelled lines (openai-fm/level.sh: -22 LUFS, 48 kHz). Each line starts
at its second mark; the music dips DUCK dB (default 7) from 0.15 s before a line to 0.25 s after
it, with short ramps, so the words sit on top without the music pumping. The sum is written as
48 kHz stereo 16-bit; loudness and the limiter are the caller's job (record_demo_v11.sh mix).
Prints each line's start, end and length so the caller can check it fits its beat.
"""
import os
import sys
import wave

import numpy as np
from scipy.signal import resample_poly

RATE = 48000
DUCK = float(os.environ.get("DUCK", "7"))
VO_GAIN = float(os.environ.get("VO_GAIN", "11"))  # dB on top of the -22 LUFS lines: speech about 8 dB over the ducked bed


def read(path):
    with wave.open(path) as w:
        ch, sw, sr, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    data = np.frombuffer(raw, dtype={2: np.int16, 4: np.int32}[sw]).astype(np.float64)
    data = data.reshape(-1, ch) / (2 ** (8 * sw - 1))
    if sr != RATE:
        data = resample_poly(data, RATE, sr, axis=0)
    return data if ch == 2 else np.repeat(data[:, :1], 2, axis=1)


def main():
    music = read(sys.argv[1])
    vo_dir, out = sys.argv[2], sys.argv[3]
    n = len(music)
    voice = np.zeros_like(music)
    duck = np.zeros(n)  # 0..1, how far the music is pulled down
    ramp = int(0.12 * RATE)
    for spec in sys.argv[4:]:
        key, at = spec.split("@")
        line = read(os.path.join(vo_dir, key + ".wav")) * 10 ** (VO_GAIN / 20)
        i0 = int(float(at) * RATE)
        i1 = min(n, i0 + len(line))
        voice[i0:i1] += line[: i1 - i0]
        a, b = max(0, i0 - int(0.15 * RATE)), min(n, i1 + int(0.25 * RATE))
        env = np.ones(b - a)
        r = min(ramp, len(env) // 2)
        env[:r] = np.linspace(0, 1, r)
        env[-r:] = np.linspace(1, 0, r)
        duck[a:b] = np.maximum(duck[a:b], env)
        print(f"{key}: {float(at):.2f}-{i1 / RATE:.2f} s ({len(line) / RATE:.2f} s)")
    gain = 10 ** (-DUCK * duck / 20)
    mix = music * gain[:, None] + voice
    peak = np.max(np.abs(mix))
    if peak > 0.98:
        mix *= 0.98 / peak
    with wave.open(out, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((mix * 32767).astype(np.int16).tobytes())


if __name__ == "__main__":
    main()
