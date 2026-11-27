#!/usr/bin/env python3
"""
High-detail stylized low-poly weapon & prop generator for FAMILY WAR.
Generates 18 detailed firearms/melee weapons + 3 detailed character props (.glb).
Orientation: in Blender -Y is FORWARD (muzzle), +Y is BACK (stock), +Z is UP, +X is RIGHT
so glTF export_yup=True maps forward to -Z and up to +Y in Godot 4.

Run via: blender --background --python tools/generate_weapons.py
"""
import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix

OUT_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/weapons"
os.makedirs(OUT_DIR, exist_ok=True)

_MAT_CACHE = {}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MAT_CACHE.clear()


def _srgb_ch(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def srgb(rgba: tuple) -> tuple:
    return (_srgb_ch(rgba[0]), _srgb_ch(rgba[1]), _srgb_ch(rgba[2]), rgba[3] if len(rgba) > 3 else 1.0)


def get_mat(name: str, rgba: tuple, roughness: float = 0.55, metallic: float = 0.15, emission: tuple = None, emission_strength: float = 2.5):
    if name in _MAT_CACHE:
        return _MAT_CACHE[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = srgb(rgba)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = srgb(emission)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    _MAT_CACHE[name] = mat
    return mat


def _apply_xf(bm, verts, center, rot_euler, mat_idx, bevel=0.0):
    mat_rot = Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    mat_trans = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=mat_trans @ mat_rot, verts=verts)
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
        f.smooth = False
    if bevel > 0.0:
        edges = list({e for f in faces for e in f.edges})
        res = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect='EDGES')
        for f in res.get("faces", []):
            if f.is_valid:
                f.material_index = mat_idx
                f.smooth = False
        for v in res.get("verts", []):
            if v.is_valid:
                for lf in v.link_faces:
                    lf.material_index = mat_idx
                    lf.smooth = False
    return [v for v in verts if v.is_valid]


def add_box(bm, center, size, mat_idx=0, rot=(0.0, 0.0, 0.0), bevel=0.0025):
    sx, sy, sz = size
    ret = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)), verts=ret["verts"])
    return _apply_xf(bm, ret["verts"], center, rot, mat_idx, bevel)


def add_tapered(bm, center, bot_xy, top_xy, height, mat_idx=0, rot=(0.0, 0.0, 0.0), top_off=(0.0, 0.0), bevel=0.002):
    bx, by = bot_xy[0] * 0.5, bot_xy[1] * 0.5
    tx, ty = top_xy[0] * 0.5, top_xy[1] * 0.5
    ox, oy = top_off
    hz = height * 0.5
    coords = [
        (-bx, -by, -hz), (bx, -by, -hz), (bx, by, -hz), (-bx, by, -hz),
        (-tx + ox, -ty + oy, hz), (tx + ox, -ty + oy, hz), (tx + ox, ty + oy, hz), (-tx + ox, ty + oy, hz),
    ]
    verts = [bm.verts.new(c) for c in coords]
    for fi in [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]:
        bm.faces.new([verts[i] for i in fi])
    return _apply_xf(bm, verts, center, rot, mat_idx, bevel)


def add_cyl(bm, center, r1, r2, depth, segs=10, mat_idx=0, rot=(0.0, 0.0, 0.0)):
    ret = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    return _apply_xf(bm, ret["verts"], center, rot, mat_idx, 0.0)


def add_trigger_group(bm, y_pos, z_pos, guard_mat, grip_mat):
    # Ergonomic pistol grip + trigger guard + curved trigger
    add_tapered(bm, (0, y_pos + 0.025, z_pos - 0.065), (0.034, 0.052), (0.038, 0.048), 0.115, grip_mat, rot=(0.30, 0, 0), bevel=0.004)
    add_box(bm, (0, y_pos - 0.025, z_pos - 0.032), (0.014, 0.058, 0.008), guard_mat, bevel=0.001)
    add_box(bm, (0, y_pos - 0.052, z_pos - 0.015), (0.014, 0.008, 0.036), guard_mat, bevel=0.001)
    add_box(bm, (0, y_pos - 0.022, z_pos - 0.014), (0.008, 0.012, 0.026), guard_mat, rot=(0.35, 0, 0), bevel=0.001)


def add_picatinny_rail(bm, y_start, y_end, z_pos, width, mat_idx):
    length = abs(y_end - y_start)
    ymid = 0.5 * (y_start + y_end)
    add_box(bm, (0, ymid, z_pos), (width, length, 0.010), mat_idx, bevel=0.001)
    ribs = max(3, int(length / 0.022))
    for i in range(ribs):
        ry = y_end + (i + 0.5) * (length / ribs) if y_end < y_start else y_start + (i + 0.5) * (length / ribs)
        add_box(bm, (0, ry, z_pos + 0.007), (width * 1.06, 0.010, 0.006), mat_idx, bevel=0.0008)


