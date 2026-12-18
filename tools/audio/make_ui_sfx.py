"""Agent-select sounds for IRONX, synthesized (free to use) as 16-bit mono WAVs.
Run: python3 tools/audio/make_ui_sfx.py audio/sfx
  agent_pick  - tapping an agent's portrait: a quick bright digital blip.
  comm_ping   - a teammate pinged a spot: two quick soft blips.
  comm_enemy  - a teammate pinged an enemy: sharper, urgent double tone.
  comm_chat   - a quick-chat line from a teammate: a soft pop.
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


def _blip(f, dur, decay):
    t = np.arange(int(SR * dur)) / SR
    return (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * 2 * f * t)) * np.exp(-t / decay)


def comm_ping():
    n = int(SR * 0.32)
    out = np.zeros(n)
    a = _blip(1180, 0.12, 0.035)
    b = _blip(1580, 0.14, 0.045)
    out[:len(a)] += a
    out[int(SR * 0.09):int(SR * 0.09) + len(b)] += b
    return echo(out, taps=((0.07, 0.25), (0.14, 0.1)))


def comm_enemy():
    n = int(SR * 0.36)
    out = np.zeros(n)
    for i, f in enumerate([1900, 1900]):
        t = np.arange(int(SR * 0.08)) / SR
        sq = np.tanh(np.sin(2 * np.pi * f * t) * 3.0) * np.exp(-t / 0.03)
        out[int(SR * 0.11 * i):int(SR * 0.11 * i) + len(t)] += sq
    return echo(out, taps=((0.05, 0.2),))


def comm_chat():
    t = np.arange(int(SR * 0.16)) / SR
    f = 700 + 500 * np.exp(-t / 0.02)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.04)


if __name__ == "__main__":
    write("comm_ping", comm_ping(), 0.55)
    write("comm_enemy", comm_enemy(), 0.6)
    write("comm_chat", comm_chat(), 0.5)
    write("agent_pick", agent_pick(), 0.6)
    write("agent_lock", agent_lock(), 0.92)
