"""Bake the skin mask for the base player (issue #889).

Usage: python3 tools/art/bake_skin_mask.py [albedo.png] [jersey_mask.png] [skin_mask.png]
       [value_min]
       (pass - as the jersey mask for a texture with no jersey, like a head from #891, and a
       higher value_min where painted short hair has the same hue as the skin but is darker)

The body and head share one Meshy texture atlas with the skin painted in. The
skin mask is white where a texel is skin and black elsewhere, so the jersey
shader can retint skin to PlayerData.skin_tone and keep the painted shading.
A texel is skin when the jersey mask leaves it alone (not tank, shorts or
shoes) and its colour is a skin colour: orange hue, mid saturation, not dark
(so hair, brows, eyes and the dark UV fringe stay as painted). The edge is
softened by one texel so the tint does not leave a hard line.
Prints skin_reference: the mean linear brightness of the skin texels, which
the shader divides by to keep the shading (PlayerLookTuning.skin_reference).
Re-run whenever the body texture or the jersey mask changes.
"""
import sys
import numpy as np
from PIL import Image, ImageFilter

args = sys.argv[1:]
src = args[0] if len(args) > 0 else "assets/characters/base_player_texture_0.png"
jersey = args[1] if len(args) > 1 else "assets/characters/base_player_jersey_mask.png"
dst = args[2] if len(args) > 2 else "assets/characters/base_player_skin_mask.png"

# Colour class for skin, in HSV (hue in degrees, saturation and value 0..1).
HUE_MIN, HUE_MAX = 3.0, 40.0
SAT_MIN, SAT_MAX = 0.18, 0.75
VALUE_MIN = float(args[3]) if len(args) > 3 else 0.33

rgb = np.asarray(Image.open(src).convert("RGB")).astype(np.float64) / 255.0
if jersey == "-":
    free = np.ones(rgb.shape[:2], dtype=bool)
else:
    mask = np.asarray(Image.open(jersey).convert("RGB"))
    free = mask.sum(axis=2) == 0
r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
high = rgb.max(axis=2)
low = rgb.min(axis=2)
spread = np.maximum(high - low, 1e-6)
sat = np.where(high > 0.0, (high - low) / np.maximum(high, 1e-6), 0.0)
hue = np.where(high == r, ((g - b) / spread) % 6.0,
               np.where(high == g, (b - r) / spread + 2.0, (r - g) / spread + 4.0)) * 60.0
skin = free & (hue > HUE_MIN) & (hue < HUE_MAX) & (sat > SAT_MIN) & (sat < SAT_MAX) & (high > VALUE_MIN)

image = Image.fromarray((skin * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(1.0))
image.save(dst, optimize=True)
luma = (rgb ** 2.2) @ np.array([0.2126, 0.7152, 0.0722])
print("skin texels: %.1f%% of the texture" % (100.0 * skin.mean()))
print("skin_reference = %.4f" % luma[skin].mean())
