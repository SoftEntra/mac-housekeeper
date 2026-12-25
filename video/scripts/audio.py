"""Synthesises the promo's music and sound effects. Every sound is original, so nothing needs a licence.

    pip install numpy scipy soundfile
    python scripts/audio.py

The music runs at 100 BPM for 128 beats (76.8 s). Section starts match BEATS in src/timeline.ts.
The chimes use the same notes as the app (App/Sources/DesignSystem/Sound.swift).
"""
import pathlib

import numpy as np
import soundfile as sf
from scipy.signal import butter, fftconvolve, sosfilt

SR = 44_100
BEAT = 0.6
TOTAL = 128
rng = np.random.default_rng(7)
public = pathlib.Path(__file__).parent.parent / "public"
(public / "sfx").mkdir(parents=True, exist_ok=True)


# ---------- helpers ----------
def midi(n):
    return 440 * 2 ** ((n - 69) / 12)


def t_axis(sec):
    return np.arange(int(sec * SR)) / SR


def lowpass(x, hz, order=2):
    return sosfilt(butter(order, min(hz, SR * 0.45), "low", fs=SR, output="sos"), x, axis=0)


def highpass(x, hz, order=2):
    return sosfilt(butter(order, hz, "high", fs=SR, output="sos"), x, axis=0)


def bandpass(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], "band", fs=SR, output="sos"), x, axis=0)


def add(buf, x, sec, gain=1.0, pan=0.0):
    if x.ndim == 1:
        angle = (pan + 1) * np.pi / 4
        x = np.stack([x * np.cos(angle), x * np.sin(angle)], 1) * 1.2
    i = int(sec * SR)
    n = min(len(x), len(buf) - i)
    if n > 0:
        buf[i:i + n] += x[:n] * gain


def reverb(x, seconds=2.6, bright=5200, pre=0.018):
    n = int(seconds * SR)
    decay = np.exp(-np.linspace(0, 6.5, n))[:, None]
    ir = lowpass(rng.standard_normal((n, 2)) * decay, bright)
    ir = highpass(ir, 220)
    ir = np.vstack([np.zeros((int(pre * SR), 2)), ir])
    ir /= np.sqrt((ir ** 2).sum(0))
    return np.stack([fftconvolve(x[:, c], ir[:, c])[:len(x)] for c in range(2)], 1)


def saw(freq, sec, partials=24, phase=0.0):
    t = t_axis(sec)
    out = np.zeros_like(t)
    for k in range(1, partials + 1):
        if freq * k > 9000:
            break
        out += np.sin(2 * np.pi * freq * k * t + phase * k) / k
    return out * 0.6


# ---------- instruments ----------
def pad(notes, sec, cutoff=1300):
    n = int((sec + 0.9) * SR)
    out = np.zeros((n, 2))
    for note in notes:
        for det, pan in ((-0.07, -0.8), (0.0, 0.0), (0.07, 0.8)):
            v = saw(midi(note + det), sec + 0.9, 14, rng.uniform(0, 6))
            add(out, v[:n], 0, 0.2, pan)
    env = np.minimum(1, np.arange(n) / (0.35 * SR)) * np.minimum(1, (n - np.arange(n)) / (0.9 * SR))
    return lowpass(out, cutoff) * env[:, None]


def pluck(note, sec=0.7, bright=1.0):
    t = t_axis(sec)
    f = midi(note)
    mod = np.sin(2 * np.pi * f * 2 * t) * 1.6 * bright * np.exp(-t / 0.07)
    body = np.sin(2 * np.pi * f * t + mod) * np.exp(-t / 0.2)
    air = 0.25 * np.sin(2 * np.pi * f * 3 * t) * np.exp(-t / 0.05)
    return (body + air) * np.minimum(1, t / 0.003)


def bass(note, sec):
    t = t_axis(sec)
    f = midi(note)
    x = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) + 0.12 * np.sin(6 * np.pi * f * t)
    env = np.minimum(1, t / 0.008) * np.minimum(1, (sec - t) / 0.05) * (0.65 + 0.35 * np.exp(-t / 0.15))
    return np.tanh(x * 1.2) * env * 0.7


