"""Rebuilds assets/icons/abilities/ (needs rsvg-convert).
  1. git clone https://github.com/game-icons/icons  <somewhere outside this repo>
  2. python3 tools/icons/make_original_icons.py <svg_dir>
  3. python3 -I tools/icons/build_icons.py <clone> <svg_dir> assets/icons/abilities tools/icons/sources.json
Library icons are CC BY 3.0 (credits in data/credits.json); the ones marked "original" were drawn for IRONX.
"""
import json, os, re, subprocess, sys, tempfile
lib, custom, out, manifest = sys.argv[1:5]
chosen = {
 "aria_C": "darkzaitzev/smoke-bomb", "aria_E": "lorc/sprint", "aria_X": "lorc/tornado",
 "major_C": "delapouite/stun-grenade", "major_Q": "lorc/molotov", "major_X": "delapouite/falling-bomb",
 "scout_C": "delapouite/delivery-drone", "scout_Q": "lorc/rocket", "scout_E": "lorc/radar-sweep",
 "shifa_C": "lorc/poison-gas", "shifa_Q": "lorc/lightning-helix", "shifa_E": "delapouite/healing", "shifa_X": "lorc/angel-wings",
 "blaze_C": "delapouite/firewall", "blaze_E": "lorc/burning-embers",
 "vatic_C": "lorc/teleport", "vatic_Q": "lorc/terror", "vatic_E": "delapouite/fog", "vatic_X": "lorc/magic-gate",
 "tremor_C": "lorc/time-bomb", "tremor_E": "lorc/groundbreaker", "tremor_X": "lorc/earth-crack",
 "deon_C": "delapouite/spider-eye", "deon_X": "skoll/raise-zombie",
}
own = ["aria_Q", "major_E", "scout_X", "blaze_Q", "blaze_X", "tremor_Q", "deon_Q", "deon_E"]
os.makedirs(out, exist_ok=True)
tmp = os.path.join(tempfile.mkdtemp(), "icon.svg")
rows = {}
for key, ref in chosen.items():
    s = open(os.path.join(lib, ref + ".svg")).read()
    s = re.sub(r'<path d="M0 0h512v512H0z"[^>]*/>', "", s)
    assert "<script" not in s and "href" not in s
    open(tmp, "w").write(s)
    subprocess.run(["rsvg-convert", "-w", "128", "-h", "128", "-o", os.path.join(out, key + ".png"), tmp], check=True)
    rows[key] = ref
for key in own:
    subprocess.run(["rsvg-convert", "-w", "128", "-h", "128", "-o", os.path.join(out, key + ".png"), os.path.join(custom, key + ".svg")], check=True)
    rows[key] = "original"
json.dump(rows, open(manifest, "w"), indent=1, sort_keys=True)
print(len(rows), "icons")
