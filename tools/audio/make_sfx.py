"""Synthesizes StrikeFive's placeholder sound effects as 16-bit mono WAVs.
Run: python3 tools/audio/make_sfx.py audio/sfx
All sounds are generated from noise and oscillators, so they are free to use.
Replace any file with your own recording of the same name to swap it.
"""
import os
import sys
import wave

import numpy as np

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "audio/sfx"
rng = np.random.default_rng(7)


def t(dur):
    return np.arange(int(SR * dur)) / SR


def env(n, attack=0.002, decay=0.2, curve=4.0):
    x = np.arange(n) / SR
    a = np.clip(x / max(attack, 1e-5), 0, 1)
    d = np.exp(-x / max(decay, 1e-4) * (curve / 4.0) * 4.0 / 4.0)
    return a * d


def lowpass(x, cutoff):
    # one-pole low-pass
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def reverb(x, room=0.25, decay=0.35, mix=0.25):
    out = np.copy(x)
    for delay, gain in [(0.023, 0.6), (0.037, 0.5), (0.051, 0.42), (0.071, 0.33), (0.097, 0.25)]:
        d = int(SR * delay * (room / 0.25))
        g = gain * decay / 0.35
        pad = np.zeros(d)
        out = out + np.concatenate([pad, x])[: len(x)] * g * mix * 2
    tail = int(SR * 0.4)
    out = np.concatenate([out, np.zeros(tail)])
    noise_tail = lowpass(rng.standard_normal(tail), 1800) * np.exp(-np.arange(tail) / SR / (decay * 0.5))
    out[len(x):] += noise_tail * np.abs(x).max() * 0.04 * mix * 4
    return out


def norm(x, peak=0.9):
    m = np.abs(x).max()
    return x if m == 0 else x / m * peak