def kick():
    t = t_axis(0.38)
    phase = 2 * np.pi * (48 * t + 105 * 0.032 * (1 - np.exp(-t / 0.032)))
    return np.sin(phase) * np.exp(-t / 0.13) + 0.12 * highpass(rng.standard_normal(len(t)), 2500) * np.exp(-t / 0.004)


def clap():
    t = t_axis(0.3)
    env = sum(np.exp(-np.maximum(0, t - d) / 0.012) * (t >= d) for d in (0, 0.011, 0.022)) * 0.4 + np.exp(-t / 0.07) * 0.6
    return bandpass(rng.standard_normal(len(t)), 900, 5200) * env * 0.6


def hat(decay=0.03):
    t = t_axis(0.16)
    return highpass(rng.standard_normal(len(t)), 7500) * np.exp(-t / decay) * 0.4


def riser(sec, lo=300, hi=6000):
    n = int(sec * SR)
    x = rng.standard_normal((n, 2))
    out = np.zeros_like(x)
    block = 1024
    p = np.linspace(0, 1, n)
    state = np.zeros(2)
    for i in range(0, n, block):  # one-pole low-pass whose cutoff climbs
        cutoff = lo * (hi / lo) ** p[i]
        a = 1 - np.exp(-2 * np.pi * cutoff / SR)
        for j in range(i, min(n, i + block)):
            state += a * (x[j] - state)
            out[j] = state
    return highpass(out, 200) * (p[:, None] ** 2.2)


def bell(freq, decay, gain, length):
    """The app's glassy bell (SoundSynth in Sound.swift)."""
    t = t_axis(length)
    ph = 2 * np.pi * freq * t
    tone = np.sin(ph) + 0.28 * np.sin(2 * ph) * np.exp(-t / (decay * 0.6)) + 0.1 * np.sin(2.76 * ph) * np.exp(-t / (decay * 0.35))
    return gain * np.minimum(1, t / 0.006) * np.exp(-t / decay) * tone


