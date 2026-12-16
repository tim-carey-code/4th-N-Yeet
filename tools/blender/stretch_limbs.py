"""Lengthen the legs and arms of the cleaned second bulky body (#793) and rescale it to 1.83 m.

    blender --background --python tools/blender/stretch_limbs.py -- clean.glb out.glb 1.5 1.45

The Meshy body has a big torso, short legs and short arms; the 115 move clips are keyed on
longer limbs (a foot or a hand target that the body cannot reach folds the knee or elbow). Legs:
everything between the ankle (0.12 m) and the waist (0.80 m) is stretched by the first factor
and the rest shifted up, then the whole body is scaled back to 1.83 m. Arms (second factor, after
that scale): from 0.38 m out from the middle to the wrist (0.66 m), the arm is stretched along
X, the hand beyond it is only moved, so the deltoid and the hand keep their shape.
Run it on the UNRIGGED mesh; rig_character.py's "titan2" joint table is measured on the result.
"""
import sys

import bpy
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
src, dst, leg, arm = a[0], a[1], float(a[2]), float(a[3])
Z0, Z1 = 0.12, 0.80
X0, X1, ARM_Z = 0.38, 0.66, 1.15
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = [x for x in bpy.data.objects if x.type == "MESH"][0]
bpy.ops.object.select_all(action="DESELECT")
o.select_set(True)
bpy.context.view_layer.objects.active = o
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = o.data
n = len(me.vertices)
co = np.empty(n * 3)
me.vertices.foreach_get("co", co)
co = co.reshape(-1, 3)
z = co[:, 2].copy()
mid = (z > Z0) & (z <= Z1)
co[mid, 2] = Z0 + (z[mid] - Z0) * leg
co[z > Z1, 2] = z[z > Z1] + (Z1 - Z0) * (leg - 1)
co *= 1.83 / co[:, 2].max()
# The arms, measured on the scaled body: X0..X1 are the first-run numbers after the leg stretch.
x = np.abs(co[:, 0])
arms = (co[:, 2] > ARM_Z) & (x > X0)
ax = x[arms]
new = np.where(ax <= X1, X0 + (ax - X0) * arm, ax + (X1 - X0) * (arm - 1))
co[arms, 0] = np.sign(co[arms, 0]) * new
me.vertices.foreach_set("co", co.ravel())
me.update()
print("height", co[:, 2].max(), "span", co[:, 0].max() - co[:, 0].min())
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB")
