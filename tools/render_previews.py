#!/usr/bin/env python3
"""
Renders high-resolution studio preview PNGs of the v3 .glb characters and Nuketown v3 map
using Cycles CPU so we can visually inspect every detail.
"""
import math
import os
import bpy
from mathutils import Euler, Vector

CHAR_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/characters"
PROP_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/weapons"
MAP_PATH = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/maps/nuketown.glb"
OUT_DIR = "/tmp/fw_renders_v4"
os.makedirs(OUT_DIR, exist_ok=True)


def setup_studio(res_x=720, res_y=540):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y

    world = bpy.data.worlds.new("Studio")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.08, 0.07, 0.06, 1.0)
    bg.inputs[1].default_value = 0.85
    scene.world = world

    bpy.ops.mesh.primitive_plane_add(size=14.0, location=(0, 0, 0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("Ground")
    gmat.use_nodes = True
    gmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.22, 0.14, 0.08, 1.0)
    gmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.92
    ground.data.materials.append(gmat)

    for name, loc, rot_deg, energy, col in [
        ("Key", (2.4, -2.8, 3.2), (55, 0, 38), 320.0, (1.0, 0.95, 0.88)),
        ("Fill", (-2.6, -2.2, 2.2), (65, 0, -42), 145.0, (0.82, 0.88, 1.0)),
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


def render_nuketown():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540

    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.38, 0.60, 0.86, 1.0)
    bg.inputs[1].default_value = 0.95
    scene.world = world

    sun_d = bpy.data.lights.new("Sun", type='SUN')
    sun_d.energy = 3.8
    sun_d.color = (1.0, 0.94, 0.84)
    sun = bpy.data.objects.new("Sun", sun_d)
    sun.rotation_euler = Euler((math.radians(42), math.radians(-22), math.radians(32)), 'XYZ')
    scene.collection.objects.link(sun)

    bpy.ops.import_scene.gltf(filepath=MAP_PATH)
    # Hide invisible -colonly helper meshes so we see exact visual stairs & buildings!
    for o in bpy.data.objects:
        if "colonly" in o.name.lower():
            o.hide_render = True

    cam_data = bpy.data.cameras.new("MapCam")
    cam_data.lens = 28.0
    cam_obj = bpy.data.objects.new("MapCam", cam_data)
    cam_obj.location = (-3.5, 46.0, 17.5)
    direction = Vector((0.0, -4.0, 3.2)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    out_file = os.path.join(OUT_DIR, "nuketown_v4.png")
    scene.render.filepath = out_file
    bpy.ops.render.render(write_still=True)
    print(f"Rendered {out_file}")


def main():
    # Note: In Blender studio camera faces +Y (character faces -Y); weapons face +Y so rot Z=180 points weapon toward -Y!
    render_character("baso", [("sniper_hunter.glb", (0.22, -0.26, 0.96), (0, 0, 155), 1.0)])
    render_character("nima_al_quarismi", [("flying_carpet.glb", (0, 0, 0.02), (0, 0, 0), 1.0), ("scimitar.glb", (0.38, -0.20, 0.86), (75, 0, 160), 1.1)])
    render_character("twins_towers", [("rapid_smg.glb", (0.24, -0.26, 0.94), (0, 0, 160), 1.05), ("rainbow_bong.glb", (-0.34, -0.20, 0.88), (10, 0, 180), 1.0)])
    render_character("don_micio", [("lever_shotgun.glb", (0.24, -0.28, 0.94), (0, 0, 156), 1.05)])
    render_character("epicalee", [("cat_pet.glb", (-0.52, -0.10, 0.0), (0, 0, 162), 1.1), ("smartphone.glb", (-0.30, -0.24, 1.00), (25, 0, 200), 1.0)])
    render_character("lvi", [("beretta_m16.glb", (0.20, -0.26, 0.96), (0, 0, 155), 1.0)])
    render_nuketown()


if __name__ == "__main__":
    main()
