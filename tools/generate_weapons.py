#!/usr/bin/env python3
"""
Blender Python script to generate all 18 faceted low-poly weapons + 4 character props
for FAMILY WAR in /home/antigravity/MirkoVanzetto/family-war/godot/assets/models/weapons/.
Run via: blender --background --python tools/generate_weapons.py
"""
import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

OUT_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/weapons"
os.makedirs(OUT_DIR, exist_ok=True)

_MAT_CACHE = {}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MAT_CACHE.clear()


def get_mat(name: str, rgba: tuple, roughness: float = 0.65, metallic: float = 0.05, emission: tuple = None):
    if name in _MAT_CACHE:
        return _MAT_CACHE[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = 1.6
    _MAT_CACHE[name] = mat
    return mat


def add_box(bm, center, size, mat_idx=0, rot_euler=(0.0, 0.0, 0.0), bevel=0.0):
    sx, sy, sz = size
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    mat_rot = Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    mat_scale = Matrix.Diagonal((sx, sy, sz, 1.0))
    mat_trans = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=mat_trans @ mat_rot @ mat_scale, verts=verts)
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
        f.smooth = False
    if bevel > 0.0:
        edges = list({e for f in faces for e in f.edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect='EDGES')
    return verts


def add_cyl(bm, center, radius_bottom, radius_top, depth, segments=8, mat_idx=0, rot_euler=(0.0, 0.0, 0.0)):
    ret = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius_bottom,
        radius2=radius_top,
        depth=depth,
    )
    verts = ret["verts"]
    mat_rot = Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    mat_trans = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=mat_trans @ mat_rot, verts=verts)
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
        f.smooth = False
    return verts