def build_and_export(filename: str, materials: list, build_fn):
    reset_scene()
    mesh = bpy.data.meshes.new(filename)
    obj = bpy.data.objects.new(filename, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m_args in materials:
        obj.data.materials.append(get_mat(*m_args))
    bm = bmesh.new()
    build_fn(bm)
    # Mirror Y -> -Y so muzzle (-Y in builder) becomes +Y in Blender -> Godot -Z (FORWARD!), keeping +X right & +Z up!
    bmesh.ops.scale(bm, vec=(1.0, -1.0, 1.0), verts=bm.verts)
    for f in bm.faces:
        f.normal_flip()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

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
    print(f"Exported {out_path} ({len(mesh.polygons)} polys)")


# Shared Material Definitions
GUNMETAL = ("Gunmetal", (0.20, 0.22, 0.25, 1.0), 0.38, 0.72)
DARK_STEEL = ("DarkSteel", (0.10, 0.11, 0.13, 1.0), 0.35, 0.80)
SILVER = ("Silver", (0.74, 0.77, 0.80, 1.0), 0.24, 0.90)
WALNUT = ("Walnut", (0.38, 0.20, 0.10, 1.0), 0.68, 0.02)
OLIVE_DRAB = ("OliveDrab", (0.23, 0.29, 0.18, 1.0), 0.65, 0.08)
POLY_BLACK = ("PolyBlack", (0.13, 0.14, 0.16, 1.0), 0.62, 0.12)
TAN_FDE = ("TanFDE", (0.58, 0.49, 0.36, 1.0), 0.68, 0.05)
GOLD = ("Gold", (0.88, 0.68, 0.20, 1.0), 0.25, 0.92)
OPTIC_CYAN = ("OpticCyan", (0.15, 0.78, 0.95, 1.0), 0.12, 0.3, (0.15, 0.78, 0.95, 1.0), 1.8)
SIGHT_GREEN = ("SightGreen", (0.20, 1.0, 0.35, 1.0), 0.2, 0.0, (0.20, 1.0, 0.35, 1.0), 3.0)
SIGHT_RED = ("SightRed", (1.0, 0.18, 0.15, 1.0), 0.2, 0.0, (1.0, 0.18, 0.15, 1.0), 3.2)
NEON_LIME = ("NeonLime", (0.85, 0.95, 0.12, 1.0), 0.45, 0.1)


def make_sniper_hunter(bm):
    # AWP / Krunker Hunter Bolt-Action Sniper: 0:Olive/Tan chassis, 1:DarkSteel, 2:Gunmetal, 3:OpticCyan, 4:Silver
    # Thumbhole chassis stock + cheekpad + rubber buttpad
    add_box(bm, (0, 0.32, -0.005), (0.046, 0.032, 0.125), 1, bevel=0.003)  # buttpad
    add_tapered(bm, (0, 0.19, 0.005), (0.044, 0.115), (0.048, 0.085), 0.24, 0, rot=(math.pi / 2, 0, 0), bevel=0.005)
    add_box(bm, (0, 0.20, 0.062), (0.048, 0.14, 0.032), 1, bevel=0.004)  # raised cheek rest
    add_trigger_group(bm, 0.02, 0.005, 1, 0)
    # Chassis forend + receiver + ejection port + bolt handle
    add_box(bm, (0, -0.11, 0.015), (0.054, 0.36, 0.068), 0, bevel=0.005)
    add_box(bm, (0, -0.07, 0.055), (0.050, 0.24, 0.045), 2, bevel=0.004)  # upper steel action
    add_box(bm, (0.024, -0.06, 0.058), (0.008, 0.085, 0.024), 4, bevel=0.001)  # silver bolt carrier
    # Bolt handle + knob
    add_cyl(bm, (0.042, -0.015, 0.052), 0.006, 0.006, 0.045, 8, 1, rot=(0, math.pi / 2, -0.25))
    add_cyl(bm, (0.065, -0.010, 0.045), 0.014, 0.012, 0.022, 8, 1, rot=(0, math.pi / 2, 0))
    # Detachable box magazine
    add_tapered(bm, (0, -0.10, -0.052), (0.034, 0.088), (0.036, 0.095), 0.085, 1, bevel=0.003)
    # Long heavy free-floating barrel + tank-style multi-port muzzle brake
    add_cyl(bm, (0, -0.50, 0.052), 0.017, 0.014, 0.56, 12, 1, rot=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.80, 0.052), (0.036, 0.085, 0.032), 2, bevel=0.003)  # 3-chamber brake
    for my in (-0.78, -0.81):
        add_box(bm, (0, my, 0.052), (0.040, 0.012, 0.018), 1)
    # Folded bipod legs under forend
    for sx in (-0.024, 0.024):
        add_cyl(bm, (sx, -0.34, -0.015), 0.007, 0.006, 0.16, 8, 1, rot=(math.pi / 2, 0, 0))
    # Top Picatinny rail + dual scope rings + high-magnification Sniper Scope + glowing cyan ocular!
    add_picatinny_rail(bm, 0.03, -0.20, 0.082, 0.032, 1)
    for ry in (-0.02, -0.14):
        add_box(bm, (0, ry, 0.102), (0.038, 0.024, 0.036), 1, bevel=0.002)
    add_cyl(bm, (0, -0.08, 0.122), 0.022, 0.022, 0.24, 12, 2, rot=(math.pi / 2, 0, 0))  # main scope tube
    add_cyl(bm, (0, -0.225, 0.122), 0.034, 0.022, 0.075, 12, 1, rot=(math.pi / 2, 0, 0))  # front bell
    add_cyl(bm, (0, 0.055, 0.122), 0.022, 0.028, 0.055, 12, 1, rot=(math.pi / 2, 0, 0))  # rear ocular
    add_cyl(bm, (0, 0.083, 0.122), 0.024, 0.024, 0.006, 12, 3, rot=(math.pi / 2, 0, 0))  # glowing cyan lens
    add_cyl(bm, (0, -0.08, 0.150), 0.012, 0.012, 0.018, 8, 1)  # elevation turret
    add_cyl(bm, (0.028, -0.08, 0.122), 0.012, 0.012, 0.018, 8, 1, rot=(0, math.pi / 2, 0))  # windage turret


