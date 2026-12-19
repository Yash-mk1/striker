"""Shot sounds for the guns added in the fifth round (Hornet, Boar, Heron, Falcon, Rhino), synthesized (free to use).
Run: python3 tools/audio/make_gun_sfx.py audio/sfx      (needs numpy + scipy)

  shot_smg_light  Hornet: a light, snappy SMG pop
  shot_shotgun    Boar: a wide boom with a pump rack after it
  shot_marksman   Heron: a sharp rifle crack with a bolt cycling
  shot_burst      Falcon: one round of a burst (a tight mid rifle bark)
  shot_lmg        Rhino: a heavy, chesty machine-gun thud
Uses the same building blocks as make_sfx.py / make_ability_sfx.py, given phone presence, a low cut
and a limiter so they cut through on a phone speaker.
"""
import os
import sys
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np  # noqa: E402
import make_ability_sfx as A  # noqa: E402

SR = A.SR


def shot(dur, body_lo, body_hi, crack_hp, decay, crack_amt=1.0, thump_f=90.0, thump_amt=1.0, room=0.25, drive=3.5):
    n = int(SR * dur)
    tt = np.arange(n) / SR
    nz = A.rng.standard_normal(n)
    crack = A.hp(nz, crack_hp) * A.env(n, 0.0004, decay * 0.22, curve=1.6) * crack_amt
    body = A.bp(nz, body_lo, body_hi) * A.env(n, 0.001, decay, curve=1.4)
    thump = np.sin(2 * np.pi * (thump_f * tt - thump_f * 0.5 * tt ** 2 / dur)) * A.env(n, 0.001, decay * 0.8) * thump_amt
    sig = crack + body * 1.2 + thump
    sig = A.echo(sig, taps=((0.05, 0.35 * room / 0.25), (0.11, 0.2 * room / 0.25), (0.2, 0.1)), tail=dur * 0.4)
    sig = sig / max(np.abs(sig).max(), 1e-9)
    return np.tanh(sig * drive) / np.tanh(drive)   # driven hard, like the older shots: loud and punchy


def mech(clicks, total):
    """Short metal clicks at the given (time, freq, amp)."""
    out = np.zeros(int(SR * total))
    for start, f, amp in clicks:
        c = A.bp(A.rng.standard_normal(int(SR * 0.03)), f * 0.7, f * 1.3) * A.env(int(SR * 0.03), 0.0003, 0.006)
        out = out + A.at(c * amp, start, total)[: len(out)]
    return out


def shot_smg_light():
    return shot(0.26, 500, 3500, 3500, 0.045, crack_amt=1.1, thump_f=160, thump_amt=0.5, room=0.18)


def shot_shotgun():
    boom = shot(0.75, 120, 1800, 1800, 0.16, crack_amt=1.3, thump_f=70, thump_amt=1.6, room=0.4, drive=5.0)
    total = 1.05
    rack = mech([(0.52, 1600, 0.35), (0.6, 2400, 0.3), (0.72, 1900, 0.4), (0.78, 2800, 0.35)], total)
    return A.mix(A.pad(boom, total), rack)


def shot_marksman():
    crack = shot(0.8, 200, 2600, 2600, 0.13, crack_amt=1.5, thump_f=85, thump_amt=1.2, room=0.45, drive=5.0)
    total = 1.0
    bolt = mech([(0.45, 2200, 0.35), (0.52, 1500, 0.4), (0.66, 2600, 0.3)], total)
    return A.mix(A.pad(crack, total), bolt)


def shot_burst():
    return shot(0.34, 300, 2600, 2400, 0.07, crack_amt=1.1, thump_f=120, thump_amt=0.9, room=0.25)


def shot_lmg():
    return shot(0.42, 150, 1900, 2000, 0.09, crack_amt=0.9, thump_f=75, thump_amt=1.5, room=0.3, drive=4.5)


# Small guns sit a little under the big ones, like the older shots (shot_smg is quieter than shot_rifle).
GAIN = {"shot_smg_light": 0.65, "shot_burst": 0.85}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "audio/sfx"
    for f in (shot_smg_light, shot_shotgun, shot_marksman, shot_burst, shot_lmg):
        x = A.hp(A.phone_presence(f(), 1.3), 85)
        x = x / max(np.abs(x).max(), 1e-9)
        x = np.tanh(x * 6.0) / np.tanh(6.0)   # limiter: as loud as the older shots without clipping
        x = A.fade_out(x) * 0.92 * GAIN.get(f.__name__, 1.0)
        with wave.open(os.path.join(out, f.__name__ + ".wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
        print("wrote", f.__name__)


if __name__ == "__main__":
    main()