def build_and_export(filename: str, materials: list, build_fn):
    reset_scene()
    mesh = bpy.data.meshes.new(filename)
    obj = bpy.data.objects.new(filename, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m_args in materials:
        mat = get_mat(*m_args)
        obj.data.materials.append(mat)
    bm = bmesh.new()
    build_fn(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    # Forward axis in Godot is -Z, up is +Y. Blender export glTF uses +Y up automatically.
    # Orient weapon pointing toward -Y in Blender so in glTF (+Y up) it points toward -Z (forward)!
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )
    print(f"Exported {out_path}")


# Common materials palette
GUNMETAL = ("Gunmetal", (0.18, 0.20, 0.22, 1.0), 0.45, 0.65)
DARK_STEEL = ("DarkSteel", (0.10, 0.11, 0.12, 1.0), 0.4, 0.75)
SILVER = ("Silver", (0.68, 0.71, 0.74, 1.0), 0.30, 0.85)
WOOD = ("Wood", (0.44, 0.24, 0.12, 1.0), 0.72, 0.02)
OLIVE = ("Olive", (0.24, 0.30, 0.19, 1.0), 0.70, 0.05)
GOLD = ("Gold", (0.85, 0.65, 0.20, 1.0), 0.28, 0.90)
POLY_BLACK = ("PolyBlack", (0.13, 0.13, 0.15, 1.0), 0.65, 0.10)
GLASS_BLUE = ("GlassBlue", (0.18, 0.55, 0.80, 1.0), 0.15, 0.2)
NEON_YELLOW = ("NeonYellow", (0.88, 0.92, 0.14, 1.0), 0.45, 0.1)


# Note on Blender -> Godot orientation with export_yup=True:
# Blender (X, Y, Z) maps to Godot (X, Z, -Y).
# So in Blender: +Y is BACK (toward camera/shoulder), -Y is FORWARD (muzzle), +Z is UP, +X is RIGHT.

def make_sniper_hunter(bm):
    # 0: Gunmetal, 1: Wood, 2: DarkSteel, 3: GlassBlue
    add_box(bm, (0, 0.18, 0.01), (0.065, 0.38, 0.10), 1, bevel=0.005)  # stock
    add_box(bm, (0, 0.03, -0.06), (0.045, 0.06, 0.11), 1, rot_euler=(0.35, 0, 0))  # grip
    add_box(bm, (0, -0.08, 0.03), (0.06, 0.32, 0.08), 0)  # receiver
    add_cyl(bm, (0, -0.44, 0.04), 0.018, 0.015, 0.48, 8, 2, rot_euler=(math.pi / 2, 0, 0))  # barrel
    add_cyl(bm, (0, -0.68, 0.04), 0.026, 0.024, 0.06, 8, 2, rot_euler=(math.pi / 2, 0, 0))  # muzzle brake
    # Scope
    add_box(bm, (0, -0.06, 0.085), (0.035, 0.12, 0.03), 2)
    add_cyl(bm, (0, -0.07, 0.115), 0.026, 0.026, 0.22, 8, 2, rot_euler=(math.pi / 2, 0, 0))
    add_cyl(bm, (0, -0.19, 0.115), 0.034, 0.032, 0.05, 8, 2, rot_euler=(math.pi / 2, 0, 0))
    add_cyl(bm, (0, -0.215, 0.115), 0.028, 0.028, 0.01, 8, 3, rot_euler=(math.pi / 2, 0, 0))
    # Mag & Bolt
    add_box(bm, (0, -0.10, -0.045), (0.042, 0.09, 0.075), 2)
    add_cyl(bm, (0.045, -0.02, 0.045), 0.008, 0.008, 0.05, 6, 0, rot_euler=(0, math.pi / 2, 0))


def make_compact_smg(bm):
    # 0: DarkSteel, 1: PolyBlack, 2: Gunmetal
    add_box(bm, (0, -0.07, 0.03), (0.058, 0.28, 0.085), 1, bevel=0.004)
    add_box(bm, (0, -0.03, -0.06), (0.042, 0.055, 0.11), 0, rot_euler=(0.2, 0, 0))
    add_box(bm, (0, -0.03, -0.14), (0.032, 0.042, 0.11), 2, rot_euler=(0.2, 0, 0))  # extended mag in grip
    add_cyl(bm, (0, -0.25, 0.035), 0.016, 0.016, 0.10, 8, 0, rot_euler=(math.pi / 2, 0, 0))
    add_box(bm, (0, 0.11, 0.02), (0.035, 0.12, 0.02), 2)  # wire stock
    add_box(bm, (0, -0.08, 0.085), (0.035, 0.07, 0.03), 0)  # holo sight


def make_dagger(bm):
    # 0: Silver, 1: PolyBlack, 2: Gold
    add_cyl(bm, (0, 0, -0.03), 0.016, 0.018, 0.12, 6, 1)  # handle
    add_box(bm, (0, 0, 0.035), (0.08, 0.022, 0.016), 2)  # guard
    add_box(bm, (0, 0, 0.13), (0.032, 0.010, 0.18), 0)  # blade
    add_cyl(bm, (0, 0, 0.25), 0.018, 0.001, 0.06, 4, 0)  # tip


def make_bazooka(bm):
    # 0: Olive, 1: DarkSteel, 2: Wood, 3: Gold/Brass
    add_cyl(bm, (0, 0.02, 0.05), 0.075, 0.075, 0.85, 10, 0, rot_euler=(math.pi / 2, 0, 0))  # main tube
    add_cyl(bm, (0, -0.43, 0.05), 0.092, 0.075, 0.08, 10, 1, rot_euler=(math.pi / 2, 0, 0))  # flared muzzle
    add_cyl(bm, (0, 0.45, 0.05), 0.085, 0.075, 0.07, 10, 1, rot_euler=(math.pi / 2, 0, 0))  # rear venturi
    add_box(bm, (0, -0.05, -0.055), (0.045, 0.06, 0.11), 2, rot_euler=(0.15, 0, 0))  # grip
    add_box(bm, (0, -0.20, -0.045), (0.045, 0.05, 0.09), 1)  # foregrip
    # Warhead peeking out front!
    add_cyl(bm, (0, -0.47, 0.05), 0.058, 0.01, 0.16, 8, 3, rot_euler=(math.pi / 2, 0, 0))


def make_revolver(bm):
    # 0: Silver, 1: Wood, 2: DarkSteel
    add_box(bm, (0, 0.03, -0.045), (0.036, 0.055, 0.105), 1, rot_euler=(0.32, 0, 0))
    add_box(bm, (0, -0.05, 0.025), (0.038, 0.13, 0.06), 0)
    add_cyl(bm, (0, -0.06, 0.03), 0.026, 0.026, 0.065, 8, 2, rot_euler=(math.pi / 2, 0, 0))  # cylinder
    add_box(bm, (0, -0.19, 0.04), (0.026, 0.16, 0.038), 0)  # barrel rib


def make_scimitar(bm):
    # 0: Silver, 1: Gold, 2: Wood
    add_cyl(bm, (0, 0, -0.04), 0.018, 0.018, 0.14, 6, 2)
    add_box(bm, (0, 0, 0.035), (0.10, 0.025, 0.02), 1)  # ornate gold crossguard
    # Curved segmented blade
    segs = [
        ((0, 0.00, 0.11), 0.045, 0.14, 0.08),
        ((0, -0.025, 0.24), 0.052, 0.15, 0.28),
        ((0, -0.075, 0.36), 0.046, 0.14, 0.52),
        ((0, -0.145, 0.45), 0.026, 0.11, 0.78),
    ]
    for pos, w, h, rx in segs:
        add_box(bm, pos, (0.012, w, h), 0, rot_euler=(rx, 0, 0))


def make_rapid_smg(bm):
    # 0: PolyBlack, 1: Gunmetal, 2: DarkSteel
    add_box(bm, (0, -0.09, 0.02), (0.06, 0.30, 0.095), 0, bevel=0.004)
    add_box(bm, (0, 0.02, -0.06), (0.042, 0.055, 0.105), 1, rot_euler=(0.25, 0, 0))
    add_box(bm, (0, -0.14, -0.08), (0.032, 0.045, 0.16), 2, rot_euler=(-0.2, 0, 0))  # forward angled mag
    add_box(bm, (0, 0.14, 0.025), (0.045, 0.18, 0.07), 1)  # stock
    add_cyl(bm, (0, -0.28, 0.03), 0.018, 0.018, 0.10, 8, 2, rot_euler=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.08, 0.08), (0.035, 0.07, 0.025), 2)