def make_compact_smg(bm):
    # MP7 / MAC-Tactical style: 0:PolyBlack, 1:Gunmetal, 2:DarkSteel, 3:SightRed
    add_box(bm, (0, -0.08, 0.032), (0.052, 0.30, 0.078), 0, bevel=0.004)
    add_box(bm, (0, -0.08, 0.058), (0.048, 0.28, 0.032), 1, bevel=0.003)
    add_trigger_group(bm, -0.03, 0.002, 2, 0)
    # Extended stick magazine inside grip
    add_box(bm, (0, -0.005, -0.135), (0.028, 0.038, 0.14), 2, rot=(0.28, 0, 0), bevel=0.002)
    # Folding vertical foregrip
    add_tapered(bm, (0, -0.19, -0.035), (0.028, 0.032), (0.032, 0.038), 0.085, 0, bevel=0.003)
    # Collapsible dual-rod wire stock + buttpad
    for sx in (-0.022, 0.022):
        add_cyl(bm, (sx, 0.14, 0.042), 0.005, 0.005, 0.16, 6, 2, rot=(math.pi / 2, 0, 0))
    add_box(bm, (0, 0.22, 0.025), (0.044, 0.022, 0.095), 0, bevel=0.003)
    # Threaded barrel + flash hider + top rail + reflex red-dot sight
    add_cyl(bm, (0, -0.27, 0.035), 0.014, 0.014, 0.09, 10, 2, rot=(math.pi / 2, 0, 0))
    add_picatinny_rail(bm, 0.04, -0.21, 0.078, 0.030, 2)
    add_box(bm, (0, -0.06, 0.098), (0.036, 0.065, 0.028), 1, bevel=0.002)
    add_box(bm, (0, -0.06, 0.118), (0.032, 0.006, 0.024), 3)


def make_rapid_smg(bm):
    # Kriss Vector / UMP style: 0:PolyBlack, 1:Gunmetal, 2:DarkSteel, 3:SightGreen
    add_box(bm, (0, -0.06, 0.035), (0.054, 0.28, 0.076), 0, bevel=0.004)
    # Signature Vector angled magwell block in front of trigger!
    add_tapered(bm, (0, -0.15, -0.025), (0.046, 0.068), (0.052, 0.085), 0.115, 1, rot=(-0.22, 0, 0), bevel=0.004)
    add_box(bm, (0, -0.175, -0.125), (0.030, 0.042, 0.16), 2, rot=(-0.24, 0, 0), bevel=0.002)
    add_trigger_group(bm, 0.02, 0.005, 2, 0)
    # Skeleton folding stock
    add_box(bm, (0, 0.18, 0.048), (0.036, 0.20, 0.024), 1, bevel=0.003)
    add_box(bm, (0, 0.19, 0.008), (0.032, 0.18, 0.018), 1, rot=(0.18, 0, 0), bevel=0.002)
    add_box(bm, (0, 0.28, 0.022), (0.042, 0.024, 0.105), 0, bevel=0.003)
    # Shrouded compensator barrel + EOTech holo sight
    add_box(bm, (0, -0.26, 0.032), (0.042, 0.11, 0.048), 2, bevel=0.003)
    add_picatinny_rail(bm, 0.06, -0.20, 0.078, 0.032, 2)
    add_box(bm, (0, -0.06, 0.102), (0.040, 0.078, 0.036), 1, bevel=0.003)
    add_box(bm, (0, -0.06, 0.106), (0.026, 0.006, 0.022), 3)


def make_carbine_m4(bm):
    # Tactical M4A1 SOPMOD: 0:PolyBlack, 1:Gunmetal, 2:DarkSteel, 3:TanFDE, 4:SightRed
    # Collapsible crane stock (FDE accent!)
    add_cyl(bm, (0, 0.18, 0.035), 0.018, 0.018, 0.22, 10, 2, rot=(math.pi / 2, 0, 0))
    add_tapered(bm, (0, 0.22, 0.012), (0.044, 0.14), (0.052, 0.16), 0.115, 3, bevel=0.004)
    add_box(bm, (0, 0.295, 0.012), (0.046, 0.018, 0.12), 0, bevel=0.002)
    # Upper & lower receivers + trigger + FDE grip + curved STANAG mag
    add_box(bm, (0, -0.04, 0.025), (0.054, 0.22, 0.078), 1, bevel=0.004)
    add_trigger_group(bm, 0.02, 0.0, 2, 3)
    add_box(bm, (0, -0.095, -0.065), (0.034, 0.068, 0.125), 2, rot=(-0.14, 0, 0), bevel=0.003)
    add_box(bm, (0, -0.115, -0.135), (0.034, 0.066, 0.055), 3, rot=(-0.28, 0, 0), bevel=0.003)
    # Quad-rail ventilated handguard + vertical foregrip + barrel + birdcage flash hider
    add_box(bm, (0, -0.26, 0.035), (0.050, 0.22, 0.056), 0, bevel=0.004)
    add_picatinny_rail(bm, 0.05, -0.36, 0.068, 0.032, 2)
    add_cyl(bm, (0, -0.27, -0.035), 0.015, 0.016, 0.085, 8, 3)  # stubby foregrip
    add_cyl(bm, (0, -0.43, 0.035), 0.013, 0.013, 0.14, 10, 2, rot=(math.pi / 2, 0, 0))
    add_cyl(bm, (0, -0.51, 0.035), 0.016, 0.016, 0.042, 8, 1, rot=(math.pi / 2, 0, 0))
    # Red-dot Aimpoint optic + flip-up front sight
    add_cyl(bm, (0, -0.06, 0.102), 0.021, 0.021, 0.085, 10, 1, rot=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.06, 0.082), (0.030, 0.045, 0.024), 2)
    add_cyl(bm, (0, -0.016, 0.102), 0.016, 0.016, 0.004, 8, 4, rot=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.35, 0.088), (0.018, 0.022, 0.034), 2, bevel=0.001)


