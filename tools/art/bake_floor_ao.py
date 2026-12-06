"""Step 2: soft contact shadow for the floor from the top-down mask (see bake_floor_mask.gd).
Output: black RGBA whose alpha is the occlusion, used by one Decal covering the map."""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter

src = sys.argv[1] if len(sys.argv) > 1 else "/tmp/foundry_mask.png"
dst = sys.argv[2] if len(sys.argv) > 2 else "assets/textures/ao/foundry_floor_ao.png"
M_PER_PX = 100.0 / 1024.0
open_ = np.array(Image.open(src).convert("L")) > 127
d = distance_transform_edt(open_) * M_PER_PX          # metres to the nearest wall / cover
tight = np.exp(-d / 0.32) * 0.75                        # sharp crease right at the base
wide = np.exp(-d / 1.3) * 0.42                         # broad soft falloff
ao = np.clip(tight + wide, 0.0, 0.95)
ao = gaussian_filter(ao, 1.2)
ao[~open_] = 0.0                                        # nothing under walls (the decal only paints open floor)
# Opaque multiply layer for the floor materials' detail slot: white where open, plum where occluded.
PLUM = np.array([0.30, 0.22, 0.46])
rgb = 1.0 - ao[..., None] * (1.0 - PLUM)
rgb[~open_] = 1.0
Image.fromarray((rgb * 255).astype(np.uint8), "RGB").save(dst, optimize=True)
print("wrote", dst, "darkest", rgb.min())
