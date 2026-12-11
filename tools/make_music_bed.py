#!/usr/bin/env python3
"""Writes the demo video's quiet music bed as a 48 kHz stereo WAV (stdlib only).

    python3 tools/make_music_bed.py out.wav [seconds] [warm]

An original, generated loop (no third-party audio): a soft A minor - F - C - G pad with a
plucked arpeggio and a simple feedback-delay room, at 84 BPM (one chord per bar). The
recording script mixes it far under the game's own sounds. `warm` (demo v10) plays a lighter
C major loop instead: Cmaj7 - Am7 - Fmaj7 - G6 at 92 BPM.
"""
import math
import struct
import sys
import wave

RATE = 48000
BAR = 60.0 / 84.0 * 4  # four beats
CHORDS = [  # (bass, pad notes) in Hz
    (110.00, (220.00, 261.63, 329.63)),  # Am
    (87.31, (174.61, 220.00, 261.63)),  # F
    (130.81, (196.00, 261.63, 329.63)),  # C
    (98.00, (196.00, 246.94, 293.66)),  # G
]
ARP = (0, 1, 2, 1, 2, 1, 0, 1)  # eighth notes, indexes into the pad chord
WARM_BAR = 60.0 / 92.0 * 4
WARM_CHORDS = [
    (130.81, (329.63, 392.00, 493.88)),  # Cmaj7
    (110.00, (261.63, 329.63, 392.00)),  # Am7
    (87.31, (220.00, 261.63, 329.63)),  # Fmaj7
    (98.00, (246.94, 293.66, 329.63)),  # G6
]


def render(seconds: float, warm: bool = False) -> list:
    chords, bar = (WARM_CHORDS, WARM_BAR) if warm else (CHORDS, BAR)
    bass_gain, arp_gain = (0.06, 0.04) if warm else (0.09, 0.05)
    n = int(seconds * RATE)
    left = [0.0] * n
    right = [0.0] * n

    def add(start: float, length: float, freq: float, gain: float, attack: float, release: float,
            pan: float, decay: float = 0.0, partials=((1, 1.0), (2, 0.18), (3, 0.06))) -> None:
        i0 = max(0, int(start * RATE))
        i1 = min(n, int((start + length + release) * RATE))
        lg = gain * math.cos((pan + 1) * math.pi / 4)
        rg = gain * math.sin((pan + 1) * math.pi / 4)
        for i in range(i0, i1):
            t = i / RATE - start
            env = min(1.0, t / attack) if attack > 0 else 1.0
            if t > length:
                env *= max(0.0, 1.0 - (t - length) / release)
            if decay > 0:
                env *= math.exp(-decay * t)
            s = 0.0
            for k, a in partials:
                s += a * math.sin(2 * math.pi * freq * k * t)
            left[i] += s * env * lg
            right[i] += s * env * rg

    bars = int(math.ceil(seconds / bar))
    for b in range(bars):
        bass, pad = chords[b % len(chords)]
        t0 = b * bar
        # pad: slow swell that overlaps the next bar, so chords crossfade instead of dipping
        for j, f in enumerate(pad):
            for detune, pan in ((0.998, -0.5), (1.002, 0.5)):
                add(t0, bar, f * detune, 0.055, 1.1, 1.4, pan + (j - 1) * 0.15)
        add(t0, bar, bass, bass_gain, 0.4, 1.0, 0.0, partials=((1, 1.0), (2, 0.25)))
        # arpeggio: soft plucked bells an octave up
        step = bar / len(ARP)
        for k, idx in enumerate(ARP):
            add(t0 + k * step, step * 0.9, pad[idx] * 2, arp_gain, 0.006, 0.25, (k % 2) * 0.6 - 0.3,
                decay=3.2, partials=((1, 1.0), (2, 0.12), (4, 0.03)))

    # a small room: two feedback delays per channel
    for buf, delays in ((left, (0.113, 0.197)), (right, (0.131, 0.173))):
        for d in delays:
            off = int(d * RATE)
            for i in range(off, n):
                buf[i] += buf[i - off] * 0.28
    # fade in and out, then normalise to -3 dBFS
    fade = int(1.5 * RATE)
    for i in range(min(fade, n)):
        g = i / fade
        left[i] *= g
        right[i] *= g
        left[n - 1 - i] *= g
        right[n - 1 - i] *= g
    peak = max(max(abs(x) for x in left), max(abs(x) for x in right), 1e-9)
    scale = 0.707 / peak
    return [(l * scale, r * scale) for l, r in zip(left, right)]


def main() -> None:
    out = sys.argv[1]
    seconds = float(sys.argv[2]) if len(sys.argv) > 2 else 64.0
    frames = render(seconds, warm=len(sys.argv) > 3 and sys.argv[3] == "warm")
    with wave.open(out, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<hh", int(l * 32767), int(r * 32767)) for l, r in frames))
    print(f"music bed: {out} ({seconds:.1f} s)")


if __name__ == "__main__":
    main()