def make_burst_pistol(bm):
    # 0: Gunmetal, 1: PolyBlack, 2: DarkSteel
    add_box(bm, (0, 0.02, -0.045), (0.038, 0.052, 0.105), 1, rot_euler=(0.24, 0, 0))
    add_box(bm, (0, -0.09, 0.025), (0.038, 0.21, 0.048), 0)
    add_cyl(bm, (0, -0.22, 0.03), 0.013, 0.013, 0.06, 8, 2, rot_euler=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.14, -0.015), (0.028, 0.03, 0.05), 2)  # front mini grip


def make_rainbow_bong(bm):
    # Rainbow colors: Red, Orange, Yellow, Green, Blue, Purple
    # Stacked vertical chamber
    add_cyl(bm, (0, 0, -0.02), 0.075, 0.075, 0.08, 8, 0)  # Red base
    add_cyl(bm, (0, 0, 0.05), 0.065, 0.045, 0.07, 8, 1)   # Orange bulb
    add_cyl(bm, (0, 0, 0.11), 0.040, 0.038, 0.06, 8, 2)   # Yellow
    add_cyl(bm, (0, 0, 0.17), 0.038, 0.038, 0.06, 8, 3)   # Green
    add_cyl(bm, (0, 0, 0.23), 0.038, 0.038, 0.06, 8, 4)   # Blue
    add_cyl(bm, (0, 0, 0.29), 0.046, 0.046, 0.04, 8, 5)   # Purple mouthpiece
    add_cyl(bm, (0, -0.065, 0.07), 0.016, 0.024, 0.07, 6, 4, rot_euler=(0.75, 0, 0))  # Side bowl


