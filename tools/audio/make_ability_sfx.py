"""Ability sounds (and surface footsteps: step_stone / step_tile / step_wood) for IRONX, synthesized (free to use) as 16-bit mono WAVs.
Run: python3 tools/audio/make_ability_sfx.py audio/sfx      (needs numpy + scipy)

One sound per kind of action, not per agent, so players learn to read them by ear:
  ab_throw       something thrown leaves the hand (grenade, smoke, molly, dart)
  ab_smoke       a smoke bursts open: thump + spreading gas hiss
  ab_fire        a molly / flames catch: whoomp + crackle
  ab_firewall    a wall of fire roars up
  ab_flash_charge  a flash about to pop: rising whine
  ab_flash_pop   a flash pops: bright crack + ring
  ab_stun        stun grenade: concussive boom + ringing ears
  ab_dash        a dash: short air rip
  ab_updraft     launched upward: rising gust
  ab_gust        a wind blast (Enraged Gust)
  ab_drone       a drone spins up
  ab_drone_loop  a drone's rotors (seamless loop)
  ab_dart        a recon dart / bolt fires
  ab_ping        a recon pulse: sonar ping
  ab_seeker      a seeker launches: mechanical skitter
  ab_lock        Total Lock powers up and clamps
  ab_heal        a heal: warm rising chime
  ab_boost       a stim: electric zap + sparkle
  ab_revive      a resurrection: choir-like swell
  ab_blight      a toxic field: bubbling hiss
  ab_tele_out    a teleport winds up: dark inward rush
  ab_tele_in     a teleport arrives: whoomp
  ab_dread       Dread Vision: eerie whispery swell
  ab_charge      a seismic charge arms: rising ticks
  ab_blast       a blast / burst goes off
  ab_quake       a quake: deep rumble + cracks
  ab_artillery   artillery: incoming whistle + explosion
  ab_trap        a trap placed / picked up: mechanical clicks
  ab_alert       a trap spots someone: two-tone alarm
  ab_wall        a barrier rises: stone/energy grind
  ab_shatter     something breaks (barrier segment, shot-down device)
  ab_ult         someone casts an ultimate: heavy rising swell
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "audio/sfx"
rng = np.random.default_rng(7)


def t_of(dur):
    return np.arange(int(SR * dur)) / SR


def noise(dur):
    return rng.standard_normal(int(SR * dur))


def bp(x, lo, hi, order=2):
    sos = signal.butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def lp(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, btype="low", fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, btype="high", fs=SR, output="sos"), x)


def sweep_filter(x, f0, f1, q=1.2, steps=48, kind="band"):
    """Band-pass whose centre glides from f0 to f1 (done in short blocks)."""
    out = np.zeros_like(x)
    n = len(x)
    edges = np.linspace(0, n, steps + 1).astype(int)
    for i in range(steps):
        a, b = edges[i], edges[i + 1]
        f = f0 * (f1 / f0) ** (i / max(steps - 1, 1))
        lo, hi = max(30.0, f / (1 + 1 / q)), min(SR * 0.45, f * (1 + 1 / q))
        seg = x[max(0, a - 2048):b]
        y = bp(seg, lo, hi) if kind == "band" else lp(seg, f)
        out[a:b] = y[-(b - a):]
    return out


def env(n, attack, decay, sustain=0.0, curve=1.0):
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    d = np.exp(-np.maximum(t - attack, 0) / max(decay, 1e-4)) ** curve
    return a * (sustain + (1 - sustain) * d)


def chirp(dur, f0, f1, shape="exp"):
    t = t_of(dur)
    if shape == "exp":
        f = f0 * (f1 / f0) ** (t / dur)
    else:
        f = f0 + (f1 - f0) * t / dur
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def crackle(dur, rate, bright=3000):
    n = int(SR * dur)
    x = np.zeros(n)
    count = int(rate * dur)
    for p in rng.integers(0, n - 400, count):
        ln = rng.integers(40, 300)
        x[p:p + ln] += rng.standard_normal(ln) * np.exp(-np.arange(ln) / (ln / 4)) * rng.uniform(0.3, 1.0)
    return hp(x, bright)


def pad(x, dur):
    n = int(SR * dur)
    return np.concatenate([x, np.zeros(max(0, n - len(x)))])[:n] if len(x) < n else x


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def at(x, start, total):
    out = np.zeros(int(SR * total))
    i = int(SR * start)
    m = min(len(x), len(out) - i)
    out[i:i + m] += x[:m]
    return out


def echo(x, taps=((0.06, 0.3), (0.13, 0.18), (0.22, 0.09)), tail=0.3):
    tail = max(tail, max(d for d, _ in taps) + 0.01)
    out = np.concatenate([x, np.zeros(int(SR * tail))])
    for d, g in taps:
        i = int(SR * d)
        out[i:i + len(x)] += x * g
    return out


def fade_out(x, sec=0.03):
    n = int(SR * sec)
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n)
    return x


def phone_presence(x, amount=0.6):
    """Phone speakers play little below ~250 Hz. Saturating the bass adds its harmonics in the range they
    do play, so thumps and rumbles are still heard (and felt as punch) on a phone."""
    low = lp(x, 220, order=3)
    pk = np.abs(low).max()
    if pk < 1e-6:
        return x
    harm = hp(np.tanh(low / pk * 4.0), 180, order=2)
    return x + harm * pk * amount


def write(name, x, peak=0.9, fade=True):
    x = np.asarray(x, dtype=np.float64)
    if not name.endswith("_loop"):
        x = phone_presence(x, 1.3)
        x = hp(x, 85)        # deep sub-bass only eats loudness on phones (and earbuds barely play it)
    if fade:
        x = fade_out(x)
    x = x / max(np.abs(x).max(), 1e-9) * peak
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


# --- The sounds ------------------------------------------------------------------------------------

def ab_throw():
    d = 0.35
    x = sweep_filter(noise(d), 700, 2600, q=2.0) * env(int(SR * d), 0.06, 0.09)
    return x


def ab_smoke():
    d = 1.7
    n = int(SR * d)
    t = t_of(d)
    thump = np.sin(2 * np.pi * np.cumsum(110 - 60 * np.clip(t / 0.12, 0, 1)) / SR) * env(n, 0.003, 0.09)
    burst = lp(noise(d), 1800) * env(n, 0.004, 0.08) * 0.8
    hiss = sweep_filter(noise(d), 5200, 1500, q=0.9, kind="band") * env(n, 0.08, 0.7, curve=0.8) * 0.75
    return mix(thump, burst, hiss)


def ab_fire():
    d = 1.9
    n = int(SR * d)
    t = t_of(d)
    whoomp = sweep_filter(noise(d), 180, 900, q=1.0) * env(n, 0.05, 0.22) * 1.2
    body = lp(noise(d), 1400) * (0.35 + 0.15 * np.sin(2 * np.pi * 7 * t)) * env(n, 0.15, 1.2, sustain=0.0)
    return mix(whoomp, body * 0.6, crackle(d, 55) * env(n, 0.1, 1.4) * 1.3)


def ab_firewall():
    d = 2.2
    n = int(SR * d)
    t = t_of(d)
    roar = sweep_filter(noise(d), 250, 1100, q=0.8) * np.clip(t / 0.35, 0, 1) * np.exp(-np.maximum(t - 0.6, 0) / 0.9)
    rumble = lp(noise(d), 220) * np.clip(t / 0.3, 0, 1) * np.exp(-t / 1.4) * 1.6
    return mix(roar * 1.2, rumble, crackle(d, 70) * env(n, 0.2, 1.4) * 1.4)


def ab_flash_charge():
    d = 0.45
    n = int(SR * d)
    whine = chirp(d, 700, 3600) * np.clip(t_of(d) / d, 0, 1) ** 1.5
    shimmer = hp(noise(d), 6000) * np.clip(t_of(d) / d, 0, 1) ** 2 * 0.25
    return (whine * 0.6 + shimmer) * env(n, 0.02, 10.0)


def ab_flash_pop():
    d = 1.0
    n = int(SR * d)
    t = t_of(d)
    crack = hp(noise(d), 2500) * env(n, 0.0005, 0.012) * 1.6
    body = lp(noise(d), 3000) * env(n, 0.001, 0.05) * 0.7
    ring = (np.sin(2 * np.pi * 3150 * t) + 0.5 * np.sin(2 * np.pi * 4720 * t)) * env(n, 0.002, 0.28) * 0.35
    return echo(mix(crack, body, ring))


def ab_stun():
    d = 1.6
    n = int(SR * d)
    t = t_of(d)
    boom = np.sin(2 * np.pi * np.cumsum(70 - 30 * np.clip(t / 0.3, 0, 1)) / SR) * env(n, 0.002, 0.25) * 1.3
    blast = lp(noise(d), 2500) * env(n, 0.001, 0.07)
    tinnitus = np.sin(2 * np.pi * 3950 * t) * env(n, 0.15, 0.6) * 0.12
    return echo(mix(boom, blast, tinnitus), tail=0.2)


def ab_dash():
    d = 0.32
    return sweep_filter(noise(d), 2600, 600, q=1.5) * env(int(SR * d), 0.015, 0.08)


def ab_updraft():
    d = 0.8
    n = int(SR * d)
    gust = sweep_filter(noise(d), 400, 3000, q=1.3) * env(n, 0.04, 0.25)
    low = lp(noise(d), 300) * env(n, 0.01, 0.12) * 1.4
    return mix(gust, low)


def ab_gust():
    d = 1.6
    n = int(SR * d)
    t = t_of(d)
    swell = sweep_filter(noise(d), 300, 1500, q=0.9) * np.clip(t / 0.25, 0, 1) * np.exp(-np.maximum(t - 0.3, 0) / 0.45)
    howl = bp(noise(d), 600, 900, order=3) * (0.6 + 0.4 * np.sin(2 * np.pi * 3 * t)) * env(n, 0.2, 0.6) * 0.8
    return mix(swell, howl, lp(noise(d), 160) * env(n, 0.01, 0.2) * 1.2)


def _rotor(d, f0, f1):
    t = t_of(d)
    f = f0 + (f1 - f0) * np.clip(t / max(d * 0.8, 1e-3), 0, 1)
    ph = 2 * np.pi * np.cumsum(f) / SR
    saw = 2 * ((ph / (2 * np.pi)) % 1.0) - 1
    am = 0.6 + 0.4 * np.sin(2 * np.pi * (f / 5.0) * t)
    return lp(saw * am, 2200) + hp(noise(d), 4000) * 0.05


def ab_drone():
    d = 0.6
    return _rotor(d, 60, 190) * env(int(SR * d), 0.05, 0.35)


def ab_drone_loop():
    # Exactly 0.5 s with whole cycles of the 190 Hz buzz and the 38 Hz flutter, so it loops seamlessly.
    d = 0.5
    t = t_of(d)
    ph = 2 * np.pi * 190.0 * t
    saw = 2 * ((ph / (2 * np.pi)) % 1.0) - 1
    am = 0.62 + 0.38 * np.sin(2 * np.pi * 38.0 * t)
    x = lp(np.tile(saw * am, 3), 2000)[len(t):2 * len(t)]  # filter a run-in so the start isn't a transient
    return x


def ab_dart():
    d = 0.5
    n = int(SR * d)
    t = t_of(d)
    twang = (np.sin(2 * np.pi * 180 * t) + 0.5 * np.sin(2 * np.pi * 361 * t)) * env(n, 0.001, 0.06)
    zip_ = sweep_filter(noise(d), 3500, 1200, q=2.0) * env(n, 0.005, 0.12) * 0.9
    return mix(twang, zip_)


def ab_ping():
    d = 0.9
    n = int(SR * d)
    t = t_of(d)
    tone = (np.sin(2 * np.pi * 1320 * t) + 0.3 * np.sin(2 * np.pi * 2640 * t)) * env(n, 0.003, 0.18)
    return echo(tone, taps=((0.12, 0.45), (0.25, 0.25), (0.38, 0.12)), tail=0.5)


def ab_seeker():
    d = 0.9
    out = np.zeros(int(SR * d))
    for i in range(9):
        ln = int(SR * 0.03)
        ch = chirp(0.03, rng.uniform(1800, 3200), rng.uniform(900, 1500)) * env(ln, 0.001, 0.01)
        out += at(ch, 0.05 + i * 0.07 + rng.uniform(-0.01, 0.01), d)
    whir = _rotor(d, 120, 260) * env(int(SR * d), 0.05, 0.5) * 0.4
    return mix(out, whir)


def ab_lock():
    d = 2.2
    n = int(SR * d)
    t = t_of(d)
    charge = chirp(1.6, 90, 900) * np.clip(t_of(1.6) / 1.6, 0, 1) ** 1.2 * 0.6
    charge = charge + lp(noise(1.6), 600) * np.clip(t_of(1.6) / 1.6, 0, 1) ** 2 * 0.4
    clamp = mix(np.sin(2 * np.pi * 75 * t_of(0.6)) * env(int(SR * 0.6), 0.002, 0.2) * 1.2,
                hp(noise(0.6), 1500) * env(int(SR * 0.6), 0.001, 0.03),
                (np.sin(2 * np.pi * 880 * t_of(0.6)) + np.sin(2 * np.pi * 1320 * t_of(0.6))) * env(int(SR * 0.6), 0.002, 0.15) * 0.25)
    return mix(pad(charge, d), at(clamp, 1.6, d))


def _bell(f, d, decay):
    t = t_of(d)
    return (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * f * 2.0 * t) + 0.15 * np.sin(2 * np.pi * f * 3.01 * t)) \
        * env(len(t), 0.004, decay)


def ab_heal():
    d = 1.3
    out = np.zeros(int(SR * d))
    for i, f in enumerate([523.3, 659.3, 784.0, 1046.5]):
        out += at(_bell(f, 0.9, 0.35), i * 0.09, d) * 0.6
    air = hp(noise(d), 5000) * env(int(SR * d), 0.2, 0.4) * 0.08
    return mix(out, air)


def ab_boost():
    d = 0.9
    n = int(SR * d)
    t = t_of(d)
    zap = chirp(0.35, 250, 1600) * env(int(SR * 0.35), 0.005, 0.2)
    buzz = np.sign(np.sin(2 * np.pi * 120 * t)) * hp(noise(d), 2000) * 0.25 * env(n, 0.01, 0.25)
    sparkle = crackle(d, 40, bright=5000) * env(n, 0.05, 0.4) * 1.5
    return mix(pad(zap, d), buzz, sparkle)


def ab_revive():
    d = 2.4
    n = int(SR * d)
    t = t_of(d)
    chord = np.zeros(n)
    for f in [261.6, 329.6, 392.0, 523.3, 659.3]:
        vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t + f)
        chord += np.sin(2 * np.pi * np.cumsum(f * vib) / SR) + 0.3 * np.sin(2 * np.pi * np.cumsum(2 * f * vib) / SR)
    chord = lp(chord, 2500) * np.clip(t / 0.8, 0, 1) * np.exp(-np.maximum(t - 1.2, 0) / 0.6)
    return mix(chord, at(_bell(1046.5, 1.2, 0.5) * 0.8, 0.9, d))


def ab_blight():
    d = 1.6
    n = int(SR * d)
    out = np.zeros(n)
    for _ in range(26):
        ln = int(SR * rng.uniform(0.03, 0.07))
        f0 = rng.uniform(140, 320)
        blip = chirp(ln / SR, f0, f0 * 1.8)
        blip = blip * env(len(blip), 0.003, ln / SR / 3)
        out += at(blip, rng.uniform(0.0, 1.3), d) * rng.uniform(0.3, 0.8)
    hiss = bp(noise(d), 1500, 4500) * env(n, 0.1, 0.8) * 0.35
    return mix(lp(out, 1500), hiss)


def ab_tele_out():
    d = 0.9
    n = int(SR * d)
    t = t_of(d)
    rush = sweep_filter(noise(d), 3000, 300, q=1.0) * np.clip(t / 0.7, 0, 1) ** 2
    hum = np.sin(2 * np.pi * 55 * t) * np.clip(t / 0.8, 0, 1) * 0.8
    return mix(rush, hum) * env(n, 0.01, 10.0)


def ab_tele_in():
    d = 0.8
    n = int(SR * d)
    t = t_of(d)
    whoomp = np.sin(2 * np.pi * np.cumsum(260 - 150 * np.clip(t / 0.2, 0, 1)) / SR) * env(n, 0.002, 0.18) * 0.9
    air = sweep_filter(noise(d), 400, 2400, q=1.2) * env(n, 0.01, 0.15) * 1.6
    return mix(whoomp, air)


def ab_dread():
    d = 1.8
    n = int(SR * d)
    t = t_of(d)
    whisper = np.zeros(n)
    for c in (700, 1200, 2600):
        whisper += bp(noise(d), c * 0.85, c * 1.15) * (0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(4, 9) * t + c))
    drone = (np.sin(2 * np.pi * 73 * t) + np.sin(2 * np.pi * 77.5 * t)) * 0.5
    return mix(whisper * 0.6, drone) * np.clip(t / 0.5, 0, 1) * np.exp(-np.maximum(t - 0.9, 0) / 0.4)


def ab_charge():
    d = 1.0
    out = np.zeros(int(SR * d))
    for i, s in enumerate([0.0, 0.3, 0.52, 0.68, 0.8, 0.89]):
        ln = int(SR * 0.04)
        out += at(np.sin(2 * np.pi * (900 + 120 * i) * t_of(0.04)) * env(ln, 0.001, 0.012), s, d)
    return mix(out, lp(noise(d), 200) * np.clip(t_of(d), 0, 1) * 0.5)


def ab_blast():
    d = 1.2
    n = int(SR * d)
    t = t_of(d)
    boom = np.sin(2 * np.pi * np.cumsum(90 - 50 * np.clip(t / 0.25, 0, 1)) / SR) * env(n, 0.002, 0.22) * 1.2
    debris = lp(noise(d), 3500) * env(n, 0.001, 0.12) + crackle(d, 30, 2000) * env(n, 0.05, 0.4) * 0.6
    return echo(mix(boom, debris), tail=0.2)


def ab_quake():
    d = 2.0
    n = int(SR * d)
    t = t_of(d)
    rumble = lp(noise(d), 120, order=3) * 3.0 * np.clip(t / 0.15, 0, 1) * np.exp(-t / 0.9)
    gravel = bp(noise(d), 220, 700) * np.clip(t / 0.1, 0, 1) * np.exp(-t / 0.7) * 0.9
    rumble = rumble + gravel
    cracks = np.zeros(n)
    for s in (0.05, 0.22, 0.4, 0.7):
        cracks += at(hp(noise(0.08), 800) * env(int(SR * 0.08), 0.001, 0.02), s, d) * rng.uniform(0.5, 1.0)
    return mix(rumble, cracks * 0.8)


def ab_artillery():
    d = 2.6
    whistle = chirp(1.4, 2200, 700) * np.clip(t_of(1.4) / 1.4, 0, 1) * 0.35
    return mix(pad(whistle, d), at(ab_blast() * 1.2, 1.35, d))


def ab_trap():
    d = 0.45
    out = np.zeros(int(SR * d))
    for s, f in ((0.0, 2400), (0.09, 1800), (0.16, 3100)):
        ln = int(SR * 0.025)
        out += at(hp(noise(0.025), 1500) * env(ln, 0.0005, 0.005) + np.sin(2 * np.pi * f * t_of(0.025)) * env(ln, 0.0005, 0.006) * 0.6, s, d)
    return out


def ab_alert():
    d = 0.7
    out = np.zeros(int(SR * d))
    for i in range(4):
        f = 1400 if i % 2 == 0 else 1050
        ln = int(SR * 0.12)
        sq = np.sign(np.sin(2 * np.pi * f * t_of(0.12))) * env(ln, 0.003, 0.08)
        out += at(lp(sq, 4000), i * 0.15, d)
    return out * 0.7


def ab_wall():
    d = 1.1
    n = int(SR * d)
    t = t_of(d)
    grind = sweep_filter(noise(d), 200, 900, q=1.5) * np.clip(t / 0.5, 0, 1) * np.exp(-np.maximum(t - 0.6, 0) / 0.2)
    hum = (np.sin(2 * np.pi * 220 * t) + np.sin(2 * np.pi * 330 * t)) * np.clip(t / 0.6, 0, 1) * env(n, 0.3, 0.4) * 0.3
    thud = at(np.sin(2 * np.pi * 60 * t_of(0.3)) * env(int(SR * 0.3), 0.002, 0.1), 0.55, d)
    return mix(grind, hum, thud)


def ab_shatter():
    d = 0.8
    n = int(SR * d)
    hit = lp(noise(d), 3000) * env(n, 0.001, 0.04)
    shards = np.zeros(n)
    for _ in range(18):
        f = rng.uniform(2500, 6500)
        ln = int(SR * 0.08)
        shards += at(np.sin(2 * np.pi * f * t_of(0.08)) * env(ln, 0.001, 0.02), rng.uniform(0.0, 0.35), d) * rng.uniform(0.2, 0.5)
    return mix(hit, shards)


def ab_ult():
    d = 1.6
    n = int(SR * d)
    t = t_of(d)
    swell = mix(chirp(d, 110, 330) * 0.6, chirp(d, 220, 660) * 0.5, sweep_filter(noise(d), 300, 3000, q=1.0) * 0.9)
    swell = swell * np.clip(t / 1.1, 0, 1) ** 2 * np.exp(-np.maximum(t - 1.15, 0) / 0.15)
    hit = at(np.sin(2 * np.pi * 95 * t_of(0.4)) * env(int(SR * 0.4), 0.002, 0.15) * 1.0
             + lp(noise(0.4), 2500) * env(int(SR * 0.4), 0.001, 0.06) * 0.8, 1.15, d)
    return mix(swell, hit)


# --- Footsteps per surface (heel + toe, ~0.25 s) -----------------------------------------------------

def _foot(d, heel_fn, toe_fn, toe_at=0.07):
    return mix(heel_fn(), at(toe_fn() * 0.6, toe_at, d))


def step_stone():
    d = 0.26
    def hit():
        n_ = int(SR * 0.09)
        return lp(noise(0.09), 900) * env(n_, 0.002, 0.018) + hp(noise(0.09), 3000) * env(n_, 0.004, 0.03) * 0.35
    return pad(_foot(d, hit, hit), d)


def step_tile():
    d = 0.24
    def hit():
        n_ = int(SR * 0.08)
        tt = t_of(0.08)
        click = bp(noise(0.08), 1500, 6000) * env(n_, 0.0005, 0.006) * 1.2
        ring = np.sin(2 * np.pi * 2300 * tt) * env(n_, 0.001, 0.012) * 0.25
        thump = lp(noise(0.08), 600) * env(n_, 0.002, 0.015) * 0.7
        return click + ring + thump
    return pad(_foot(d, hit, hit, 0.065), d)


def step_wood():
    d = 0.3
    def hit():
        n_ = int(SR * 0.12)
        tt = t_of(0.12)
        knock = (np.sin(2 * np.pi * 190 * tt) + 0.6 * np.sin(2 * np.pi * 430 * tt) + 0.3 * np.sin(2 * np.pi * 870 * tt)) * env(n_, 0.001, 0.035)
        return knock + lp(noise(0.12), 1500) * env(n_, 0.001, 0.012) * 0.6
    return pad(_foot(d, hit, hit, 0.08), d)


ALL = {name: fn for name, fn in globals().items() if (name.startswith("ab_") or name.startswith("step_")) and callable(fn)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, fn in ALL.items():
        loop = name.endswith("_loop")
        write(name, fn(), 0.6 if loop else 0.95, fade=not loop)
    print(" ".join(sorted(ALL)))
