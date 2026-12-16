"""Bake the jersey colour mask for the base player (issue #127).

Usage: python3 tools/art/bake_jersey_mask.py [albedo.jpg] [mask.png]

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

args = [a for a in sys.argv[1:] if not a.startswith("--")]
src = args[0] if len(args) > 0 else "assets/characters/base_player_texture_0.png"
dst = args[1] if len(args) > 1 else "assets/characters/base_player_jersey_mask.png"
# --shoes=<glb>[:<height>] (#793): the bulky body has dark shoes, which colour alone cannot
# tell from the shorts. Triangles of BodyMesh lower than <height> meters (default 0.13)
# are the shoes: their texels are all trim.
# --grow=<texels> (#793): the cloth's edge texels are blends of cloth and skin, too saturated for
# the colour classes, so the original tank texture (yellow and grey fringe) peeked out along the
# neck, armholes and hem. Each region grows this many texels into the unclassified ones.
grow = int(next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--grow=")), 0))
shoes = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--shoes=")), None)


def shoe_texels(glb, height, size):
    import json
    import struct
    from PIL import ImageDraw
    data = open(glb, "rb").read()
    n = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + n])
    blob = data[28 + n:]
    prim = next(m for m in doc["meshes"] if m["name"] == "BodyMesh")["primitives"][0]

    def acc(i, dtype, width):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, dtype, a["count"] * width, off).reshape(a["count"], width)
    pos = acc(prim["attributes"]["POSITION"], np.float32, 3)
    uv = acc(prim["attributes"]["TEXCOORD_0"], np.float32, 2)
    kind = doc["accessors"][prim["indices"]]["componentType"]
    tri = acc(prim["indices"], {5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[kind], 1).ravel().reshape(-1, 3)
    img = Image.new("L", (size[0], size[1]), 0)
    draw = ImageDraw.Draw(img)
    for t in tri:
        if pos[t, 1].max() < height:  # glTF Y is up
            draw.polygon([(float(uv[i, 0]) * size[0], float(uv[i, 1]) * size[1]) for i in t],
                         fill=255, outline=255)
    return np.asarray(img.filter(ImageFilter.MaxFilter(3))) > 127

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

if shoes:
    glb, _, height = shoes.partition(":")
    foot = shoe_texels(glb, float(height or 0.13), (img.width, img.height))
    primary, secondary = primary & ~foot, secondary & ~foot
    trim = neutral & foot  # light texels elsewhere are only edge fringe (#793), not trim

masks = []
for region in (primary, secondary, trim):
    m = Image.fromarray((region * 255).astype(np.uint8))
    m = m.filter(ImageFilter.MedianFilter(3))  # drop speckle on skin edges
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
if grow:
    free = out.max(axis=2) == 0
    for _ in range(grow):
        grown = np.stack([np.asarray(Image.fromarray(out[..., i]).filter(ImageFilter.MaxFilter(3))) for i in range(3)], axis=2)
        pick = grown.argmax(axis=2)  # the strongest neighbouring region takes the texel
        add = free & (grown.max(axis=2) > 0)
        for i in range(3):
            out[..., i] = np.where(add & (pick == i), 255, out[..., i])
        free = out.max(axis=2) == 0
Image.fromarray(out, "RGB").save(dst, optimize=True)
print("detail_reference = vec3(%.4f, %.4f, %.4f)" % tuple(refs))
cover = [float((has & (winner == i)).mean()) for i in range(3)]
print("texels primary %.1f%% secondary %.1f%% trim %.1f%%" % tuple(c * 100 for c in cover))
