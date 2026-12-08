"""Bake the jersey colour mask for the base player (issue #127).

Usage: python3 tools/art/bake_jersey_mask.py [albedo.jpg] [mask.tga]

The Meshy base player has one mesh, one material and a fragmented UV atlas, so
there is no painted mask. This script derives one from the baked base colour
texture by colour class, and is re-runnable:
  R = primary  (the grey tank top: the jersey body)
  G = secondary (the near-black shorts)
  B = trim     (the white shoes and any white trim)
Shading detail is not stored (flat regions keep the file small): the shader
divides the texel's brightness by the region's average brightness, printed here
as detail_reference, so folds and stitching survive the recolor. Paste the
printed values into the shader's detail_reference default if the mask changes.
Skin, hair and everything else is 0 in R, G and B and keeps its own colour.
When #126 delivers separate gear meshes with painted masks, replace this file
with the painted mask; the shader does not change.
"""
import sys
import numpy as np
from PIL import Image, ImageFilter

src = sys.argv[1] if len(sys.argv) > 1 else "assets/characters/base_player_Image_0.jpg"
dst = sys.argv[2] if len(sys.argv) > 2 else "assets/characters/base_player_jersey_mask.tga"

img = Image.open(src).convert("RGB")
rgb = np.asarray(img).astype(np.float32) / 255.0
mx = rgb.max(axis=2)
mn = rgb.min(axis=2)
sat = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
val = mx
lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
luma = lin @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)  # linear, like the shader

neutral = sat < 0.22  # skin is orange (high saturation), clothes are neutral
secondary = neutral & (val < 0.30)
primary = neutral & (val >= 0.30) & (val < 0.72)
trim = neutral & (val >= 0.72)

masks = []
for region in (primary, secondary, trim):
    m = Image.fromarray((region * 255).astype(np.uint8))
    m = m.filter(ImageFilter.MedianFilter(5))  # drop speckle on skin edges
    masks.append(np.asarray(m).astype(np.float32) / 255.0)
# One class per texel: the strongest wins after smoothing.
stack = np.stack(masks, axis=2)
winner = stack.argmax(axis=2)
has = stack.max(axis=2) > 0.5
out = np.zeros(rgb.shape[:2] + (3,), dtype=np.uint8)
refs = []
for i in range(3):
    region = has & (winner == i)
    out[..., i] = region * 255
    refs.append(float(luma[region].mean()) if region.any() else 1.0)
Image.fromarray(out, "RGB").save(dst, compression="tga_rle")
print("detail_reference = vec3(%.4f, %.4f, %.4f)" % tuple(refs))
cover = [float((has & (winner == i)).mean()) for i in range(3)]
print("texels primary %.1f%% secondary %.1f%% trim %.1f%%" % tuple(c * 100 for c in cover))