# ---------- music ----------
def music():
    n = int((TOTAL * BEAT + 0.4) * SR)
    pads, plucks, low, drums, fx = (np.zeros((n, 2)) for _ in range(5))
    # Bm7  Gmaj7  D(add9)  A(sus): one chord a bar
    chords = [([59, 62, 66, 69], 35), ([55, 59, 62, 66], 31), ([57, 62, 64, 66], 38), ([57, 61, 64, 71], 33)]
    k, c = kick(), clap()
    duck = np.ones(n)

    def beat_duck(sec, depth=0.42):
        i = int(sec * SR)
        m = int(0.36 * SR)
        shape = 1 - depth * np.exp(-np.arange(m) / (0.11 * SR))
        e = min(n, i + m)
        duck[i:e] = np.minimum(duck[i:e], shape[:e - i])

    for bar in range(TOTAL // 4):
        beat0 = bar * 4
        start = beat0 * BEAT
        notes, root = chords[bar % 4]
        if bar >= 30:                       # last two bars: resolve on D and let it ring
            notes, root = [57, 62, 66, 69], 38
        intro = bar < 3                     # hook
        breakdown = 24 <= bar < 25          # just before the cleanup finishes
        outro = bar >= 30
        full = 9 <= bar < 24 or 25 <= bar < 30
        cutoff = 650 + 180 * bar if intro else 1500 if not full else 2100
        if bar != 31:
            pads_len = 8 * BEAT if bar == 30 else 4 * BEAT
            add(pads, pad(notes, pads_len, cutoff), start, 0.30 if intro else 0.26)

        # plucked arpeggio: sparse in the hook, eighths later, sixteenth sparkle when full
        pattern = [0, 2, 1, 3, 2, 1, 3, 2]
        for s in range(8):
            if intro and s % 2:
                continue
            if outro and (bar == 31 or s > 4):
                continue
            note = notes[pattern[s]] + (12 if s % 4 != 0 else 0)
            level = 0.13 if intro else 0.17
            add(plucks, pluck(note, bright=0.5 if intro else 0.9), start + s * BEAT / 2, level * (1 if s % 2 == 0 else 0.75), 0.45 * (-1) ** s)
            if full and s % 2 == 1:
                add(plucks, pluck(note + 12, 0.4, 0.5), start + (s + 0.5) * BEAT / 2, 0.05, -0.6 * (-1) ** (s // 2))

        # bass
        if not intro and not breakdown and not outro:
            for b, length in ((0, 1.4), (1.5, 0.45), (2, 1.0), (3, 0.45), (3.5, 0.45)):
                add(low, bass(root + (12 if b == 3.5 else 0), length * BEAT), start + b * BEAT, 0.30)
        elif bar == 30:
            add(low, bass(38, 4 * BEAT) * np.exp(-t_axis(4 * BEAT) / 1.4), start, 0.32)
        elif intro and bar > 0:
            add(low, bass(root, 3.6 * BEAT), start, 0.12)

        # drums
        for b in range(4):
            at = start + b * BEAT
            if not intro and not breakdown and not outro and (full or b in (0, 2)):
                add(drums, k, at, 0.52)
                beat_duck(at)
            if full and b in (1, 3):
                add(drums, c, at, 0.15)
            if (full or 5 <= bar < 9) and not breakdown:
                add(drums, hat(0.02), at + BEAT / 2, 0.13, 0.25)
                if full:
                    add(drums, hat(0.012), at + BEAT * 0.25, 0.05, -0.3)
                    add(drums, hat(0.012), at + BEAT * 0.75, 0.06, -0.3)
            if intro:                       # a clock-like tick under the hook
                add(drums, hat(0.008), at, 0.10, 0.3 * (-1) ** b)
        if bar == 30:
            add(drums, k, start, 0.55)

    # lifts into the big moments: icon reveal (beat 12), first feature run (36), cleanup done (100), call to action (116)
    for beat, length in ((12, 2.4), (36, 1.8), (100, 2.4), (116, 1.8)):
        add(fx, riser(length), beat * BEAT - length, 0.16)
        t = t_axis(2.2)                     # soft crash on the downbeat
        add(fx, highpass(rng.standard_normal((len(t), 2)), 4500) * np.exp(-t / 0.55)[:, None], beat * BEAT, 0.035)

    wet = reverb(pads * 0.5 + plucks * 0.9 + fx * 0.5) * 0.55
    body = (pads + plucks + low * 1.0 + wet) * duck[:, None]
    mix = highpass(body + drums + fx, 28)
    # section dynamics: a quiet hook, a dip before the cleanup finishes, full level in between
    bars = np.arange(n) / SR / (4 * BEAT)
    mix *= np.interp(bars, [0, 2.6, 3, 9, 9.01, 23.9, 24, 24.9, 25, 29.9, 30], [0.3, 0.55, 0.8, 0.85, 1, 1, 0.6, 0.7, 1.08, 1.08, 1.0])[:, None]
    mix *= 0.62 / np.percentile(np.abs(mix), 99.5)
    mix = np.tanh(mix * 1.15) / np.tanh(1.15)   # gentle glue, not a brick wall
    fade = np.ones(n)
    m = int(2.6 * SR)
    fade[-m:] = np.cos(np.linspace(0, np.pi / 2, m)) ** 1.5
    mix *= fade[:, None]
    sf.write(public / "music.wav", mix / np.abs(mix).max() * 0.84, SR, subtype="PCM_16")


# ---------- effects ----------
def save(name, x, peak=0.7):
    x = x if x.ndim == 2 else np.stack([x, x], 1)
    m = int(0.02 * SR)
    x[-m:] *= np.linspace(1, 0, m)[:, None]
    sf.write(public / "sfx" / f"{name}.wav", x / np.abs(x).max() * peak, SR, subtype="PCM_16")


def whoosh(sec, lo, hi, shape=1.0):
    n = int(sec * SR)
    x = rng.standard_normal((n, 2))
    p = np.linspace(0, 1, n)
    env = np.sin(np.pi * p ** shape) ** 2
    out = np.zeros_like(x)
    state = np.zeros(2)
    cut = lo + (hi - lo) * env
    a = 1 - np.exp(-2 * np.pi * cut / SR)
    for i in range(n):
        state += a[i] * (x[i] - state)
        out[i] = state
    pan = np.stack([np.cos(p * np.pi / 2), np.sin(p * np.pi / 2)], 1) * 0.6 + 0.4
    return highpass(out * env[:, None] * pan, 150)


def chord_of(bells, length):
    out = np.zeros(int(length * SR))
    for freq, start, decay, gain in bells:
        x = bell(freq, decay, gain, length - start)
        out[int(start * SR):int(start * SR) + len(x)] += x
    return out


def with_tail(x, amount=0.35, extra=1.2):
    x = x if x.ndim == 2 else np.stack([x, x], 1)
    x = np.vstack([x, np.zeros((int(extra * SR), 2))])
    return x + reverb(x, 1.6) * amount


def effects():
    save("whoosh", whoosh(0.6, 300, 3800))
    save("whoosh-soft", whoosh(0.8, 200, 1700, 0.8), 0.6)
    save("whoosh-back", whoosh(0.7, 300, 3200, 1.6)[::-1].copy())
    t = t_axis(0.05)
    down = bandpass(rng.standard_normal(len(t)), 1400, 6000) * np.exp(-t / 0.004) + 0.5 * np.sin(2 * np.pi * 320 * t) * np.exp(-t / 0.008)
    click = np.zeros(int(0.2 * SR))
    click[:len(t)] += down
    click[int(0.085 * SR):int(0.085 * SR) + len(t)] += down * 0.55
    save("click", click, 0.75)
    t = t_axis(0.16)
    save("pop", np.sin(2 * np.pi * (420 * t + 900 * 0.02 * (1 - np.exp(-t / 0.02)))) * np.exp(-t / 0.035), 0.6)
    save("tick", bell(1567.98, 0.035, 1, 0.2), 0.45)
    save("scan-start", with_tail(chord_of([(659.26, 0, 0.12, 0.16), (987.77, 0.075, 0.16, 0.14)], 0.7)), 0.6)
    save("scan-done", with_tail(chord_of([(1046.5, 0, 0.18, 0.12), (1318.51, 0.085, 0.2, 0.11), (1567.98, 0.17, 0.32, 0.11)], 1.2)), 0.6)
    save("clean-done", with_tail(chord_of([(783.99, 0, 0.3, 0.13), (1174.66, 0.08, 0.45, 0.12), (1567.98, 0.16, 0.6, 0.08)], 1.6), 0.5), 0.75)
    t = t_axis(1.4)
    boom = np.sin(2 * np.pi * (44 * t + 60 * 0.05 * (1 - np.exp(-t / 0.05)))) * np.exp(-t / 0.35)
    shine = chord_of([(1174.66, 0.02, 0.5, 0.10), (1479.98, 0.08, 0.5, 0.08), (2217.46, 0.14, 0.6, 0.06)], 1.4)
    save("reveal", with_tail(boom + shine, 0.4), 0.85)
    t = t_axis(0.09)
    key = bandpass(rng.standard_normal(len(t)), 500, 3500) * np.exp(-t / 0.009) + 0.8 * np.sin(2 * np.pi * 170 * t) * np.exp(-t / 0.018)
    save("key", key, 0.8)
    t = t_axis(0.32)
    save("trash", bandpass(rng.standard_normal(len(t)), 700, 4200) * np.exp(-t / 0.05) * (1 + 0.7 * np.sin(2 * np.pi * 37 * t))
         + 0.5 * np.sin(2 * np.pi * 140 * t) * np.exp(-t / 0.04), 0.6)


music()
effects()