def make_beretta_m16(bm):
    # AR70/90 Beretta / M16A4 Auto Heavy Rifle: 0:DarkSteel, 1:PolyBlack, 2:Gunmetal, 3:SightGreen
    # Full solid A2 rifle stock
    add_tapered(bm, (0, 0.21, 0.008), (0.044, 0.125), (0.046, 0.075), 0.26, 1, rot=(math.pi / 2, 0, 0), bevel=0.005)
    add_box(bm, (0, 0.342, 0.008), (0.046, 0.018, 0.128), 0, bevel=0.002)
    # Receiver + iconic sculpted carry handle + rear aperture sight
    add_box(bm, (0, -0.04, 0.028), (0.056, 0.24, 0.082), 2, bevel=0.004)
    add_box(bm, (0, 0.02, 0.088), (0.028, 0.035, 0.042), 0, bevel=0.002)  # rear carry pillar
    add_box(bm, (0, -0.11, 0.088), (0.028, 0.035, 0.042), 0, bevel=0.002)  # front carry pillar
    add_box(bm, (0, -0.045, 0.110), (0.030, 0.175, 0.020), 0, bevel=0.003)  # carry handle bar
    add_box(bm, (0, 0.032, 0.122), (0.016, 0.012, 0.014), 3)  # glowing tritium rear dot
    add_trigger_group(bm, 0.03, 0.0, 0, 1)
    # 30-round steel STANAG magazine
    add_box(bm, (0, -0.10, -0.075), (0.034, 0.068, 0.15), 0, rot=(-0.15, 0, 0), bevel=0.003)
    # Long ribbed rifle handguard + A-frame front sight tower + barrel + compensator
    add_tapered(bm, (0, -0.29, 0.032), (0.052, 0.058), (0.044, 0.050), 0.26, 1, rot=(math.pi / 2, 0, 0), bevel=0.005)
    add_tapered(bm, (0, -0.44, 0.075), (0.016, 0.045), (0.012, 0.022), 0.072, 0, bevel=0.001)  # A-frame sight
    add_cyl(bm, (0, -0.49, 0.035), 0.013, 0.013, 0.18, 10, 0, rot=(math.pi / 2, 0, 0))
    add_cyl(bm, (0, -0.59, 0.035), 0.017, 0.017, 0.048, 8, 2, rot=(math.pi / 2, 0, 0))


def make_lever_shotgun(bm):
    # Terminator Winchester 1887 Incendiary Lever-Action Shotgun:
    # 0:Gunmetal, 1:Walnut, 2:DarkSteel, 3:Silver, 4:IncendiaryRed, 5:GoldBrass
    # Sawed-off curved walnut pistol-stock
    add_tapered(bm, (0, 0.14, -0.028), (0.044, 0.075), (0.042, 0.058), 0.22, 1, rot=(1.22, 0, 0), bevel=0.006)
    # Rounded steel action receiver + hammer + enlarged Terminator spin-loop lever!
    add_box(bm, (0, -0.04, 0.024), (0.052, 0.18, 0.082), 0, bevel=0.006)
    add_box(bm, (0, 0.05, 0.068), (0.014, 0.025, 0.024), 3, rot=(-0.4, 0, 0))  # hammer
    # Side-saddle rack holding 4 Dragon's Breath incendiary 12-gauge shells (crimson hull + brass base)!
    add_box(bm, (0.029, -0.04, 0.026), (0.008, 0.125, 0.046), 2, bevel=0.002)
    for sy in (-0.085, -0.055, -0.025, 0.005):
        add_cyl(bm, (0.036, sy, 0.032), 0.0085, 0.0085, 0.044, 8, 4)
        add_cyl(bm, (0.036, sy, 0.006), 0.0092, 0.0092, 0.014, 8, 5)
    # Large oval lever loop under grip
    add_box(bm, (0, 0.015, -0.042), (0.016, 0.115, 0.012), 3, rot=(0.20, 0, 0), bevel=0.002)
    add_box(bm, (0, 0.015, -0.078), (0.016, 0.115, 0.012), 3, rot=(0.20, 0, 0), bevel=0.002)
    add_box(bm, (0, -0.040, -0.058), (0.016, 0.012, 0.042), 3, bevel=0.002)
    add_box(bm, (0, 0.070, -0.048), (0.016, 0.012, 0.042), 3, bevel=0.002)
    # Over-under heavy shotgun barrel + perforated heat-shield + mag tube + walnut forend + barrel band + fiery front sight!
    add_cyl(bm, (0, -0.32, 0.048), 0.019, 0.018, 0.39, 12, 2, rot=(math.pi / 2, 0, 0))
    add_cyl(bm, (0, -0.25, 0.054), 0.022, 0.022, 0.22, 10, 0, rot=(math.pi / 2, 0, 0))
    add_cyl(bm, (0, -0.30, 0.014), 0.016, 0.016, 0.34, 10, 0, rot=(math.pi / 2, 0, 0))
    add_tapered(bm, (0, -0.25, 0.006), (0.048, 0.046), (0.044, 0.042), 0.20, 1, rot=(math.pi / 2, 0, 0), bevel=0.005)
    add_box(bm, (0, -0.38, 0.031), (0.042, 0.020, 0.068), 3, bevel=0.002)  # silver barrel clamp
    add_box(bm, (0, -0.495, 0.070), (0.008, 0.016, 0.012), 4)              # glowing incendiary front bead sight


