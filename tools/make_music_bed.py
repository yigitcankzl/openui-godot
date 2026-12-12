#!/usr/bin/env python3
"""Writes the demo video's music as a 48 kHz stereo WAV.

    python3 tools/make_music_bed.py out.wav [seconds] [warm]
    python3 tools/make_music_bed.py out.wav seconds game SECTIONS [ACCENTS] [WHOOSHES]

An original, generated loop (no third-party audio): a soft A minor - F - C - G pad with a
plucked arpeggio and a simple feedback-delay room, at 84 BPM (one chord per bar). The
recording script mixes it far under the game's own sounds. `warm` (demo v10) plays a lighter
C major loop instead: Cmaj7 - Am7 - Fmaj7 - G6 at 92 BPM. Both are stdlib only.

`game` (demo v10c, needs numpy and scipy) is an upbeat game-trailer track cut to the picture:
124 BPM, four-on-the-floor kick, clap on 2 and 4, hats, a pumping bass, offbeat chord stabs and a
square-wave lead hook over Am - F - C - G, with kick sidechain ducking and a light reverb.
SECTIONS is a comma list of start:kind (kinds: intro, groove, peak, break, logo); the bar grid
restarts at every section, a riser leads into it, and peak and logo sections get a 0.4 s stop
before them and an impact on their first beat. ACCENTS (keycap presses) get a chord stab and
WHOOSHES (card swipes) a noise sweep, both comma lists of seconds.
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


def render_game(seconds: float, sections: list, accents: list, whooshes: list) -> list:
    import numpy as np
    from scipy import signal

    sr = RATE
    n = int(seconds * sr)
    rng = np.random.default_rng(7)
    beat = 60.0 / 124.0
    step = beat / 4  # sixteenth
    mtof = lambda m: 440.0 * 2 ** ((m - 69) / 12)  # noqa: E731
    roots = [45, 41, 48, 43]  # A F C G (MIDI, octave 2)
    chords = [(57, 60, 64), (53, 57, 60), (60, 64, 67), (55, 59, 62)]
    hook = [  # 16 sixteenths per bar, MIDI or None
        [76, None, 81, None, 84, None, 83, 81, None, 76, None, 79, None, 81, None, None],
        [77, None, 81, None, 84, None, 81, 77, None, 76, None, 77, None, 72, None, None],
        [76, None, 79, None, 84, None, 83, 79, None, 76, None, 79, None, 84, None, None],
        [74, None, 79, None, 83, None, 81, 79, None, 74, None, 76, None, 79, 81, 83],
    ]
    bus = {k: np.zeros((n, 2)) for k in ("drums", "bass", "music", "fx", "send")}
    kicks = []

    def put(name, t, mono, gain=1.0, pan=0.0, send=0.0):
        i0 = int(t * sr)
        if i0 >= n or i0 + len(mono) <= 0:
            return
        a, b = max(0, -i0), min(len(mono), n - i0)
        lg, rg = gain * math.cos((pan + 1) * math.pi / 4), gain * math.sin((pan + 1) * math.pi / 4)
        seg = mono[a:b]
        bus[name][i0 + a:i0 + b, 0] += seg * lg
        bus[name][i0 + a:i0 + b, 1] += seg * rg
        if send:
            bus["send"][i0 + a:i0 + b, 0] += seg * lg * send
            bus["send"][i0 + a:i0 + b, 1] += seg * rg * send

    def tt(dur):
        return np.arange(int(dur * sr)) / sr

    def bp(x, lo, hi):
        return signal.sosfilt(signal.butter(2, [lo, hi], "bandpass", fs=sr, output="sos"), x)

    def hp(x, f):
        return signal.sosfilt(signal.butter(2, f, "highpass", fs=sr, output="sos"), x)

    def lp(x, f):
        return signal.sosfilt(signal.butter(2, f, "lowpass", fs=sr, output="sos"), x)

    def kick(t, g=1.0):
        x = tt(0.45)
        f = 45 + 95 * np.exp(-x * 38)
        body = np.sin(2 * np.pi * np.cumsum(f) / sr) * np.exp(-x * 7.5)
        click = hp(rng.standard_normal(len(x)), 2500) * np.exp(-x * 400) * 0.25
        put("drums", t, np.tanh(1.6 * (body + click)) * 0.95 * g)
        kicks.append(t)

    def clap(t, g=1.0):
        x = tt(0.3)
        env = sum(np.exp(-np.clip(x - d, 0, None) * 60) * (x >= d) for d in (0, 0.011, 0.022)) / 2.2
        env = env + 0.6 * np.exp(-x * 14) * (x >= 0.03)
        noise = bp(rng.standard_normal(len(x)), 900, 5200)
        put("drums", t, noise * env * 0.55 * g, send=0.35)

    def hat(t, g=1.0, open_=False):
        x = tt(0.25 if open_ else 0.06)
        noise = hp(rng.standard_normal(len(x)), 7000)
        put("drums", t, noise * np.exp(-x * (14 if open_ else 70)) * 0.22 * g, pan=0.25, send=0.05)

    def crash(t, g=1.0):
        x = tt(2.2)
        put("fx", t, hp(rng.standard_normal(len(x)), 4500) * np.exp(-x * 1.9) * 0.32 * g, send=0.3)

    def impact(t):
        x = tt(1.4)
        f = 34 + 40 * np.exp(-x * 9)
        boom = np.sin(2 * np.pi * np.cumsum(f) / sr) * np.exp(-x * 2.6)
        put("fx", t, np.tanh(1.8 * boom) * 0.9)
        crash(t, 1.2)
        kick(t, 1.1)

    def saw(freq, dur, harm=24):
        x = tt(dur)
        out = np.zeros(len(x))
        for k in range(1, harm + 1):
            if freq * k > 9000:
                break
            out += np.sin(2 * np.pi * freq * k * x) / k
        return out * 0.6

    def square(freq, dur, duty=0.25):
        x = tt(dur)
        ph = (freq * x) % 1.0
        sq = np.where(ph < duty, 1.0, -1.0)
        return lp(sq, 7000) * 0.35

    def bass(t, midi, dur, g=1.0, cutoff=900):
        x = tt(dur)
        tone = saw(mtof(midi), dur, 12) + 0.5 * np.sin(2 * np.pi * mtof(midi) * x)
        env = np.minimum(1, x / 0.004) * np.exp(-x * 5)
        put("bass", t, lp(tone, cutoff) * env * 0.55 * g)

    def stab(t, chord, dur=0.16, g=1.0):
        x = tt(dur + 0.15)
        tone = sum(saw(mtof(m), dur + 0.15, 16) for m in chord) / 3
        env = np.minimum(1, x / 0.003) * np.exp(-x * 16)
        put("music", t, lp(tone, 3800) * env * 0.42 * g, pan=-0.2, send=0.25)
        put("music", t + 0.012, lp(tone, 3800) * env * 0.3 * g, pan=0.35)

    def pad(t, chord, dur, g=1.0):
        x = tt(dur)
        tone = sum(saw(mtof(m) * d, dur, 10) for m in chord for d in (0.997, 1.003)) / 6
        env = np.minimum(1, x / 0.3) * np.minimum(1, (dur - x) / 0.4).clip(0)
        put("music", t, lp(tone, 2200) * env * 0.35 * g, send=0.3)

    def lead(t, midi, dur, g=1.0):
        x = tt(dur)
        vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * x) * np.minimum(1, x / 0.15)
        ph = np.cumsum(mtof(midi) * vib) / sr
        sq = np.where(ph % 1.0 < 0.25, 1.0, -1.0) * 0.6 + np.where((ph * 2.003) % 1.0 < 0.5, 1.0, -1.0) * 0.25
        env = np.minimum(1, x / 0.004) * np.exp(-x * 3.2) * np.minimum(1, (dur - x) / 0.02).clip(0)
        put("music", t, lp(sq, 6500) * env * 0.22 * g, pan=0.1, send=0.3)

    def arp(t, midi, g=1.0):
        put("music", t, square(mtof(midi), step * 0.9, 0.125) * np.exp(-tt(step * 0.9) * 12) * 0.5 * g, pan=-0.3, send=0.2)

    def riser(t_end, dur):
        x = tt(dur)
        p = x / dur
        noise = rng.standard_normal(len(x))
        bright = hp(noise, 3000)
        dark = bp(noise, 300, 2500)
        sweep = np.sin(2 * np.pi * np.cumsum(220 * 2 ** (2.4 * p)) / sr) * 0.25
        mono = ((1 - p) * dark + p * bright * 1.3 + sweep) * p ** 2.2 * 0.38
        put("fx", t_end - dur, mono, send=0.2)

    def whoosh(t):
        x = tt(0.5)
        p = x / 0.5
        noise = bp(rng.standard_normal(len(x)), 700, 6000)
        env = np.sin(np.pi * p) ** 2
        mono = noise * env * 0.4
        put("fx", t - 0.25, mono * (1 - p) * 1.4, pan=-0.6)
        put("fx", t - 0.25, mono * p * 1.4, pan=0.6)

    starts = [a for a, _ in sections] + [seconds]
    gaps = []  # the stops before peak and logo sections
    for si, (a, kind) in enumerate(sections):
        b = starts[si + 1]
        stop = b - 0.4 if si + 1 < len(sections) and sections[si + 1][1] in ("peak", "logo") else b
        if stop < b:
            gaps.append((stop, b))
        if si + 1 < len(sections):
            riser(stop, 1.4 if stop < b else 0.9)
        if kind in ("peak", "logo"):
            impact(a)
        elif kind == "groove" and si > 0:
            crash(a, 0.6)
        bar = 4 * beat
        nbars = int(math.ceil((stop - a) / bar)) + 1
        for k in range(nbars):
            t0 = a + k * bar
            ci = k % 4
            if kind == "logo":
                if k == 0:
                    pad(t0, (60, 64, 67, 72), min(4.2, b - t0))
                    bass(t0, 36, 2.5, 1.2, 600)
                    for j, m in enumerate((84, 79, 76, 72)):
                        lead(t0 + 0.12 + j * step * 2, m, step * 2.4)
                continue
            for q in range(16):
                t = t0 + q * step
                if t >= stop:
                    break
                bt = q % 4 == 0
                beatno = q // 4
                pre = t - a
                if kind == "break":
                    if q == 0:
                        pad(t, chords[ci], min(bar, stop - t))
                    roll = (stop - t) < 1.6
                    if roll and (q % 2 == 0 or (stop - t) < 0.8):
                        clap(t, 0.35 + 0.5 * (1 - (stop - t) / 1.6))
                    if q % 2 == 0:
                        arp(t, chords[ci][(q // 2) % 3] + 12, 0.6)
                    continue
                full = kind in ("groove", "peak") or (kind == "intro" and pre >= 2.0)
                if bt and full:
                    kick(t)
                if bt and beatno in (1, 3) and (kind != "intro" or pre >= 4.0):
                    clap(t)
                if q % 2 == 0:
                    hat(t, 0.5 if bt else 0.9)
                elif kind == "peak":
                    hat(t, 0.45)
                if kind == "peak" and q % 4 == 2:
                    hat(t, 0.7, open_=True)
                if (q % 2 == 0 and kind != "intro") or (kind == "intro" and q % 4 == 2):
                    oct_ = 12 if q in (6, 14) else 0
                    bass(t, roots[ci] + oct_, step * 1.8, 0.8 if kind == "intro" else 1.0, 500 if kind == "intro" else 950)
                if kind in ("groove", "peak") and q % 4 == 2:
                    stab(t, chords[ci], g=0.8 if kind == "groove" else 1.0)
                if kind in ("groove", "peak"):
                    m = hook[ci][q]
                    if m is not None:
                        lead(t, m, step * 2.2, 1.0 if kind == "groove" else 1.15)
                        if kind == "peak":
                            lead(t, m - 12, step * 2.2, 0.5)
                if kind in ("intro", "peak"):
                    arp(t, chords[ci][q % 3] + (24 if kind == "intro" else 12), 0.45 if kind == "intro" else 0.35)
    for t in accents:
        stab(t, (69, 72, 76), dur=0.22, g=1.3)
        clap(t, 0.7)
    for t in whooshes:
        whoosh(t)

    # sidechain: everything but the drums ducks under each kick
    x = np.arange(n) / sr
    duck = np.ones(n)
    for tk in kicks:
        i0 = int(tk * sr)
        i1 = min(n, i0 + int(0.35 * sr))
        if i0 < n:
            duck[i0:i1] = np.minimum(duck[i0:i1], 1 - 0.6 * np.exp(-x[: i1 - i0] / 0.09))
    duck2 = 1 - (1 - duck) * 0.5
    # light reverb: a short decaying-noise impulse response per channel
    ir_t = np.arange(int(1.3 * sr)) / sr
    wet = np.zeros((n, 2))
    for c in range(2):
        ir = rng.standard_normal(len(ir_t)) * np.exp(-ir_t / 0.32)
        ir = lp(ir, 6000)
        ir /= np.sqrt(np.sum(ir**2))
        wet[:, c] = signal.fftconvolve(bus["send"][:, c], ir)[:n] * 0.5
    mix = bus["drums"] + bus["bass"] * duck[:, None] + bus["music"] * duck2[:, None] + bus["fx"] * duck2[:, None] + wet * duck2[:, None]
    for c in range(2):
        mix[:, c] = hp(mix[:, c], 28)
    for g0, g1 in gaps:  # a hard stop: everything (tails too) drops out until the next downbeat
        i0, i1 = int(g0 * sr), int(g1 * sr) - 1
        ramp = int(0.025 * sr)
        mix[i0:i0 + ramp] *= np.linspace(1, 0.03, ramp)[:, None]
        mix[i0 + ramp:i1] *= 0.03
    mix = np.tanh(mix * 1.1) / 1.1
    fade = int(0.02 * sr)
    mix[:fade] *= np.linspace(0, 1, fade)[:, None]
    tail = int(1.2 * sr)
    mix[-tail:] *= np.linspace(1, 0, tail)[:, None] ** 2
    mix *= 0.891 / max(np.max(np.abs(mix)), 1e-9)
    return [tuple(r) for r in mix]


def main() -> None:
    out = sys.argv[1]
    seconds = float(sys.argv[2]) if len(sys.argv) > 2 else 64.0
    mode = sys.argv[3] if len(sys.argv) > 3 else ""
    if mode == "game":
        floats = lambda i: [float(v) for v in sys.argv[i].split(",") if v] if len(sys.argv) > i else []  # noqa: E731
        sections = [(float(a), k) for a, k in (c.split(":") for c in sys.argv[4].split(","))]
        frames = render_game(seconds, sections, floats(5), floats(6))
    else:
        frames = render(seconds, warm=mode == "warm")
    with wave.open(out, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<hh", int(l * 32767), int(r * 32767)) for l, r in frames))
    print(f"music bed: {out} ({seconds:.1f} s)")


if __name__ == "__main__":
    main()
