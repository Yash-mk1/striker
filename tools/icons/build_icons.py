"""Rebuilds assets/icons/abilities/ (needs rsvg-convert). All 32 were drawn for IRONX; nothing comes from an icon library.
  python3 tools/icons/make_original_icons.py <svg_dir>
  python3 tools/icons/build_icons.py <svg_dir> assets/icons/abilities
"""
import glob, os, subprocess, sys
src, out = sys.argv[1:3]
files = sorted(glob.glob(os.path.join(src, "*.svg")))
assert len(files) == 32, "%d drawings, expected 32" % len(files)
for f in files:
    png = os.path.join(out, os.path.basename(f)[:-4] + ".png")
    subprocess.run(["rsvg-convert", "-w", "128", "-h", "128", "-o", png, f], check=True)
print(len(files), "icons")