def make_bazooka(bm):
    # RPG-7 / Sha Royal Launcher: 0:OliveDrab, 1:Walnut, 2:DarkSteel, 3:Gold
    add_cyl(bm, (0, 0.06, 0.048), 0.048, 0.048, 0.86, 12, 0, rot=(math.pi / 2, 0, 0))
    # Wooden middle heat shield!
    add_cyl(bm, (0, 0.14, 0.048), 0.058, 0.058, 0.28, 12, 1, rot=(math.pi / 2, 0, 0))
    # Flared rear exhaust venturi cone
    add_cyl(bm, (0, 0.52, 0.048), 0.078, 0.048, 0.11, 12, 2, rot=(math.pi / 2, 0, 0))
    # Front blast collar + dual pistol grips + iron sight ladder
    add_cyl(bm, (0, -0.36, 0.048), 0.058, 0.052, 0.05, 12, 2, rot=(math.pi / 2, 0, 0))
    add_trigger_group(bm, -0.14, 0.01, 2, 1)
    add_tapered(bm, (0, 0.06, -0.045), (0.032, 0.045), (0.036, 0.05), 0.095, 1, rot=(0.18, 0, 0), bevel=0.003)
    add_box(bm, (-0.045, -0.18, 0.105), (0.012, 0.045, 0.055), 2, bevel=0.001)  # optical/ladder sight
    # Iconic bulbous PG-7V Warhead protruding from front!
    add_cyl(bm, (0, -0.44, 0.048), 0.032, 0.082, 0.14, 10, 0, rot=(math.pi / 2, 0, 0))
    add_cyl(bm, (0, -0.56, 0.048), 0.082, 0.016, 0.14, 10, 3, rot=(math.pi / 2, 0, 0))  # golden warhead cone!


def _build_handgun_frame(bm, slide_len, slide_h, frame_mat, slide_mat, grip_mat, sight_mat):
    add_trigger_group(bm, 0.025, 0.005, frame_mat, grip_mat)
    # Dust cover / lower rail frame
    add_box(bm, (0, -slide_len * 0.36, 0.008), (0.034, slide_len * 0.85, 0.022), frame_mat, bevel=0.002)
    # Beveled upper slide + ejection port + glowing 3-dot sights
    add_box(bm, (0, -slide_len * 0.38, 0.034), (0.036, slide_len, slide_h), slide_mat, bevel=0.004)
    add_box(bm, (0.015, -0.045, 0.042), (0.010, 0.048, 0.018), frame_mat)  # ejection port
    # Rear & Front glowing sights
    add_box(bm, (-0.009, 0.042, 0.036 + slide_h * 0.5), (0.006, 0.012, 0.009), sight_mat)
    add_box(bm, (0.009, 0.042, 0.036 + slide_h * 0.5), (0.006, 0.012, 0.009), sight_mat)
    add_box(bm, (0.0, -slide_len * 0.84, 0.036 + slide_h * 0.5), (0.006, 0.014, 0.010), sight_mat)


def make_revolver(bm):
    # .357 Python Heavy Revolver: 0:Silver, 1:Walnut, 2:DarkSteel, 3:SightRed
    add_trigger_group(bm, 0.035, 0.0, 2, 1)
    add_box(bm, (0, -0.035, 0.026), (0.036, 0.135, 0.058), 0, bevel=0.003)
    # 6-shot fluted cylinder
    add_cyl(bm, (0, -0.045, 0.028), 0.028, 0.028, 0.068, 8, 2, rot=(math.pi / 2, 0, 0))
    # Ventilated rib heavy barrel + ejector rod housing + red ramp front sight
    add_box(bm, (0, -0.185, 0.038), (0.026, 0.19, 0.040), 0, bevel=0.003)
    add_cyl(bm, (0, -0.185, 0.036), 0.012, 0.012, 0.20, 10, 2, rot=(math.pi / 2, 0, 0))
    add_box(bm, (0, -0.268, 0.062), (0.006, 0.018, 0.012), 3)
    add_box(bm, (0, 0.035, 0.058), (0.010, 0.022, 0.022), 2, rot=(-0.45, 0, 0))  # hammer spur


def make_burst_pistol(bm):
    # Beretta 93R Raffica Burst Pistol: 0:Gunmetal, 1:PolyBlack, 2:DarkSteel, 3:SightGreen
    _build_handgun_frame(bm, 0.22, 0.036, 2, 0, 1, 3)
    # Extended mag + front foldingraffica foregrip + ported compensator!
    add_box(bm, (0, 0.048, -0.125), (0.026, 0.036, 0.09), 2, rot=(0.30, 0, 0), bevel=0.002)
    add_box(bm, (0, -0.135, -0.032), (0.020, 0.024, 0.072), 1, rot=(-0.28, 0, 0), bevel=0.002)
    add_cyl(bm, (0, -0.225, 0.032), 0.013, 0.013, 0.055, 8, 2, rot=(math.pi / 2, 0, 0))


def make_heavy_pistol_45(bm):
    # M1911 Custom .45 Tactical: 0:Gunmetal, 1:Walnut, 2:Silver, 3:SightGreen
    _build_handgun_frame(bm, 0.215, 0.038, 2, 0, 1, 3)
    add_cyl(bm, (0, -0.195, 0.034), 0.011, 0.011, 0.03, 10, 2, rot=(math.pi / 2, 0, 0))


