"""Re-export Mesh2Motion clips as plain (uncompressed) .glb files (issue #125).

    blender --background --python tools/blender/decode_clips.py -- in_dir out_dir

The library files use compressed buffers that tools/art/add_clips.py cannot read.
Use full paths if Blender is a Flatpak.
"""
import os
import sys

import bpy

source, target = sys.argv[sys.argv.index("--") + 1:]
for name in sorted(os.listdir(source)):
    if name.endswith(".glb"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=os.path.join(source, name))
        bpy.ops.export_scene.gltf(filepath=os.path.join(target, name), export_format="GLB",
                                  export_optimize_animation_size=False)
