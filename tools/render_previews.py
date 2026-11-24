#!/usr/bin/env python3
"""
Renders high-resolution studio preview PNGs of the generated .glb characters
using Cycles CPU so we can visually inspect every detail against the concept art.
"""
import math
import os
import bpy
from mathutils import Euler, Vector

CHAR_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/characters"
PROP_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/weapons"
OUT_DIR = "/tmp/fw_renders"
os.makedirs(OUT_DIR, exist_ok=True)


def setup_studio(res_x=960, res_y=540):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y

    # Warm desert studio world
    world = bpy.data.worlds.new("Studio")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.08, 0.07, 0.06, 1.0)
    bg.inputs[1].default_value = 0.8
    scene.world = world

    # Ground floor
    bpy.ops.mesh.primitive_plane_add(size=14.0, location=(0, 0, 0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("Ground")
    gmat.use_nodes = True
    gmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.22, 0.14, 0.08, 1.0)
    gmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.92
    ground.data.materials.append(gmat)

    # Key, Fill, Rim lights
    for name, loc, rot_deg, energy, col in [
        ("Key", (2.4, -2.8, 3.2), (55, 0, 38), 320.0, (1.0, 0.95, 0.88)),
        ("Fill", (-2.6, -2.2, 2.2), (65, 0, -42), 140.0, (0.82, 0.88, 1.0)),
        ("Rim", (0.2, 2.8, 2.8), (-55, 0, 180), 220.0, (1.0, 0.92, 0.80)),
    ]:
        ldata = bpy.data.lights.new(name, type='AREA')
        ldata.energy = energy
        ldata.size = 2.2
        ldata.color = col
        lobj = bpy.data.objects.new(name, ldata)
        lobj.location = loc
        lobj.rotation_euler = Euler([math.radians(a) for a in rot_deg], 'XYZ')
        scene.collection.objects.link(lobj)

    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 48.0
    cam_obj = bpy.data.objects.new("Cam", cam_data)
    cam_obj.location = (0.95, -3.55, 1.15)
    direction = Vector((0.0, 0.0, 0.92)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return scene


def render_character(cid: str, extra_props=None):
    scene = setup_studio(720, 540)
    glb_path = os.path.join(CHAR_DIR, f"{cid}.glb")
    bpy.ops.import_scene.gltf(filepath=glb_path)
    if extra_props:
        for pfile, loc, rot_deg, scl in extra_props:
            ppath = os.path.join(PROP_DIR, pfile)
            if os.path.exists(ppath):
                bpy.ops.import_scene.gltf(filepath=ppath)
                obj = bpy.context.selected_objects[0]
                obj.location = loc
                obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], 'XYZ')
                obj.scale = (scl, scl, scl)

    out_file = os.path.join(OUT_DIR, f"{cid}.png")
    scene.render.filepath = out_file
    bpy.ops.render.render(write_still=True)
    print(f"Rendered {out_file}")


def main():
    render_character("baso")
    render_character("nima_al_quarismi", [("flying_carpet.glb", (0, 0, 0.02), (0, 0, 0), 1.0), ("scimitar.glb", (0.38, -0.18, 0.85), (75, 0, -20), 1.1)])
    render_character("twins_towers", [("rainbow_bong.glb", (0.32, -0.22, 0.88), (10, 0, 0), 1.0)])
    render_character("don_micio", [("heavy_pistol_45.glb", (0.36, -0.22, 0.82), (0, 0, 0), 1.1)])
    render_character("epicalee", [("cat_pet.glb", (-0.52, -0.10, 0.0), (0, 0, -18), 1.1), ("smartphone.glb", (-0.28, -0.26, 1.02), (25, 0, 20), 1.0)])
    render_character("lvi", [("beretta_m16.glb", (0.12, -0.28, 0.98), (0, 12, -65), 1.0)])


if __name__ == "__main__":
    main()