def write(name, x):
    x = np.clip(x, -1, 1)
    data = (x * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def gunshot(body_freq, crack_cut, decay, thump=1.0, crack=1.0, length=0.45, room=0.25, suppressed=False):
    n = int(SR * length)
    tt = np.arange(n) / SR
    noise = rng.standard_normal(n)
    crack_sig = highpass(noise, crack_cut) * env(n, 0.0005, decay * 0.25) * crack
    body_sig = lowpass(noise, body_freq * 6) * env(n, 0.001, decay) * 0.8
    sweep = np.sin(2 * np.pi * (body_freq * tt - body_freq * 0.6 * tt ** 2 / length)) * env(n, 0.001, decay * 0.9) * thump
    sig = crack_sig + body_sig + sweep
    if suppressed:
        sig = lowpass(sig, 2200) * 0.8 + highpass(noise, 4000) * env(n, 0.0005, 0.02) * 0.35
    sig = reverb(sig, room=room, decay=decay * 1.5, mix=0.3)
    return norm(np.tanh(sig * 1.8), 0.92)


def click(freq=3000, dur=0.02, amp=1.0):
    n = int(SR * dur)
    return highpass(rng.standard_normal(n), freq) * env(n, 0.0002, dur * 0.25) * amp


def place(total, *parts):
    out = np.zeros(int(SR * total))
    for start, sig in parts:
        i = int(SR * start)
        j = min(len(out), i + len(sig))
        out[i:j] += sig[: j - i]
    return out


def tone(freq, dur, decay, amp=1.0, harmonics=(1.0, 0.4, 0.2)):
    tt = t(dur)
    s = sum(a * np.sin(2 * np.pi * freq * (k + 1) * tt) for k, a in enumerate(harmonics))
    return s * env(len(tt), 0.002, decay) * amp


def main():
    os.makedirs(OUT, exist_ok=True)
    write("shot_pistol", gunshot(170, 2500, 0.06, thump=0.8, length=0.35))
    write("shot_pistol_suppressed", gunshot(140, 3000, 0.05, thump=0.4, length=0.25, suppressed=True))
    write("shot_heavy_pistol", gunshot(110, 1800, 0.11, thump=1.3, crack=1.2, length=0.6, room=0.35))
    write("shot_smg", gunshot(190, 2800, 0.05, thump=0.7, length=0.28))
    write("shot_rifle", gunshot(120, 2000, 0.09, thump=1.2, crack=1.1, length=0.5, room=0.3))
    write("shot_rifle_suppressed", gunshot(130, 2600, 0.06, thump=0.6, length=0.32, suppressed=True))
    write("shot_sniper", gunshot(80, 1500, 0.18, thump=1.6, crack=1.4, length=1.0, room=0.5))

    n = int(SR * 0.22)
    swish = highpass(rng.standard_normal(n), 1500) * np.sin(np.linspace(0, np.pi, n)) ** 2
    write("shot_knife", norm(lowpass(swish, 6000), 0.6))

    write("reload", norm(place(1.0,
        (0.05, click(1800, 0.05, 0.8)),            # mag release
        (0.12, tone(420, 0.08, 0.03, 0.4)),
        (0.55, click(1500, 0.06, 1.0)),            # mag in
        (0.58, tone(260, 0.1, 0.04, 0.5)),
        (0.82, click(2500, 0.03, 0.8)),            # charge
        (0.86, click(3500, 0.02, 0.6)),
    ), 0.7))
    write("dry_fire", norm(click(4000, 0.03, 1.0), 0.5))
    write("equip", norm(place(0.3, (0.0, click(2200, 0.04, 0.6)), (0.12, click(3200, 0.03, 0.5))), 0.5))

    hb = tone(180, 0.12, 0.04, 1.0, (1.0, 0.3)) + lowpass(rng.standard_normal(int(SR * 0.12)), 900) * env(int(SR * 0.12), 0.001, 0.03)
    write("hit_body", norm(hb, 0.6))
    write("hit_head", norm(tone(2100, 0.25, 0.07, 1.0, (1.0, 0.0, 0.25, 0.1)), 0.55))
    kc = place(0.4, (0.0, tone(880, 0.25, 0.08, 0.8, (1.0, 0.3))), (0.07, tone(1320, 0.3, 0.1, 0.8, (1.0, 0.3))))
    write("kill_confirm", norm(kc, 0.55))

    n = int(SR * 0.12)
    step = lowpass(rng.standard_normal(n), 700) * env(n, 0.002, 0.025)
    write("step", norm(step, 0.6))
    write("jump", norm(lowpass(rng.standard_normal(int(SR * 0.15)), 900) * env(int(SR * 0.15), 0.01, 0.04), 0.4))
    n = int(SR * 0.25)
    write("land", norm(lowpass(rng.standard_normal(n), 400) * env(n, 0.002, 0.05) + tone(70, 0.25, 0.06, 0.8), 0.6))

    tt = t(0.8)
    death = np.sin(2 * np.pi * (300 * tt - 150 * tt ** 2)) * env(len(tt), 0.01, 0.35)
    write("death", norm(reverb(death, 0.3, 0.5, 0.3), 0.6))
    tt = t(0.6)
    bot = np.sign(np.sin(2 * np.pi * (520 - 400 * tt) * tt)) * env(len(tt), 0.005, 0.18) * 0.5
    write("bot_down", norm(lowpass(bot, 3000), 0.5))
    # --- Match sounds (Milestone 2)
    write("spike_beep", norm(tone(1800, 0.09, 0.03, 1.0, (1.0, 0.0, 0.2)), 0.5))
    write("spike_plant", norm(place(0.9, (0.0, click(2000, 0.05, 0.8)), (0.1, tone(600, 0.4, 0.15, 0.8)),
                                     (0.35, tone(900, 0.4, 0.15, 0.8))), 0.7))
    write("spike_defuse", norm(place(1.0, (0.0, tone(1200, 0.5, 0.2, 0.8)), (0.25, tone(800, 0.6, 0.25, 0.8))), 0.7))
    n = int(SR * 2.5)
    boom = lowpass(rng.standard_normal(n), 300) * env(n, 0.005, 0.6) * 1.4 + np.sin(2 * np.pi * 45 * t(2.5)) * env(n, 0.01, 0.5)
    write("spike_explode", norm(reverb(np.tanh(boom * 2.0), 0.6, 1.0, 0.4), 0.95))
    write("round_start", norm(place(0.6, (0.0, tone(660, 0.2, 0.08, 0.7)), (0.15, tone(990, 0.35, 0.12, 0.7))), 0.55))
    write("round_win", norm(place(1.0, (0.0, tone(523, 0.3, 0.15)), (0.15, tone(659, 0.3, 0.15)), (0.3, tone(784, 0.6, 0.3))), 0.6))
    write("round_lose", norm(place(1.0, (0.0, tone(440, 0.4, 0.2)), (0.2, tone(349, 0.4, 0.2)), (0.4, tone(262, 0.6, 0.3))), 0.6))
    write("buy", norm(place(0.25, (0.0, click(3000, 0.03, 0.6)), (0.05, tone(1500, 0.15, 0.05, 0.5))), 0.5))
    print("wrote sfx to", OUT, sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