def make_annihilator_50(bm):
    # BO3 Annihilator Hand Cannon (.50 Cal Gold/DarkSteel): 0:Gold, 1:DarkSteel, 2:Silver, 3:SightRed
    add_trigger_group(bm, 0.04, -0.005, 1, 1)
    add_box(bm, (0, -0.05, 0.030), (0.046, 0.165, 0.072), 0, bevel=0.004)
    add_cyl(bm, (0, -0.055, 0.034), 0.035, 0.035, 0.085, 8, 1, rot=(math.pi / 2, 0, 0))
    # Massive ventilated triangular Desert-Eagle/Raging-Bull barrel!
    add_tapered(bm, (0, -0.255, 0.042), (0.042, 0.058), (0.034, 0.050), 0.26, 0, rot=(math.pi / 2, 0, 0), bevel=0.004)
    for py in (-0.18, -0.23, -0.28, -0.33):
        add_box(bm, (0, py, 0.052), (0.045, 0.016, 0.016), 1)  # barrel cooling vents
    add_box(bm, (0, -0.24, 0.072), (0.022, 0.23, 0.012), 2, bevel=0.001)
    add_box(bm, (0, -0.365, 0.080), (0.008, 0.018, 0.012), 3)


def make_silenced_pistol(bm):
    # USP-S Tactical Silenced: 0:DarkSteel, 1:PolyBlack, 2:Gunmetal, 3:SightGreen
    _build_handgun_frame(bm, 0.195, 0.036, 1, 2, 1, 3)
    # Osprey / cylindrical tactical suppressor!
    add_cyl(bm, (0, -0.265, 0.034), 0.021, 0.021, 0.185, 10, 0, rot=(math.pi / 2, 0, 0))


def make_dagger(bm):
    # Tactical Combat Knife: 0:Silver, 1:PolyBlack, 2:DarkSteel
    add_cyl(bm, (0, 0, -0.045), 0.018, 0.019, 0.125, 8, 1)
    add_box(bm, (0, 0, -0.112), (0.026, 0.032, 0.018), 2, bevel=0.002)  # pommel
    add_box(bm, (0, 0, 0.025), (0.075, 0.022, 0.016), 2, bevel=0.002)   # crossguard
    add_tapered(bm, (0, 0, 0.125), (0.010, 0.038), (0.008, 0.032), 0.18, 0, bevel=0.001)
    add_tapered(bm, (0, 0, 0.245), (0.008, 0.032), (0.002, 0.004), 0.065, 0)


def make_scimitar(bm):
    # Ornate Arabian Scimitar (matching k4txst...jpg!): 0:Silver, 1:Gold, 2:Walnut
    add_cyl(bm, (0, 0, -0.055), 0.018, 0.020, 0.14, 8, 2)
    add_cyl(bm, (0, 0, -0.13), 0.026, 0.016, 0.028, 8, 1)  # gold pommel
    add_box(bm, (0, 0, 0.022), (0.024, 0.125, 0.022), 1, bevel=0.003)  # gold crossguard
    # Sweeping wider curved scimitar blade!
    segs = [
        ((0, 0.00, 0.105), (0.010, 0.044), (0.010, 0.052), 0.15, 0.06),
        ((0, -0.018, 0.245), (0.010, 0.052), (0.010, 0.064), 0.15, 0.22),
        ((0, -0.062, 0.375), (0.010, 0.064), (0.008, 0.055), 0.15, 0.44),
        ((0, -0.132, 0.485), (0.008, 0.055), (0.002, 0.008), 0.13, 0.72),
    ]
    for pos, bxy, txy, h, rx in segs:
        add_tapered(bm, pos, bxy, txy, h, 0, rot=(rx, 0, 0), bevel=0.001)


def make_rainbow_bong(bm):
    # Exact faceted rainbow beaker bong from Twins Towers concept (kpsvt3...jpg)!
    # 0:DarkBase, 1:Red, 2:Orange, 3:Yellow, 4:Green, 5:CyanBlue, 6:Purple, 7:SilverBowl
    add_cyl(bm, (0, 0, -0.065), 0.078, 0.075, 0.022, 8, 0)         # black rubber base ring
    add_cyl(bm, (0, 0, -0.028), 0.076, 0.088, 0.052, 8, 1)         # Red lower beaker
    add_cyl(bm, (0, 0, 0.024), 0.088, 0.052, 0.055, 8, 2)          # Orange upper beaker
    add_cyl(bm, (0, 0, 0.078), 0.044, 0.040, 0.055, 8, 3)          # Yellow lower neck
    add_cyl(bm, (0, 0, 0.133), 0.040, 0.040, 0.055, 8, 4)          # Green mid neck
    add_cyl(bm, (0, 0, 0.188), 0.040, 0.042, 0.055, 8, 5)          # Blue upper neck
    add_cyl(bm, (0, 0, 0.232), 0.048, 0.048, 0.032, 8, 6)          # Purple mouthpiece rim
    # Angled glass stem + metallic bowl on front-side!
    add_cyl(bm, (0, -0.068, 0.045), 0.014, 0.014, 0.075, 8, 4, rot=(0.78, 0, 0))
    add_cyl(bm, (0, -0.098, 0.075), 0.014, 0.026, 0.032, 8, 7, rot=(0.78, 0, 0))