def make_lever_shotgun(bm):
    # 0: Gunmetal, 1: Wood, 2: DarkSteel
    add_box(bm, (0, 0.10, -0.01), (0.05, 0.22, 0.075), 1, rot_euler=(0.22, 0, 0))  # short curved stock
    add_box(bm, (0, -0.07, 0.025), (0.055, 0.20, 0.08), 0)  # receiver
    add_box(bm, (0, -0.02, -0.045), (0.025, 0.11, 0.045), 2)  # lever loop
    add_cyl(bm, (0, -0.32, 0.045), 0.020, 0.019, 0.34, 8, 2, rot_euler=(math.pi / 2, 0, 0))  # barrel
    add_cyl(bm, (0, -0.28, 0.015), 0.017, 0.017, 0.26, 8, 0, rot_euler=(math.pi / 2, 0, 0))  # mag tube
    add_box(bm, (0, -0.26, 0.005), (0.048, 0.16, 0.04), 1)  # wood forend


def make_heavy_pistol_45(bm):
    # 0: Gunmetal, 1: Wood, 2: Silver
    add_box(bm, (0, 0.03, -0.045), (0.036, 0.052, 0.10), 1, rot_euler=(0.24, 0, 0))
    add_box(bm, (0, -0.08, 0.025), (0.038, 0.20, 0.048), 0)
    add_box(bm, (0, -0.08, -0.002), (0.032, 0.16, 0.02), 2)


def make_annihilator_50(bm):
    # 0: Gold, 1: DarkSteel, 2: Silver
    add_box(bm, (0, 0.04, -0.055), (0.044, 0.065, 0.125), 1, rot_euler=(0.30, 0, 0))
    add_box(bm, (0, -0.07, 0.03), (0.05, 0.17, 0.075), 0)
    add_cyl(bm, (0, -0.08, 0.035), 0.034, 0.034, 0.085, 8, 1, rot_euler=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.26, 0.042), (0.038, 0.24, 0.055), 0)
    add_box(bm, (0, -0.26, 0.068), (0.024, 0.22, 0.018), 2)


def make_brass_knuckles(bm):
    # 0: Gold, 1: DarkSteel
    add_box(bm, (0, 0, 0), (0.11, 0.025, 0.035), 0)
    for ox in (-0.038, -0.013, 0.013, 0.038):
        add_cyl(bm, (ox, 0, 0.032), 0.014, 0.014, 0.022, 6, 0, rot_euler=(math.pi / 2, 0, 0))
        add_box(bm, (ox, 0, 0.052), (0.012, 0.016, 0.022), 1)  # spikes


def make_carbine_m4(bm):
    # 0: PolyBlack, 1: Gunmetal, 2: DarkSteel
    add_box(bm, (0, 0.16, 0.015), (0.048, 0.22, 0.095), 0)
    add_box(bm, (0, 0.02, -0.055), (0.042, 0.05, 0.10), 1, rot_euler=(0.24, 0, 0))
    add_box(bm, (0, -0.10, 0.03), (0.058, 0.28, 0.08), 1)
    add_box(bm, (0, -0.12, -0.07), (0.034, 0.065, 0.13), 2, rot_euler=(-0.15, 0, 0))
    add_box(bm, (0, -0.26, 0.035), (0.048, 0.16, 0.055), 0)  # quad rail
    add_cyl(bm, (0, -0.40, 0.035), 0.015, 0.015, 0.14, 8, 2, rot_euler=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.09, 0.088), (0.038, 0.09, 0.04), 2)  # red dot


def make_silenced_pistol(bm):
    # 0: DarkSteel, 1: PolyBlack
    add_box(bm, (0, 0.03, -0.045), (0.036, 0.05, 0.10), 1, rot_euler=(0.22, 0, 0))
    add_box(bm, (0, -0.08, 0.025), (0.036, 0.18, 0.046), 0)
    add_cyl(bm, (0, -0.26, 0.028), 0.021, 0.021, 0.18, 8, 1, rot_euler=(math.pi / 2, 0, 0))  # suppressor


def make_taser_knife(bm):
    # 0: NeonYellow, 1: PolyBlack, 2: Silver
    add_box(bm, (0, 0, 0.01), (0.036, 0.045, 0.14), 0)
    add_box(bm, (0, 0, 0.09), (0.042, 0.05, 0.05), 1)
    add_box(bm, (-0.014, 0, 0.14), (0.008, 0.012, 0.06), 2)
    add_box(bm, (0.014, 0, 0.14), (0.008, 0.012, 0.06), 2)


