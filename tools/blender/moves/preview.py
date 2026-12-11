"""Render preview frames of the active action (side and 3/4 views)."""
import math, os
import bpy
from mathutils import Vector

def setup(engine="BLENDER_WORKBENCH", res=360):
    sc = bpy.context.scene
    sc.render.engine = engine
    sc.render.resolution_x = res
    sc.render.resolution_y = res
    sc.render.film_transparent = False
    if engine == "BLENDER_WORKBENCH":
        sh = sc.display.shading
        sh.light = "STUDIO"; sh.color_type = "TEXTURE"; sh.show_shadows = False
        sh.show_cavity = True
    sc.world = sc.world or bpy.data.worlds.new("W")
    sc.world.color = (0.55, 0.6, 0.65)
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, 0))
    plane = bpy.context.active_object
    mat = bpy.data.materials.new("Turf"); mat.diffuse_color = (0.18, 0.4, 0.2, 1)
    plane.data.materials.append(mat)
    # 1 m grid lines
    for i in range(-3, 4):
        for axis in (0, 1):
            bpy.ops.mesh.primitive_cube_add(size=1)
            c = bpy.context.active_object
            c.scale = (0.01, 6, 0.002) if axis == 0 else (6, 0.01, 0.002)
            c.location = (i, 0, 0.001) if axis == 0 else (0, i, 0.001)
            m = bpy.data.materials.new("L"); m.diffuse_color = (0.8, 0.8, 0.8, 1)
            c.data.materials.append(m)
    ico = bpy.data.objects.get("Icosphere")
    if ico: ico.hide_render = True
    cam_data = bpy.data.cameras.new("Cam"); cam_data.type = "ORTHO"; cam_data.ortho_scale = 2.4
    cam = bpy.data.objects.new("Cam", cam_data); bpy.context.collection.objects.link(cam)
    sc.camera = cam
    return cam

VIEWS = {"side": (90, 4), "front": (0, 0), "q34": (40, 15)}

def place(cam, view, target=(0, 0, 0.85)):
    yaw, pitch = VIEWS[view]
    # camera on the character's right side for 'side' (looking toward +X... from -X)
    a = math.radians(yaw); p = math.radians(pitch)
    d = 6
    pos = Vector((-math.sin(a) * math.cos(p) * d, -math.cos(a) * math.cos(p) * d, target[2] + math.sin(p) * d))
    cam.location = pos
    direction = Vector(target) - pos
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

def render_frames(cam, out_dir, frames, views=("side", "q34")):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    paths = {}
    for v in views:
        place(cam, v)
        for f in frames:
            sc.frame_set(f)
            p = os.path.join(out_dir, f"{v}_{f:03d}.png")
            sc.render.filepath = p
            bpy.ops.render.render(write_still=True)
            paths.setdefault(v, []).append(p)
    return paths