def make_brass_knuckles(bm):
    # Heavy Spiked Biker Knuckles: 0:Gold, 1:DarkSteel
    add_box(bm, (0, 0, -0.015), (0.115, 0.022, 0.032), 0, bevel=0.004)  # palm grip bar
    for ox in (-0.040, -0.013, 0.013, 0.040):
        add_cyl(bm, (ox, 0, 0.022), 0.016, 0.016, 0.022, 8, 0, rot=(math.pi / 2, 0, 0))
        add_cyl(bm, (ox, 0, 0.048), 0.009, 0.001, 0.024, 6, 1)  # steel pyramid spike


def make_taser_knife(bm):
    # Tactical Stun Taser + Glow Prongs: 0:NeonLime, 1:PolyBlack, 2:Silver, 3:OpticCyan
    add_tapered(bm, (0, 0, -0.01), (0.036, 0.048), (0.042, 0.056), 0.145, 0, bevel=0.004)
    add_box(bm, (0, 0, 0.078), (0.046, 0.060, 0.048), 1, bevel=0.004)
    for sx in (-0.014, 0.014):
        add_box(bm, (sx, 0, 0.128), (0.008, 0.014, 0.055), 2, bevel=0.001)
    add_box(bm, (0, 0, 0.148), (0.024, 0.006, 0.008), 3)  # glowing electric arc!


def make_riot_baton(bm):
    # Heavy PR-24 Police Tonfa Baton: 0:PolyBlack, 1:DarkSteel, 2:Silver
    add_cyl(bm, (0, 0, -0.06), 0.021, 0.021, 0.14, 10, 1)  # ribbed main grip
    add_cyl(bm, (0, 0, 0.18), 0.020, 0.019, 0.36, 10, 0)   # long baton shaft
    add_cyl(bm, (0, 0, 0.365), 0.023, 0.020, 0.025, 10, 2) # steel strike tip
    add_cyl(bm, (0, -0.065, 0.025), 0.017, 0.017, 0.125, 10, 1, rot=(math.pi / 2, 0, 0))  # side tonfa handle


def make_flying_carpet(bm):
    # Ornate Persian Flying Carpet matching k4txst...jpg!
    # 0:RoyalBlue, 1:Gold, 2:Crimson, 3:Cream, 4:NavyDark
    add_box(bm, (0, 0, 0.0), (1.16, 1.68, 0.028), 4, bevel=0.004)
    add_box(bm, (0, 0, 0.005), (1.06, 1.56, 0.026), 1, bevel=0.002)
    add_box(bm, (0, 0, 0.009), (0.94, 1.44, 0.025), 2, bevel=0.002)
    add_box(bm, (0, 0, 0.013), (0.78, 1.26, 0.024), 0, bevel=0.002)
    # Central ornate diamond medallion + corner medallions
    add_box(bm, (0, 0, 0.018), (0.42, 0.62, 0.022), 1, rot=(0, 0, math.pi / 4))
    add_box(bm, (0, 0, 0.021), (0.28, 0.42, 0.022), 2, rot=(0, 0, math.pi / 4))
    for cx in (-0.30, 0.30):
        for cy in (-0.50, 0.50):
            add_box(bm, (cx, cy, 0.017), (0.14, 0.14, 0.022), 1, rot=(0, 0, math.pi / 4))
    # Golden tassels along front and rear edges
    for i in range(13):
        tx = -0.54 + i * 0.09
        add_box(bm, (tx, -0.90, 0.0), (0.024, 0.13, 0.012), 3, bevel=0.002)
        add_box(bm, (tx, 0.90, 0.0), (0.024, 0.13, 0.012), 3, bevel=0.002)


def make_cat_pet(bm):
    # Cute blocky Tuxedo Black & White Cat matching hve5ne...jpg!
    # 0:White, 1:Black, 2:Pink, 3:DarkEye
    add_box(bm, (0, 0, 0.175), (0.19, 0.35, 0.165), 0, bevel=0.012)      # white chest/belly
    add_box(bm, (0, 0.03, 0.215), (0.196, 0.27, 0.105), 1, bevel=0.010)  # black back saddle
    # Head: black upper cap + white muzzle + white blaze between eyes!
    add_box(bm, (0, -0.185, 0.295), (0.19, 0.17, 0.16), 0, bevel=0.012)
    add_box(bm, (0, -0.175, 0.345), (0.196, 0.175, 0.085), 1, bevel=0.010)
    add_box(bm, (0, -0.264, 0.335), (0.038, 0.018, 0.065), 0)            # white nose blaze
    add_box(bm, (0, -0.276, 0.295), (0.042, 0.024, 0.028), 2, bevel=0.003)  # pink nose
    add_box(bm, (-0.052, -0.272, 0.325), (0.024, 0.014, 0.028), 3)       # eye L
    add_box(bm, (0.052, -0.272, 0.325), (0.024, 0.014, 0.028), 3)        # eye R
    # Pointy black ears with pink inner triangles
    for sx in (-0.062, 0.062):
        add_tapered(bm, (sx, -0.17, 0.415), (0.055, 0.045), (0.012, 0.015), 0.075, 1, bevel=0.003)
        add_tapered(bm, (sx, -0.192, 0.410), (0.028, 0.012), (0.006, 0.006), 0.048, 2)
    # 4 legs with white socks
    for lx in (-0.062, 0.062):
        for ly in (-0.115, 0.115):
            add_box(bm, (lx, ly, 0.065), (0.056, 0.058, 0.13), 0, bevel=0.006)
    # Upright tail with white tip
    add_box(bm, (0, 0.195, 0.305), (0.044, 0.044, 0.18), 1, rot=(-0.22, 0, 0), bevel=0.005)
    add_box(bm, (0, 0.222, 0.415), (0.046, 0.046, 0.065), 0, rot=(-0.22, 0, 0), bevel=0.005)