def make_beretta_m16(bm):
    # AR Beretta / M16 Auto style with carry handle + rifle grip
    # 0: DarkSteel, 1: PolyBlack, 2: Gunmetal
    add_box(bm, (0, 0.18, 0.01), (0.048, 0.26, 0.10), 1)  # full rifle stock
    add_box(bm, (0, 0.02, -0.055), (0.042, 0.05, 0.10), 1, rot_euler=(0.24, 0, 0))
    add_box(bm, (0, -0.10, 0.03), (0.056, 0.28, 0.08), 0)
    add_box(bm, (0, -0.09, 0.09), (0.032, 0.16, 0.042), 0)  # carry handle
    add_box(bm, (0, -0.12, -0.075), (0.034, 0.065, 0.14), 2, rot_euler=(-0.16, 0, 0))
    add_box(bm, (0, -0.30, 0.032), (0.048, 0.22, 0.056), 1)  # ribbed handguard
    add_cyl(bm, (0, -0.47, 0.035), 0.015, 0.015, 0.16, 8, 0, rot_euler=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.43, 0.07), (0.014, 0.03, 0.05), 0)  # front sight post


def make_riot_baton(bm):
    # 0: PolyBlack, 1: DarkSteel
    add_cyl(bm, (0, 0, 0.12), 0.022, 0.022, 0.42, 8, 0)
    add_cyl(bm, (0, 0.055, 0.02), 0.016, 0.016, 0.12, 8, 1, rot_euler=(math.pi / 2, 0, 0))  # tonfa side handle


def make_flying_carpet(bm):
    # 0: RoyalBlue, 1: Gold, 2: Crimson, 3: CreamFringe
    add_box(bm, (0, 0, 0), (1.05, 1.55, 0.035), 0)
    add_box(bm, (0, 0, 0.004), (0.86, 1.32, 0.035), 1)
    add_box(bm, (0, 0, 0.008), (0.70, 1.12, 0.035), 2)
    add_box(bm, (0, 0, 0.012), (0.34, 0.56, 0.035), 1)
    for i in range(9):
        x = -0.44 + i * 0.11
        add_box(bm, (x, -0.83, 0), (0.025, 0.12, 0.015), 3)
        add_box(bm, (x, 0.83, 0), (0.025, 0.12, 0.015), 3)


def make_cat_pet(bm):
    # Tuxedo black & white cat from EPICALEE concept!
    # 0: White, 1: Black, 2: Pink
    add_box(bm, (0, 0, 0.18), (0.18, 0.34, 0.16), 0)        # white torso base
    add_box(bm, (0, 0.02, 0.22), (0.19, 0.26, 0.11), 1)     # black saddle
    add_box(bm, (0, -0.18, 0.30), (0.18, 0.16, 0.16), 0)    # white lower face
    add_box(bm, (0, -0.18, 0.35), (0.19, 0.165, 0.09), 1)   # black top head
    add_box(bm, (0, -0.265, 0.31), (0.04, 0.02, 0.03), 2)   # pink nose
    add_box(bm, (-0.06, -0.17, 0.42), (0.05, 0.04, 0.07), 1)  # ear L
    add_box(bm, (0.06, -0.17, 0.42), (0.05, 0.04, 0.07), 1)   # ear R
    for lx in (-0.055, 0.055):
        for ly in (-0.11, 0.11):
            add_box(bm, (lx, ly, 0.06), (0.05, 0.05, 0.12), 0)  # white paws
    # Upright tail with white tip
    add_box(bm, (0, 0.19, 0.31), (0.04, 0.04, 0.18), 1, rot_euler=(-0.3, 0, 0))
    add_box(bm, (0, 0.22, 0.41), (0.042, 0.042, 0.06), 0, rot_euler=(-0.3, 0, 0))


def make_smartphone(bm):
    # 0: PolyBlack, 1: Silver, 2: GlassBlue
    add_box(bm, (0, 0, 0), (0.085, 0.015, 0.165), 0)
    add_box(bm, (0, 0.008, 0), (0.076, 0.004, 0.15), 2)
    add_box(bm, (0, -0.009, 0.01), (0.022, 0.004, 0.026), 1)


