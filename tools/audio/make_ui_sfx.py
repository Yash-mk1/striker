"""Agent-select sounds for IRONX, synthesized (free to use) as 16-bit mono WAVs.
Run: python3 tools/audio/make_ui_sfx.py audio/sfx
  agent_pick  - tapping an agent's portrait: a quick bright digital blip.
  agent_lock  - LOCK IN: a rising whoosh into a heavy metallic slam with a ringing shimmer
                (its own sound, no longer the round-win jingle).
"""
import os
import sys
import wave

import numpy as np

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "audio/sfx"
rng = np.random.default_rng(11)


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


def write(name, x, peak=0.9):
    x = x / max(np.abs(x).max(), 1e-9) * peak
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def echo(x, taps=((0.045, 0.35), (0.09, 0.2), (0.15, 0.1))):
    out = np.concatenate([x, np.zeros(int(SR * 0.25))])
    for d, g in taps:
        i = int(SR * d)
        out[i:i + len(x)] += x * g
    return out


def agent_pick():
    dur = 0.16
    t = np.arange(int(SR * dur)) / SR
    f = 1100 + 900 * (t / dur) ** 0.5                       # quick upward chirp
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = (np.sin(ph) + 0.35 * np.sin(2 * ph)) * np.exp(-t / 0.045)
    tick = highpass(rng.standard_normal(len(t)), 4000) * np.exp(-t / 0.004) * 0.6
    return echo(body + tick)


def agent_lock():
    total = 1.3
    n = int(SR * total)
    t = np.arange(n) / SR
    hit = 0.2
    out = np.zeros(n)
    # Whoosh rising into the hit.
    w = int(SR * hit)
    tw = np.arange(w) / SR
    noise = rng.standard_normal(w)
    sweep = highpass(noise, 600) * (tw / hit) ** 2.5
    out[:w] += lowpass(sweep, 5000) * 0.55
    th = t[w:] - hit
    # Sub thump that drops in pitch.
    fsub = 95 - 45 * np.clip(th / 0.25, 0, 1)
    out[w:] += np.sin(2 * np.pi * np.cumsum(fsub) / SR) * np.exp(-th / 0.22) * 1.0
    # Metallic slam: inharmonic partials, fast attack.
    for f, a, d in [(310, 0.6, 0.35), (742, 0.45, 0.28), (1263, 0.35, 0.22), (2117, 0.25, 0.16), (3390, 0.18, 0.1)]:
        out[w:] += np.sin(2 * np.pi * f * th) * np.exp(-th / d) * a
    out[w:w + int(SR * 0.03)] += highpass(rng.standard_normal(int(SR * 0.03)), 2500) * np.exp(-np.arange(int(SR * 0.03)) / SR / 0.008) * 0.9
    # Ringing shimmer tail.
    trem = 0.6 + 0.4 * np.sin(2 * np.pi * 9 * th)
    out[w:] += (np.sin(2 * np.pi * 2490 * th) + 0.5 * np.sin(2 * np.pi * 3730 * th)) * np.exp(-th / 0.45) * 0.12 * trem
    return echo(np.tanh(out * 1.3))


if __name__ == "__main__":
    write("agent_pick", agent_pick(), 0.6)
    write("agent_lock", agent_lock(), 0.92)
