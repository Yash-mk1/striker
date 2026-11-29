"""Builds the app icon and opening-screen images from the IRONX artwork.

    python3 -I tools/art/build_brand.py <artwork.png>

Writes assets/brand/: intro_art.png (boot splash + opening screen, edges faded into
BG so it sits on a wide screen without a hard square) and the Android launcher icons.
Android masks adaptive icons to a circle or squircle and only guarantees the middle
264 px of 432, so the artwork is shrunk until the IRONX lettering fits inside that.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

BG = (6, 3, 12)          # the artwork's own edge colour (also in project.godot / intro.gd)
ART_IN_ICON = 304        # artwork size inside the 432 px adaptive foreground
OUT = Path(__file__).resolve().parents[2] / "assets" / "brand"


def edge_alpha(size: int, fade: float) -> Image.Image:
    """Opaque in the middle, fading to 0 over `fade` (fraction of size) at each edge."""
    t = np.linspace(0.0, 1.0, size)
    ramp = np.clip(np.minimum(t, 1.0 - t) / fade, 0.0, 1.0)
    ramp = ramp * ramp * (3.0 - 2.0 * ramp)
    return Image.fromarray((np.outer(ramp, ramp) * 255).astype(np.uint8), "L")


def faded(art: Image.Image, size: int, fade: float) -> Image.Image:
    im = art.resize((size, size), Image.LANCZOS).convert("RGBA")
    im.putalpha(edge_alpha(size, fade))
    return im


def main() -> None:
    art = Image.open(sys.argv[1]).convert("RGB")
    OUT.mkdir(parents=True, exist_ok=True)

    intro = Image.new("RGBA", (1080, 1080), BG + (255,))
    intro.alpha_composite(faded(art, 1080, 0.07))
    intro.convert("RGB").save(OUT / "intro_art.png", optimize=True)

    # Background layer: a dim, blurred copy so the purple glow carries to the mask edge.
    back = art.resize((432, 432), Image.LANCZOS).filter(ImageFilter.GaussianBlur(26))
    back = Image.blend(Image.new("RGB", (432, 432), BG), back, 0.7)
    back.save(OUT / "icon_background_432.png", optimize=True)

    fore = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    off = (432 - ART_IN_ICON) // 2
    fore.alpha_composite(faded(art, ART_IN_ICON, 0.11), (off, off))
    fore.save(OUT / "icon_foreground_432.png", optimize=True)

    # Legacy square icon (old launchers, and Godot's project icon).
    art.resize((192, 192), Image.LANCZOS).save(OUT / "icon_192.png", optimize=True)


if __name__ == "__main__":
    main()