def main():
    RED = ("Red", (0.85, 0.15, 0.18, 1.0), 0.35, 0.1)
    ORANGE = ("Orange", (0.95, 0.45, 0.10, 1.0), 0.35, 0.1)
    YELLOW = ("Yellow", (0.95, 0.88, 0.12, 1.0), 0.35, 0.1)
    GREEN = ("Green", (0.18, 0.78, 0.25, 1.0), 0.35, 0.1)
    BLUE = ("Blue", (0.18, 0.48, 0.92, 1.0), 0.35, 0.1)
    PURPLE = ("Purple", (0.62, 0.20, 0.85, 1.0), 0.35, 0.1)
    R_BLUE = ("RoyalBlue", (0.16, 0.30, 0.56, 1.0), 0.85, 0.0)
    CRIMSON = ("Crimson", (0.62, 0.16, 0.18, 1.0), 0.85, 0.0)
    CREAM = ("Cream", (0.88, 0.84, 0.72, 1.0), 0.85, 0.0)
    CAT_W = ("CatWhite", (0.92, 0.92, 0.94, 1.0), 0.75, 0.0)
    CAT_B = ("CatBlack", (0.12, 0.12, 0.14, 1.0), 0.75, 0.0)
    CAT_P = ("CatPink", (0.92, 0.56, 0.62, 1.0), 0.65, 0.0)

    build_and_export("sniper_hunter.glb", [GUNMETAL, WOOD, DARK_STEEL, GLASS_BLUE], make_sniper_hunter)
    build_and_export("compact_smg.glb", [DARK_STEEL, POLY_BLACK, GUNMETAL], make_compact_smg)
    build_and_export("dagger.glb", [SILVER, POLY_BLACK, GOLD], make_dagger)
    build_and_export("bazooka.glb", [OLIVE, DARK_STEEL, WOOD, GOLD], make_bazooka)
    build_and_export("revolver.glb", [SILVER, WOOD, DARK_STEEL], make_revolver)
    build_and_export("scimitar.glb", [SILVER, GOLD, WOOD], make_scimitar)
    build_and_export("rapid_smg.glb", [POLY_BLACK, GUNMETAL, DARK_STEEL], make_rapid_smg)
    build_and_export("burst_pistol.glb", [GUNMETAL, POLY_BLACK, DARK_STEEL], make_burst_pistol)
    build_and_export("rainbow_bong.glb", [RED, ORANGE, YELLOW, GREEN, BLUE, PURPLE], make_rainbow_bong)
    build_and_export("lever_shotgun.glb", [GUNMETAL, WOOD, DARK_STEEL], make_lever_shotgun)
    build_and_export("heavy_pistol_45.glb", [GUNMETAL, WOOD, SILVER], make_heavy_pistol_45)
    build_and_export("annihilator_50.glb", [GOLD, DARK_STEEL, SILVER], make_annihilator_50)
    build_and_export("brass_knuckles.glb", [GOLD, DARK_STEEL], make_brass_knuckles)
    build_and_export("carbine_m4.glb", [POLY_BLACK, GUNMETAL, DARK_STEEL], make_carbine_m4)
    build_and_export("silenced_pistol.glb", [DARK_STEEL, POLY_BLACK], make_silenced_pistol)
    build_and_export("taser_knife.glb", [NEON_YELLOW, POLY_BLACK, SILVER], make_taser_knife)
    build_and_export("beretta_m16.glb", [DARK_STEEL, POLY_BLACK, GUNMETAL], make_beretta_m16)
    build_and_export("riot_baton.glb", [POLY_BLACK, DARK_STEEL], make_riot_baton)
    build_and_export("flying_carpet.glb", [R_BLUE, GOLD, CRIMSON, CREAM], make_flying_carpet)
    build_and_export("cat_pet.glb", [CAT_W, CAT_B, CAT_P], make_cat_pet)
    build_and_export("smartphone.glb", [POLY_BLACK, SILVER, GLASS_BLUE], make_smartphone)


if __name__ == "__main__":
    main()