def make_smartphone(bm):
    # Sleek Dark Space-Grey Smartphone matching hve5ne...jpg!
    # 0:DarkSteel, 1:Silver, 2:OpticCyan
    add_box(bm, (0, 0, 0), (0.086, 0.014, 0.168), 0, bevel=0.004)
    add_box(bm, (0, 0.007, 0), (0.078, 0.003, 0.154), 2)                # glowing screen side
    add_cyl(bm, (-0.024, -0.008, 0.062), 0.009, 0.009, 0.005, 8, 1, rot=(math.pi / 2, 0, 0))  # camera lens
    add_cyl(bm, (0, -0.008, 0.005), 0.014, 0.014, 0.003, 8, 1, rot=(math.pi / 2, 0, 0))       # back emblem


def main():
    RED = ("RbRed", (0.90, 0.14, 0.16, 1.0), 0.25, 0.1)
    ORANGE = ("RbOrange", (0.96, 0.46, 0.08, 1.0), 0.25, 0.1)
    YELLOW = ("RbYellow", (0.96, 0.88, 0.10, 1.0), 0.25, 0.1)
    GREEN = ("RbGreen", (0.16, 0.82, 0.24, 1.0), 0.25, 0.1)
    BLUE = ("RbBlue", (0.16, 0.56, 0.96, 1.0), 0.25, 0.1)
    PURPLE = ("RbPurple", (0.66, 0.20, 0.90, 1.0), 0.25, 0.1)

    R_BLUE = ("CarpetBlue", (0.14, 0.27, 0.54, 1.0), 0.82, 0.0)
    CRIMSON = ("CarpetCrimson", (0.64, 0.14, 0.16, 1.0), 0.82, 0.0)
    CREAM = ("CarpetCream", (0.90, 0.85, 0.72, 1.0), 0.82, 0.0)
    NAVY = ("CarpetNavy", (0.09, 0.15, 0.30, 1.0), 0.85, 0.0)

    CAT_W = ("CatWhite", (0.94, 0.94, 0.96, 1.0), 0.72, 0.0)
    CAT_B = ("CatBlack", (0.11, 0.11, 0.13, 1.0), 0.72, 0.0)
    CAT_P = ("CatPink", (0.94, 0.56, 0.62, 1.0), 0.62, 0.0)

    build_and_export("sniper_hunter.glb", [OLIVE_DRAB, DARK_STEEL, GUNMETAL, OPTIC_CYAN, SILVER], make_sniper_hunter)
    build_and_export("compact_smg.glb", [POLY_BLACK, GUNMETAL, DARK_STEEL, SIGHT_RED], make_compact_smg)
    build_and_export("rapid_smg.glb", [POLY_BLACK, GUNMETAL, DARK_STEEL, SIGHT_GREEN], make_rapid_smg)
    build_and_export("carbine_m4.glb", [POLY_BLACK, GUNMETAL, DARK_STEEL, TAN_FDE, SIGHT_RED], make_carbine_m4)
    build_and_export("beretta_m16.glb", [DARK_STEEL, POLY_BLACK, GUNMETAL, SIGHT_GREEN], make_beretta_m16)
    build_and_export("lever_shotgun.glb", [GUNMETAL, WALNUT, DARK_STEEL, SILVER, SIGHT_RED, GOLD], make_lever_shotgun)
    build_and_export("bazooka.glb", [OLIVE_DRAB, WALNUT, DARK_STEEL, GOLD], make_bazooka)
    build_and_export("revolver.glb", [SILVER, WALNUT, DARK_STEEL, SIGHT_RED], make_revolver)
    build_and_export("burst_pistol.glb", [GUNMETAL, POLY_BLACK, DARK_STEEL, SIGHT_GREEN], make_burst_pistol)
    build_and_export("heavy_pistol_45.glb", [GUNMETAL, WALNUT, SILVER, SIGHT_GREEN], make_heavy_pistol_45)
    build_and_export("annihilator_50.glb", [GOLD, DARK_STEEL, SILVER, SIGHT_RED], make_annihilator_50)
    build_and_export("silenced_pistol.glb", [DARK_STEEL, POLY_BLACK, GUNMETAL, SIGHT_GREEN], make_silenced_pistol)
    build_and_export("dagger.glb", [SILVER, POLY_BLACK, DARK_STEEL], make_dagger)
    build_and_export("scimitar.glb", [SILVER, GOLD, WALNUT], make_scimitar)
    build_and_export("rainbow_bong.glb", [POLY_BLACK, RED, ORANGE, YELLOW, GREEN, BLUE, PURPLE, SILVER], make_rainbow_bong)
    build_and_export("brass_knuckles.glb", [GOLD, DARK_STEEL], make_brass_knuckles)
    build_and_export("taser_knife.glb", [NEON_LIME, POLY_BLACK, SILVER, OPTIC_CYAN], make_taser_knife)
    build_and_export("riot_baton.glb", [POLY_BLACK, DARK_STEEL, SILVER], make_riot_baton)
    build_and_export("flying_carpet.glb", [R_BLUE, GOLD, CRIMSON, CREAM, NAVY], make_flying_carpet)
    build_and_export("cat_pet.glb", [CAT_W, CAT_B, CAT_P, POLY_BLACK], make_cat_pet)
    build_and_export("smartphone.glb", [DARK_STEEL, SILVER, OPTIC_CYAN], make_smartphone)


if __name__ == "__main__":
    main()
