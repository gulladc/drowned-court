#!/usr/bin/env python3
"""Synthesizes placeholder sound effects into assets/audio (16-bit mono WAV).

Usage: python3 tools/make_placeholder_sfx.py [out_dir]
These are stand-ins so the game has audio feedback; replace with real sounds of the same name later.
"""
import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
RNG = np.random.default_rng(7)


def t(d):
    return np.arange(int(SR * d)) / SR


def env(n, attack=0.005, decay=0.1):
    x = np.arange(n) / SR
    return np.minimum(x / max(attack, 1e-4), 1.0) * np.exp(-x / decay)


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def noise(d):
    return RNG.uniform(-1, 1, int(SR * d))


def sweep(f0, f1, d):
    tt = t(d)
    f = f0 + (f1 - f0) * tt / d
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def save(path, x, gain=0.8):
    x = x / max(np.abs(x).max(), 1e-6) * gain
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def swing():
    n = noise(0.2)
    x = highpass(lowpass(n, 5000), 600) * env(len(n), 0.04, 0.06)
    return x


def hit():
    th = sweep(150, 55, 0.18) * env(int(SR * 0.18), 0.002, 0.07)
    click = highpass(noise(0.05), 1500) * env(int(SR * 0.05), 0.001, 0.012)
    x = np.zeros(int(SR * 0.18))
    x += th
    x[: len(click)] += click * 0.8
    return x


def hurt():
    d = 0.3
    saw = ((t(d) * 140) % 1.0) * 2 - 1
    x = lowpass(saw, 700) * env(int(SR * d), 0.003, 0.12)
    x += sweep(110, 50, d) * env(int(SR * d), 0.002, 0.1)
    return x


def dash():
    n = noise(0.26)
    x = lowpass(highpass(n, 800), 4500)
    x *= env(len(n), 0.03, 0.09)
    x *= 0.6 + 0.4 * np.sin(2 * np.pi * 45 * t(0.26))  # fluttering wings
    return x


def pickup():
    d = 0.5
    tt = t(d)
    x = np.sin(2 * np.pi * 660 * tt) + 0.6 * np.sin(2 * np.pi * 990 * tt) + 0.3 * np.sin(2 * np.pi * 1320 * tt)
    return x * env(len(tt), 0.004, 0.18)


def enemy_die():
    d = 0.4
    n = lowpass(noise(d), 1200) * env(int(SR * d), 0.005, 0.12)
    return n + sweep(120, 45, d) * env(int(SR * d), 0.005, 0.15) * 0.8


def hero_die():
    d = 1.4
    x = sweep(220, 55, d) * env(int(SR * d), 0.01, 0.5)
    x += 0.5 * sweep(330, 82, d) * env(int(SR * d), 0.01, 0.4)
    return x


def wave_start():
    d = 1.4
    tt = t(d)
    e = np.minimum(tt / 0.5, 1.0) * np.exp(-np.maximum(tt - 0.5, 0) / 0.5)
    return (np.sin(2 * np.pi * 82 * tt) + 0.6 * np.sin(2 * np.pi * 123 * tt) + 0.3 * np.sin(2 * np.pi * 165 * tt)) * e


def ui():
    d = 0.08
    return np.sin(2 * np.pi * 520 * t(d)) * env(int(SR * d), 0.002, 0.03)


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/audio")
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in [("swing", swing), ("hit", hit), ("hurt", hurt), ("dash", dash), ("pickup", pickup),
                     ("enemy_die", enemy_die), ("hero_die", hero_die), ("wave", wave_start), ("ui", ui)]:
        save(out / f"{name}.wav", fn())
        print("wrote", out / f"{name}.wav")


if __name__ == "__main__":
    main()
