#!/usr/bin/env python3
"""
Sculpted stylized low-poly character generator for FAMILY WAR (v2).
Uses continuous 8-sided chamfered-quad lofted topology (matching Synty / concept art geometry),
accurate sRGB-to-Linear material conversion, bevel material preservation, and smooth joint weights.

Run via: blender --background --python tools/generate_characters.py
"""
import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

OUT_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/characters"
os.makedirs(OUT_DIR, exist_ok=True)

BONE_NAMES = [
    "Hips", "Chest", "Head",
    "UpperArm_L", "Forearm_L",
    "UpperArm_R", "Forearm_R", "Hand_R",
    "Thigh_L", "Shin_L",
    "Thigh_R", "Shin_R",
]


def _srgb_ch(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def srgb(rgba: tuple) -> tuple:
    return (_srgb_ch(rgba[0]), _srgb_ch(rgba[1]), _srgb_ch(rgba[2]), rgba[3] if len(rgba) > 3 else 1.0)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, rgba: tuple, roughness: float = 0.72, metallic: float = 0.02, emission: tuple = None, emission_strength: float = 2.5):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = srgb(rgba)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = srgb(emission)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def _assign_weights(vweights: dict, verts: list, wdict: dict):
    for v in verts:
        vweights[v] = dict(wdict)


def _xf_and_bevel(bm, vweights: dict, verts: list, wdict: dict, center, rot_euler, mat_idx: int, bevel: float = 0.0):
    mat_rot = Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    mat_trans = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=mat_trans @ mat_rot, verts=verts)
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
        f.smooth = False
    all_verts = set(verts)
    if bevel > 0.0:
        edges = list({e for f in faces for e in f.edges})
        res = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect='EDGES')
        for f in res.get("faces", []):
            if f.is_valid:
                f.material_index = mat_idx
                f.smooth = False
        all_verts = {v for v in (all_verts | set(res.get("verts", []))) if v.is_valid}
        for v in all_verts:
            for lf in v.link_faces:
                lf.material_index = mat_idx
                lf.smooth = False
    valid_verts = [v for v in all_verts if v.is_valid]
    _assign_weights(vweights, valid_verts, wdict)
    return valid_verts


def add_box(bm, vw, bone_or_w, center, size, mat_idx, rot=(0.0, 0.0, 0.0), bevel=0.008):
    wdict = {bone_or_w: 1.0} if isinstance(bone_or_w, str) else bone_or_w
    ret = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((size[0], size[1], size[2], 1.0)), verts=ret["verts"])
    return _xf_and_bevel(bm, vw, ret["verts"], wdict, center, rot, mat_idx, bevel)


def add_cyl(bm, vw, bone_or_w, center, r_bot, r_top, height, segs, mat_idx, rot=(0.0, 0.0, 0.0)):
    wdict = {bone_or_w: 1.0} if isinstance(bone_or_w, str) else bone_or_w
    ret = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r_bot, radius2=r_top, depth=height)
    return _xf_and_bevel(bm, vw, ret["verts"], wdict, center, rot, mat_idx, 0.0)


def add_ico(bm, vw, bone_or_w, center, scale_xyz, subdivs, mat_idx, rot=(0.0, 0.0, 0.0)):
    wdict = {bone_or_w: 1.0} if isinstance(bone_or_w, str) else bone_or_w
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdivs, radius=0.5)
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((scale_xyz[0], scale_xyz[1], scale_xyz[2], 1.0)), verts=ret["verts"])
    return _xf_and_bevel(bm, vw, ret["verts"], wdict, center, rot, mat_idx, 0.0)


def add_lofted_tube(bm, vw, rings, default_mat: int, chamfer: float = 0.68, cap_bottom: bool = True, cap_top: bool = True):
    """
    Builds a seamless 12-sided sculpted low-poly tube across `rings` for richer v3 silhouettes.
    Each entry in `rings` is:
      (cx, cy, cz, width_x, depth_y, weights_dict_or_bone_str[, seg_mat_idx])
    """
    c1 = chamfer * 0.54
    c2 = 0.5 * (1.0 + chamfer)
    profile = [
        (c1, -1.0), (c2, -c2), (1.0, -c1),
        (1.0, c1), (c2, c2), (c1, 1.0),
        (-c1, 1.0), (-c2, c2), (-1.0, c1),
        (-1.0, -c1), (-c2, -c2), (-c1, -1.0),
    ]
    ring_verts = []
    ring_mats = []
    for r in rings:
        cx, cy, cz, wx, dy, w_spec = r[:6]
        rmat = r[6] if len(r) > 6 else default_mat
        wdict = {w_spec: 1.0} if isinstance(w_spec, str) else w_spec
        rx, ry = wx * 0.5, dy * 0.5
        vs = [bm.verts.new((cx + px * rx, cy + py * ry, cz)) for (px, py) in profile]
        _assign_weights(vw, vs, wdict)
        ring_verts.append(vs)
        ring_mats.append(rmat)

    n = len(profile)
    for i in range(len(ring_verts) - 1):
        v0 = ring_verts[i]
        v1 = ring_verts[i + 1]
        m_idx = ring_mats[i]
        for k in range(n):
            kn = (k + 1) % n
            f = bm.faces.new((v0[k], v0[kn], v1[kn], v1[k]))
            f.material_index = m_idx
            f.smooth = False

    if cap_bottom:
        f_bot = bm.faces.new(list(reversed(ring_verts[0])))
        f_bot.material_index = ring_mats[0]
        f_bot.smooth = False
    if cap_top:
        f_top = bm.faces.new(ring_verts[-1])
        f_top.material_index = ring_mats[-1]
        f_top.smooth = False
    return ring_verts


def create_armature(name: str):
    arm_data = bpy.data.armatures.new(name + "_ArmData")
    arm_obj = bpy.data.objects.new(name + "_Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm_data.edit_bones

    def bone(bname, head, tail, parent=None):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent is not None:
            b.parent = parent
        return b

    hips = bone("Hips", (0, 0, 0.85), (0, 0, 0.99))
    chest = bone("Chest", (0, 0, 0.99), (0, 0, 1.38), hips)
    head = bone("Head", (0, 0, 1.38), (0, 0, 1.78), chest)

    uarm_l = bone("UpperArm_L", (-0.25, 0, 1.31), (-0.31, 0.01, 1.07), chest)
    farm_l = bone("Forearm_L", (-0.31, 0.01, 1.07), (-0.33, -0.05, 0.84), uarm_l)

    uarm_r = bone("UpperArm_R", (0.25, 0, 1.31), (0.31, 0.01, 1.07), chest)
    farm_r = bone("Forearm_R", (0.31, 0.01, 1.07), (0.33, -0.05, 0.84), uarm_r)
    hand_r = bone("Hand_R", (0.33, -0.05, 0.84), (0.33, -0.18, 0.84), farm_r)

    thigh_l = bone("Thigh_L", (-0.135, 0, 0.85), (-0.15, -0.02, 0.47), hips)
    shin_l = bone("Shin_L", (-0.15, -0.02, 0.47), (-0.145, 0.01, 0.08), thigh_l)

    thigh_r = bone("Thigh_R", (0.135, 0, 0.85), (0.15, -0.02, 0.47), hips)
    shin_r = bone("Shin_R", (0.15, -0.02, 0.47), (0.145, 0.01, 0.08), thigh_r)

    bpy.ops.object.mode_set(mode='OBJECT')
    return arm_obj


def build_seamless_head(bm, vw, skin_idx, skin_sh_idx, eye_idx, brow_idx, nose_scale=1.0, brow_tilt=0.14, smirk=False, crown_mat=None):
    """Seamless 7-ring sculpted low-poly head with expressive eyes, brow ridge, and jawline."""
    top_m = crown_mat if crown_mat is not None else skin_idx
    # Neck
    add_lofted_tube(bm, vw, [
        (0, 0.01, 1.33, 0.168, 0.158, "Chest", skin_sh_idx),
        (0, 0.005, 1.43, 0.156, 0.146, {"Chest": 0.4, "Head": 0.6}, skin_sh_idx),
    ], skin_sh_idx, chamfer=0.64)

    # Seamless Sculpted Head (Chin -> Jaw -> Cheekbones -> Eye Line -> Brow Ridge -> Forehead -> Crown)
    add_lofted_tube(bm, vw, [
        (0, -0.022, 1.412, 0.188, 0.202, "Head", skin_idx),
        (0, -0.014, 1.462, 0.278, 0.268, "Head", skin_idx),
        (0, -0.006, 1.535, 0.314, 0.294, "Head", skin_idx),
        (0, -0.005, 1.595, 0.310, 0.290, "Head", skin_idx),
        (0, -0.010, 1.648, 0.312, 0.294, "Head", skin_idx),
        (0, 0.000, 1.716, 0.286, 0.268, "Head", top_m),
        (0, 0.005, 1.758, 0.212, 0.202, "Head", top_m),
    ], skin_idx, chamfer=0.68)

    # Signature sculpted nose bridge + tip + nostrils!
    add_lofted_tube(bm, vw, [
        (0, -0.152, 1.510, 0.070 * nose_scale, 0.056 * nose_scale, "Head", skin_sh_idx),
        (0, -0.168, 1.534, 0.064 * nose_scale, 0.070 * nose_scale, "Head", skin_idx),
        (0, -0.152, 1.598, 0.042 * nose_scale, 0.036 * nose_scale, "Head", skin_idx),
    ], skin_idx, chamfer=0.72)

    # Crisp dark vertical eyes + subtle eyelid shade + thick expressive 3D eyebrows
    for side in (-1.0, 1.0):
        add_box(bm, vw, "Head", (side * 0.068, -0.149, 1.578), (0.032, 0.018, 0.046), eye_idx, bevel=0.003)
        add_box(bm, vw, "Head", (side * 0.074, -0.157, 1.626), (0.084, 0.028, 0.025), brow_idx, rot=(0, side * -brow_tilt, side * -0.05), bevel=0.004)
        # Sculpted ears with inner helix recess
        add_box(bm, vw, "Head", (side * 0.161, 0.005, 1.565), (0.036, 0.060, 0.088), skin_idx, bevel=0.008)
        add_box(bm, vw, "Head", (side * 0.175, 0.005, 1.565), (0.012, 0.034, 0.050), skin_sh_idx, bevel=0.002)

    # Mouth crease + subtle chin dimple shade
    add_box(bm, vw, "Head", (0.008 if smirk else 0.0, -0.142, 1.468), (0.084, 0.016, 0.013), skin_sh_idx, rot=(0, 0.08 if smirk else -0.02, 0), bevel=0.002)
    add_box(bm, vw, "Head", (0.0, -0.136, 1.438), (0.046, 0.012, 0.010), skin_sh_idx, bevel=0.002)


def build_hand_mesh(bm, vw, bone_name, side, skin_idx, skin_sh_idx):
    xc = side * 0.335
    add_box(bm, vw, bone_name, (xc, -0.052, 0.825), (0.078, 0.090, 0.088), skin_idx, rot=(0.18, 0, 0), bevel=0.012)
    add_box(bm, vw, bone_name, (xc + side * 0.005, -0.078, 0.772), (0.070, 0.052, 0.052), skin_sh_idx, rot=(0.45, 0, 0), bevel=0.008)
    add_box(bm, vw, bone_name, (xc - side * 0.038, -0.090, 0.818), (0.034, 0.056, 0.036), skin_idx, rot=(0.25, 0, side * 0.35), bevel=0.006)


def build_seamless_arms(bm, vw, sleeve_mat, forearm_mat, skin_idx, skin_sh_idx, cuff_mat=None, short_sleeve=False, puffy=False):
    for side, ubone, fbone, hbone in [
        (-1.0, "UpperArm_L", "Forearm_L", "Forearm_L"),
        (1.0, "UpperArm_R", "Forearm_R", "Hand_R"),
    ]:
        s = side
        if short_sleeve:
            add_lofted_tube(bm, vw, [
                (s * 0.235, 0.00, 1.335, 0.148, 0.158, {"Chest": 0.4, ubone: 0.6}, sleeve_mat),
                (s * 0.275, 0.00, 1.250, 0.160, 0.160, ubone, sleeve_mat),
                (s * 0.292, 0.005, 1.175, 0.164, 0.164, ubone, cuff_mat if cuff_mat is not None else sleeve_mat),
                (s * 0.296, 0.005, 1.152, 0.146, 0.146, ubone, skin_idx),
            ], sleeve_mat, chamfer=0.66)
            add_lofted_tube(bm, vw, [
                (s * 0.292, 0.005, 1.175, 0.134, 0.134, ubone, skin_idx),
                (s * 0.310, 0.010, 1.075, 0.128, 0.128, {ubone: 0.5, fbone: 0.5}, skin_idx),
                (s * 0.322, -0.015, 0.965, 0.124, 0.124, fbone, skin_idx),
                (s * 0.332, -0.042, 0.865, 0.098, 0.100, fbone, skin_idx),
            ], skin_idx, chamfer=0.68)
        else:
            w_mid = 0.180 if puffy else 0.154
            w_low = 0.174 if puffy else 0.140
            cm = cuff_mat if cuff_mat is not None else sleeve_mat
            add_lofted_tube(bm, vw, [
                (s * 0.235, 0.00, 1.335, 0.150, 0.160, {"Chest": 0.35, ubone: 0.65}, sleeve_mat),
                (s * 0.280, 0.005, 1.205, w_mid, w_mid, ubone, sleeve_mat),
                (s * 0.310, 0.010, 1.075, w_mid * 0.96, w_mid * 0.96, {ubone: 0.5, fbone: 0.5}, forearm_mat),
                (s * 0.325, -0.020, 0.955, w_low, w_low, fbone, forearm_mat),
                (s * 0.333, -0.040, 0.895, 0.118, 0.118, fbone, cm),
                (s * 0.335, -0.045, 0.862, 0.106, 0.106, fbone, cm),
            ], sleeve_mat, chamfer=0.66)
        build_hand_mesh(bm, vw, hbone, side, skin_idx, skin_sh_idx)


def build_seamless_pants_and_shoes(bm, vw, pants_mat, shoe_mat, sole_mat, lace_mat, cuff_mat=None, toe_cap_mat=None, high_top=False, harem=False):
    add_lofted_tube(bm, vw, [
        (0, 0.00, 0.785, 0.398, 0.248, {"Hips": 0.7, "Thigh_L": 0.15, "Thigh_R": 0.15}, pants_mat),
        (0, 0.00, 0.895, 0.418, 0.260, "Hips", pants_mat),
    ], pants_mat, chamfer=0.66)

    for side, tbone, sbone in [(-1.0, "Thigh_L", "Shin_L"), (1.0, "Thigh_R", "Shin_R")]:
        s = side
        w_th = 0.248 if harem else 0.194
        w_kn = 0.258 if harem else 0.188
        w_ank = 0.156 if harem else 0.184
        cm = cuff_mat if cuff_mat is not None else pants_mat
        add_lofted_tube(bm, vw, [
            (s * 0.132, 0.00, 0.835, 0.196, 0.216, {"Hips": 0.4, tbone: 0.6}, pants_mat),
            (s * 0.142, -0.010, 0.665, w_th, w_th * 1.05, tbone, pants_mat),
            (s * 0.150, -0.025, 0.485, w_kn, w_kn * 1.04, {tbone: 0.5, sbone: 0.5}, pants_mat),
            (s * 0.148, -0.005, 0.295, (0.238 if harem else 0.186), (0.248 if harem else 0.196), sbone, pants_mat),
            (s * 0.146, 0.005, 0.165, w_ank * 1.04, w_ank * 1.08, sbone, cm),
            (s * 0.146, 0.005, 0.115, w_ank, w_ank * 1.05, sbone, cm),
        ], pants_mat, chamfer=0.66)

        if harem:
            add_lofted_tube(bm, vw, [
                (s * 0.146, -0.045, 0.018, 0.148, 0.268, sbone, shoe_mat),
                (s * 0.146, -0.035, 0.095, 0.140, 0.238, sbone, shoe_mat),
            ], shoe_mat, chamfer=0.66)
            add_box(bm, vw, sbone, (s * 0.146, -0.185, 0.088), (0.076, 0.076, 0.068), lace_mat, rot=(-0.55, 0, 0), bevel=0.010)
        else:
            build_sculpted_sneaker(bm, vw, sbone, side, shoe_mat, sole_mat, lace_mat, toe_cap_mat, high_top)


def build_sculpted_sneaker(bm, vw, sbone, side, upper_mat, sole_mat, lace_mat, toe_cap_mat=None, high_top=False):
    sx = side * 0.146
    # Layered rubber midsole + outsole tread
    add_lofted_tube(bm, vw, [
        (sx, -0.052, 0.002, 0.172, 0.308, sbone, sole_mat),
        (sx, -0.052, 0.044, 0.166, 0.300, sbone, sole_mat),
    ], sole_mat, chamfer=0.64)
    top_z = 0.148 if high_top else 0.110
    add_lofted_tube(bm, vw, [
        (sx, -0.042, 0.044, 0.158, 0.278, sbone, upper_mat),
        (sx, -0.025, 0.084, 0.150, 0.228, sbone, upper_mat),
        (sx, 0.005, top_z, 0.138, 0.158, sbone, upper_mat),
    ], upper_mat, chamfer=0.66)
    if toe_cap_mat is not None:
        add_box(bm, vw, sbone, (sx, -0.156, 0.064), (0.150, 0.094, 0.050), toe_cap_mat, bevel=0.012)
    # Heel pull-tab + 3 crisp shoelace bars
    add_box(bm, vw, sbone, (sx, 0.084, top_z - 0.015), (0.036, 0.016, 0.032), sole_mat, bevel=0.002)
    for i in range(3):
        add_box(bm, vw, sbone, (sx, -0.068 - i * 0.028, 0.110 - i * 0.012), (0.088, 0.015, 0.012), lace_mat, rot=(-0.38, 0, 0), bevel=0.002)


def create_animations(arm_obj):
    arm_obj.animation_data_create()

    def set_bone_rot(pb_name, frame, rx=0.0, ry=0.0, rz=0.0, loc=None):
        pb = arm_obj.pose.bones[pb_name]
        pb.rotation_mode = 'XYZ'
        pb.rotation_euler = (rx, ry, rz)
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)
        if loc is not None:
            pb.location = loc
            pb.keyframe_insert(data_path="location", frame=frame)

    def make_action(name, frame_fn):
        act = bpy.data.actions.new(name=name)
        arm_obj.animation_data.action = act
        bpy.ops.object.mode_set(mode='POSE')
        for pb in arm_obj.pose.bones:
            pb.rotation_mode = 'XYZ'
            pb.rotation_euler = (0, 0, 0)
            pb.location = (0, 0, 0)
        frame_fn()
        bpy.ops.object.mode_set(mode='OBJECT')
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.action_frame_start = act.frame_range[0]
        strip.action_frame_end = act.frame_range[1]
        arm_obj.animation_data.action = None

    # In Blender Pose Mode on downward bones (head->tail = -Z_world), rx < 0 swings FORWARD (-Y_world),
    # and rx > 0 swings BACKWARD (+Y_world, e.g. knee flexion).
    def anim_idle():
        for f, bob, breath in [(1, 0.0, 0.0), (20, 0.012, 0.022), (40, 0.0, 0.0)]:
            set_bone_rot("Hips", f, 0, 0, 0, (0, 0, bob))
            set_bone_rot("Chest", f, 0.02 + breath, 0, 0)
            set_bone_rot("Head", f, -0.02, 0, 0)
            set_bone_rot("UpperArm_R", f, -0.42, 0, -0.04)
            set_bone_rot("Forearm_R", f, -0.62, 0, 0)
            set_bone_rot("UpperArm_L", f, -0.22, 0, 0.05)
            set_bone_rot("Forearm_L", f, -0.34, 0, 0)
            set_bone_rot("Thigh_L", f, 0, 0, 0)
            set_bone_rot("Thigh_R", f, 0, 0, 0)
            set_bone_rot("Shin_L", f, 0, 0, 0)
            set_bone_rot("Shin_R", f, 0, 0, 0)

    def anim_run():
        frames = [
            (1, 0.0, -0.56, 0.50, 0.24, 0.14, -0.54, 0.26),
            (6, 0.036, 0.0, 0.0, 0.14, 0.50, -0.44, -0.08),
            (11, 0.0, 0.50, -0.56, 0.14, 0.24, -0.34, -0.28),
            (16, 0.036, 0.0, 0.0, 0.50, 0.14, -0.44, 0.12),
            (21, 0.0, -0.56, 0.50, 0.24, 0.14, -0.54, 0.26),
        ]
        for f, hip_z, tl, tr, sl, sr, arm_r, arm_l in frames:
            set_bone_rot("Hips", f, 0.06, 0, 0, (0, 0, hip_z))
            set_bone_rot("Chest", f, 0.08, 0, 0)
            set_bone_rot("Head", f, -0.08, 0, 0)
            set_bone_rot("Thigh_L", f, tl, 0, 0)
            set_bone_rot("Thigh_R", f, tr, 0, 0)
            set_bone_rot("Shin_L", f, sl, 0, 0)
            set_bone_rot("Shin_R", f, sr, 0, 0)
            set_bone_rot("UpperArm_R", f, arm_r, 0, -0.04)
            set_bone_rot("Forearm_R", f, -0.62, 0, 0)
            set_bone_rot("UpperArm_L", f, arm_l, 0, 0.08)
            set_bone_rot("Forearm_L", f, -0.46, 0, 0)

    def anim_jump():
        for f in (1, 15):
            set_bone_rot("Hips", f, -0.05, 0, 0, (0, 0, 0.06))
            set_bone_rot("Chest", f, 0.06, 0, 0)
            set_bone_rot("Thigh_L", f, -0.52, 0, 0)
            set_bone_rot("Shin_L", f, 0.72, 0, 0)
            set_bone_rot("Thigh_R", f, -0.25, 0, 0)
            set_bone_rot("Shin_R", f, 0.45, 0, 0)
            set_bone_rot("UpperArm_R", f, -0.48, 0, -0.10)
            set_bone_rot("Forearm_R", f, -0.60, 0, 0)
            set_bone_rot("UpperArm_L", f, -0.28, 0, 0.18)

    def anim_slide():
        for f in (1, 15):
            set_bone_rot("Hips", f, -0.32, 0, 0, (0, 0.08, -0.32))
            set_bone_rot("Chest", f, -0.15, 0, 0)
            set_bone_rot("Head", f, 0.36, 0, 0)
            set_bone_rot("Thigh_L", f, -0.88, 0, 0)
            set_bone_rot("Shin_L", f, 0.22, 0, 0)
            set_bone_rot("Thigh_R", f, -0.15, 0, 0)
            set_bone_rot("Shin_R", f, 1.04, 0, 0)
            set_bone_rot("UpperArm_R", f, -0.52, 0, -0.04)
            set_bone_rot("Forearm_R", f, -0.58, 0, 0)
            set_bone_rot("UpperArm_L", f, 0.20, 0, 0.16)

    make_action("Idle", anim_idle)
    make_action("Run", anim_run)
    make_action("Jump", anim_jump)
    make_action("Slide", anim_slide)


def attach_and_export(char_id: str, mats: list, build_fn, extra_fn=None):
    arm_obj = create_armature(char_id)
    mesh = bpy.data.meshes.new(char_id + "_Mesh")
    body_obj = bpy.data.objects.new(char_id + "_Body", mesh)
    bpy.context.scene.collection.objects.link(body_obj)
    for m in mats:
        body_obj.data.materials.append(m)

    bm = bmesh.new()
    vweights = {}
    build_fn(bm, vweights)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()

    bone_vert_weights = {b: [] for b in BONE_NAMES}
    for v, wdict in vweights.items():
        if v.is_valid:
            v_idx = v.index
            for bname, wval in wdict.items():
                if wval > 0.001:
                    bone_vert_weights[bname].append((v_idx, float(wval)))

    bm.to_mesh(mesh)
    bm.free()

    for bname in BONE_NAMES:
        vg = body_obj.vertex_groups.new(name=bname)
        for v_idx, wval in bone_vert_weights[bname]:
            vg.add([v_idx], wval, 'REPLACE')

    body_obj.parent = arm_obj
    mod = body_obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj

    if extra_fn is not None:
        extra_fn(arm_obj)

    create_animations(arm_obj)

    bpy.ops.object.select_all(action='SELECT')
    out_path = os.path.join(OUT_DIR, f"{char_id}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_animations=True,
        export_nla_strips=True,
    )
    print(f"Exported {out_path} ({len(mesh.polygons)} polys)")


# ==============================================================================
# 1. BASO — Grey pullover hoodie, long parted brown hair, cuffed dark-blue jeans, grey skate shoes
# ==============================================================================
def build_baso():
    skin = make_mat("Baso_Skin", (0.76, 0.52, 0.38, 1.0))
    skin_sh = make_mat("Baso_SkinShade", (0.62, 0.40, 0.28, 1.0))
    eye = make_mat("Baso_Eye", (0.12, 0.09, 0.07, 1.0))
    hair = make_mat("Baso_Hair", (0.36, 0.22, 0.14, 1.0), 0.78)
    hair_dk = make_mat("Baso_HairDark", (0.27, 0.16, 0.10, 1.0), 0.80)
    hoodie = make_mat("Baso_Hoodie", (0.52, 0.53, 0.55, 1.0), 0.82)
    hoodie_rib = make_mat("Baso_HoodieRib", (0.40, 0.41, 0.44, 1.0), 0.85)
    white = make_mat("Baso_White", (0.90, 0.90, 0.92, 1.0))
    jeans = make_mat("Baso_Jeans", (0.14, 0.21, 0.33, 1.0), 0.85)
    jeans_cuff = make_mat("Baso_JeansCuff", (0.20, 0.28, 0.42, 1.0), 0.85)
    shoe = make_mat("Baso_Shoe", (0.42, 0.44, 0.47, 1.0), 0.75)

    def fn(bm, vw):
        build_seamless_head(bm, vw, 0, 1, 2, 4, nose_scale=1.10, brow_tilt=0.04, smirk=True, crown_mat=3)
        for side, hmat in [(-1.0, 3), (1.0, 3)]:
            add_lofted_tube(bm, vw, [
                (side * 0.072, -0.010, 1.705, 0.158, 0.288, "Head", hmat),
                (side * 0.078, -0.008, 1.756, 0.145, 0.272, "Head", hmat),
                (side * 0.062, 0.000, 1.780, 0.098, 0.228, "Head", hmat),
            ], hmat, chamfer=0.68)
            add_lofted_tube(bm, vw, [
                (side * 0.145, -0.070, 1.382, 0.054, 0.118, "Head", 4),
                (side * 0.163, -0.050, 1.525, 0.076, 0.172, "Head", hmat),
                (side * 0.157, -0.030, 1.665, 0.082, 0.198, "Head", hmat),
                (side * 0.125, -0.020, 1.745, 0.086, 0.186, "Head", hmat),
            ], hmat, chamfer=0.68)
        add_lofted_tube(bm, vw, [
            (0, 0.132, 1.390, 0.335, 0.088, "Head", 4),
            (0, 0.146, 1.565, 0.345, 0.098, "Head", 3),
            (0, 0.115, 1.725, 0.305, 0.108, "Head", 3),
        ], 3, chamfer=0.66)

        add_lofted_tube(bm, vw, [
            (0, 0, 0.865, 0.415, 0.255, "Hips", 6),
            (0, 0, 0.935, 0.432, 0.268, {"Hips": 0.6, "Chest": 0.4}, 6),
            (0, 0, 0.945, 0.440, 0.275, {"Hips": 0.3, "Chest": 0.7}, 5),
            (0, 0, 1.185, 0.465, 0.292, "Chest", 5),
            (0, 0, 1.355, 0.475, 0.285, "Chest", 5),
            (0, 0.01, 1.390, 0.280, 0.220, "Chest", 5),
        ], 5, chamfer=0.66)
        add_box(bm, vw, "Chest", (0, -0.105, 1.375), (0.118, 0.055, 0.038), 7, bevel=0.005)
        add_lofted_tube(bm, vw, [
            (0, 0.065, 1.365, 0.355, 0.225, "Chest", 5),
            (0, 0.098, 1.448, 0.365, 0.205, "Chest", 6),
            (0, 0.108, 1.490, 0.285, 0.145, "Chest", 5),
        ], 5, chamfer=0.68)
        add_lofted_tube(bm, vw, [
            (0, -0.140, 0.960, 0.288, 0.046, {"Hips": 0.3, "Chest": 0.7}, 6),
            (0, -0.142, 1.108, 0.218, 0.042, "Chest", 6),
        ], 6, chamfer=0.75)
        for sx in (-0.048, 0.048):
            add_cyl(bm, vw, "Chest", (sx, -0.150, 1.255), 0.009, 0.009, 0.155, 6, 6)
            add_cyl(bm, vw, "Chest", (sx, -0.150, 1.170), 0.011, 0.010, 0.024, 6, 7)  # white/silver drawstring aglets
        # Back denim pockets
        for sx in (-0.095, 0.095):
            add_box(bm, vw, "Hips", (sx, 0.128, 0.835), (0.092, 0.014, 0.098), 9, bevel=0.003)

        build_seamless_arms(bm, vw, 5, 5, 0, 1, cuff_mat=6, short_sleeve=False)
        build_seamless_pants_and_shoes(bm, vw, 8, 10, 7, 7, cuff_mat=9)

    attach_and_export("baso", [skin, skin_sh, eye, hair, hair_dk, hoodie, hoodie_rib, white, jeans, jeans_cuff, shoe], fn)


# ==============================================================================
# 2. NIMA AL QUARISMI — Dense dark curls & beard, blue/gold ornate vest, puffy cream sleeves, crimson sash & harem pants
# ==============================================================================
def build_nima():
    skin = make_mat("Nima_Skin", (0.72, 0.48, 0.34, 1.0))
    skin_sh = make_mat("Nima_SkinShade", (0.58, 0.36, 0.24, 1.0))
    hair = make_mat("Nima_Hair", (0.14, 0.10, 0.09, 1.0), 0.85)
    hair_hi = make_mat("Nima_HairHi", (0.20, 0.15, 0.12, 1.0), 0.82)
    cream = make_mat("Nima_Cream", (0.88, 0.84, 0.75, 1.0), 0.76)
    vest = make_mat("Nima_RoyalBlue", (0.12, 0.22, 0.44, 1.0), 0.68)
    gold = make_mat("Nima_Gold", (0.88, 0.66, 0.18, 1.0), 0.30, 0.82)
    sash = make_mat("Nima_SashRed", (0.64, 0.12, 0.12, 1.0), 0.76)
    pants = make_mat("Nima_HaremRed", (0.45, 0.13, 0.15, 1.0), 0.82)
    slipper = make_mat("Nima_Slipper", (0.26, 0.17, 0.10, 1.0), 0.70)

    def fn(bm, vw):
        build_seamless_head(bm, vw, 0, 1, 2, 2, nose_scale=1.16, brow_tilt=0.10, crown_mat=2)
        curls = [
            (0.0, -0.10, 1.72, 0.128), (-0.09, -0.09, 1.71, 0.122), (0.09, -0.09, 1.71, 0.122),
            (-0.145, -0.04, 1.68, 0.118), (0.145, -0.04, 1.68, 0.118),
            (0.0, 0.0, 1.76, 0.148), (-0.10, 0.01, 1.75, 0.138), (0.10, 0.01, 1.75, 0.138),
            (0.0, 0.10, 1.74, 0.142), (-0.11, 0.10, 1.72, 0.132), (0.11, 0.10, 1.72, 0.132),
            (-0.162, 0.03, 1.63, 0.118), (0.162, 0.03, 1.63, 0.118),
            (-0.158, 0.08, 1.55, 0.112), (0.158, 0.08, 1.55, 0.112),
            (0.0, 0.145, 1.65, 0.138), (-0.09, 0.14, 1.62, 0.128), (0.09, 0.14, 1.62, 0.128),
            (0.0, 0.148, 1.54, 0.132), (-0.08, 0.14, 1.51, 0.118), (0.08, 0.14, 1.51, 0.118),
        ]
        for idx, (cx, cy, cz, cs) in enumerate(curls):
            add_ico(bm, vw, "Head", (cx, cy, cz), (cs * 1.15, cs * 1.1, cs), 1, 2 if idx % 2 == 0 else 3, rot=(idx * 0.5, idx * 0.3, 0))

        add_lofted_tube(bm, vw, [
            (0, -0.035, 1.385, 0.205, 0.195, "Head", 2),
            (0, -0.030, 1.445, 0.295, 0.255, "Head", 2),
            (0, -0.015, 1.505, 0.318, 0.245, "Head", 2),
        ], 2, chamfer=0.66)
        add_box(bm, vw, "Head", (0, -0.155, 1.500), (0.135, 0.036, 0.030), 2, bevel=0.005)
        add_box(bm, vw, "Head", (0, -0.152, 1.474), (0.068, 0.028, 0.020), 1, bevel=0.003)

        add_lofted_tube(bm, vw, [
            (0, 0, 0.855, 0.435, 0.272, "Hips", 7),
            (0, 0, 0.985, 0.428, 0.268, {"Hips": 0.5, "Chest": 0.5}, 7),
            (0, 0, 1.000, 0.415, 0.255, "Chest", 4),
            (0, 0, 1.200, 0.445, 0.275, "Chest", 4),
            (0, 0, 1.365, 0.455, 0.270, "Chest", 4),
        ], 4, chamfer=0.66)
        add_box(bm, vw, "Chest", (0, -0.125, 1.30), (0.055, 0.04, 0.14), 1)
        for side in (-1.0, 1.0):
            add_box(bm, vw, "Chest", (side * 0.135, -0.005, 1.190), (0.175, 0.285, 0.365), 5, bevel=0.012)
            add_box(bm, vw, "Chest", (side * 0.050, -0.146, 1.190), (0.024, 0.020, 0.360), 6, bevel=0.002)
            add_box(bm, vw, "Chest", (side * 0.135, -0.145, 1.018), (0.170, 0.020, 0.024), 6, bevel=0.002)
            add_box(bm, vw, "Chest", (side * 0.145, 0, 1.375), (0.155, 0.275, 0.022), 6, bevel=0.002)
            add_box(bm, vw, "Chest", (side * 0.125, -0.148, 1.215), (0.048, 0.016, 0.048), 6, rot=(0, math.pi / 4, 0))
            add_box(bm, vw, "Chest", (side * 0.125, -0.148, 1.115), (0.034, 0.016, 0.034), 6, rot=(0, math.pi / 4, 0))
        add_box(bm, vw, "Chest", (0, 0.118, 1.190), (0.40, 0.065, 0.365), 5, bevel=0.010)
        add_box(bm, vw, "Chest", (0, 0.150, 1.210), (0.095, 0.016, 0.095), 6, rot=(0, math.pi / 4, 0))
        add_box(bm, vw, "Hips", (0.085, -0.145, 0.925), (0.095, 0.055, 0.095), 7, bevel=0.012)
        add_box(bm, vw, "Hips", (0.068, -0.150, 0.785), (0.072, 0.030, 0.225), 7, rot=(0, 0.08, 0), bevel=0.006)
        add_box(bm, vw, "Hips", (0.118, -0.142, 0.805), (0.065, 0.028, 0.185), 7, rot=(0, -0.10, 0), bevel=0.006)

        build_seamless_arms(bm, vw, 4, 4, 0, 1, cuff_mat=6, short_sleeve=False, puffy=True)
        build_seamless_pants_and_shoes(bm, vw, 8, 9, 9, 6, cuff_mat=8, harem=True)

    attach_and_export("nima_al_quarismi", [skin, skin_sh, hair, hair_hi, cream, vest, gold, sash, pants, slipper], fn)


# ==============================================================================
# 3. TWINS TOWERS — Vivid yellow/green Brazil #10 kit, royal blue shorts, bare tan legs, navy/white sneakers
# ==============================================================================
def build_twins_towers():
    skin = make_mat("Twins_Skin", (0.76, 0.52, 0.37, 1.0))
    skin_sh = make_mat("Twins_SkinShade", (0.62, 0.40, 0.27, 1.0))
    dark = make_mat("Twins_HairDark", (0.12, 0.11, 0.12, 1.0))
    fade = make_mat("Twins_Fade", (0.32, 0.24, 0.19, 1.0))
    yellow = make_mat("Twins_Yellow", (0.98, 0.82, 0.06, 1.0), 0.65)
    green = make_mat("Twins_Green", (0.06, 0.46, 0.19, 1.0), 0.68)
    blue = make_mat("Twins_Blue", (0.12, 0.28, 0.62, 1.0), 0.72)
    white = make_mat("Twins_White", (0.92, 0.92, 0.94, 1.0))
    shoe = make_mat("Twins_Shoe", (0.15, 0.22, 0.34, 1.0), 0.72)

    def fn(bm, vw):
        build_seamless_head(bm, vw, 0, 1, 2, 2, nose_scale=0.96, brow_tilt=0.20, smirk=True, crown_mat=2)
        add_box(bm, vw, "Head", (0, -0.01, 1.745), (0.295, 0.278, 0.056), 2, bevel=0.014)
        for side in (-1.0, 1.0):
            add_box(bm, vw, "Head", (side * 0.150, 0.015, 1.655), (0.020, 0.20, 0.095), 3, bevel=0.004)

        add_lofted_tube(bm, vw, [
            (0, 0, 0.865, 0.405, 0.245, "Hips", 4),
            (0, 0, 0.965, 0.420, 0.255, {"Hips": 0.4, "Chest": 0.6}, 4),
            (0, 0, 1.195, 0.455, 0.280, "Chest", 4),
            (0, 0, 1.355, 0.465, 0.275, "Chest", 4),
            (0, 0.01, 1.385, 0.250, 0.200, "Chest", 5),
        ], 4, chamfer=0.66)
        for side in (-1.0, 1.0):
            add_box(bm, vw, "Chest", (side * 0.068, -0.085, 1.378), (0.085, 0.14, 0.034), 5, rot=(0.15, 0, side * -0.35), bevel=0.005)
        add_box(bm, vw, "Chest", (0.105, -0.142, 1.265), (0.056, 0.016, 0.066), 6, bevel=0.004)
        add_box(bm, vw, "Chest", (0.105, -0.148, 1.265), (0.032, 0.012, 0.012), 7)
        add_box(bm, vw, "Chest", (0.105, -0.148, 1.265), (0.012, 0.012, 0.034), 7)
        for y_sign, y_pos in [(-1.0, -0.142), (1.0, 0.142)]:
            add_box(bm, vw, "Chest", (-0.048 * -y_sign, y_pos, 1.145), (0.024, 0.014, 0.115), 5)
            add_box(bm, vw, "Chest", (0.032 * -y_sign, y_pos, 1.192), (0.068, 0.014, 0.022), 5)
            add_box(bm, vw, "Chest", (0.032 * -y_sign, y_pos, 1.098), (0.068, 0.014, 0.022), 5)
            add_box(bm, vw, "Chest", (0.006 * -y_sign, y_pos, 1.145), (0.020, 0.014, 0.095), 5)
            add_box(bm, vw, "Chest", (0.058 * -y_sign, y_pos, 1.145), (0.020, 0.014, 0.095), 5)

        build_seamless_arms(bm, vw, 4, 0, 0, 1, cuff_mat=5, short_sleeve=True)
        # Green/yellow sporty sweatband on left wrist!
        add_cyl(bm, vw, "Forearm_L", (-0.332, -0.042, 0.885), 0.056, 0.056, 0.036, 10, 5)

        add_lofted_tube(bm, vw, [
            (0, 0, 0.785, 0.395, 0.245, {"Hips": 0.7, "Thigh_L": 0.15, "Thigh_R": 0.15}, 6),
            (0, 0, 0.885, 0.408, 0.252, "Hips", 6),
        ], 6, chamfer=0.66)
        for side, tbone, sbone in [(-1.0, "Thigh_L", "Shin_L"), (1.0, "Thigh_R", "Shin_R")]:
            s = side
            add_lofted_tube(bm, vw, [
                (s * 0.132, 0.00, 0.835, 0.196, 0.212, {"Hips": 0.4, tbone: 0.6}, 6),
                (s * 0.145, -0.012, 0.565, 0.204, 0.214, tbone, 6),
            ], 6, chamfer=0.66)
            # White athletic side stripe on shorts + high athletic socks!
            add_box(bm, vw, tbone, (s * 0.242, -0.005, 0.695), (0.014, 0.032, 0.245), 7, bevel=0.002)
            add_lofted_tube(bm, vw, [
                (s * 0.145, -0.012, 0.585, 0.150, 0.156, tbone, 0),
                (s * 0.150, -0.022, 0.475, 0.140, 0.146, {tbone: 0.5, sbone: 0.5}, 0),
                (s * 0.148, -0.005, 0.325, 0.146, 0.152, sbone, 0),
                (s * 0.146, 0.005, 0.165, 0.116, 0.122, sbone, 7),
                (s * 0.146, 0.005, 0.105, 0.108, 0.114, sbone, 7),
            ], 0, chamfer=0.68)
            build_sculpted_sneaker(bm, vw, sbone, side, 8, 7, 7)

    attach_and_export("twins_towers", [skin, skin_sh, dark, fade, yellow, green, blue, white, shoe], fn)


# ==============================================================================
# 4. DON MICIO — Black leather biker jacket, silver snaps/lapels, cigar + smoke, Converse high-tops
# ==============================================================================
def build_don_micio():
    skin = make_mat("Micio_Skin", (0.76, 0.52, 0.38, 1.0))
    skin_sh = make_mat("Micio_SkinShade", (0.62, 0.40, 0.28, 1.0))
    dark = make_mat("Micio_Dark", (0.10, 0.08, 0.07, 1.0))
    hair = make_mat("Micio_Hair", (0.34, 0.21, 0.13, 1.0), 0.78)
    leather = make_mat("Micio_Leather", (0.15, 0.15, 0.17, 1.0), 0.42, 0.18)
    silver = make_mat("Micio_Silver", (0.75, 0.77, 0.80, 1.0), 0.28, 0.88)
    teal = make_mat("Micio_TealTee", (0.17, 0.24, 0.27, 1.0), 0.78)
    pants = make_mat("Micio_Pants", (0.11, 0.11, 0.13, 1.0), 0.82)
    white = make_mat("Micio_White", (0.93, 0.93, 0.95, 1.0), 0.65)
    cigar = make_mat("Micio_Cigar", (0.45, 0.23, 0.10, 1.0))
    ember = make_mat("Micio_Ember", (1.0, 0.35, 0.04, 1.0), 0.4, 0.0, emission=(1.0, 0.38, 0.05, 1.0), emission_strength=4.0)
    smoke = make_mat("Micio_Smoke", (0.85, 0.86, 0.88, 1.0), 0.9)

    def fn(bm, vw):
        build_seamless_head(bm, vw, 0, 1, 2, 3, nose_scale=1.02, brow_tilt=0.20, crown_mat=3)
        add_box(bm, vw, "Head", (0, -0.025, 1.748), (0.308, 0.308, 0.078), 3, rot=(-0.10, 0, 0), bevel=0.016)
        for side in (-1.0, 1.0):
            add_box(bm, vw, "Head", (side * 0.155, 0.035, 1.60), (0.046, 0.188, 0.22), 3, bevel=0.010)
        add_lofted_tube(bm, vw, [
            (0, 0.138, 1.385, 0.312, 0.088, "Head", 3),
            (0, 0.146, 1.565, 0.315, 0.098, "Head", 3),
            (0, 0.120, 1.725, 0.292, 0.108, "Head", 3),
        ], 3, chamfer=0.66)

        add_cyl(bm, vw, "Head", (-0.075, -0.205, 1.462), 0.016, 0.015, 0.135, 8, 9, rot=(1.38, 0, 0.28))
        add_cyl(bm, vw, "Head", (-0.090, -0.252, 1.454), 0.017, 0.017, 0.022, 8, 10, rot=(1.38, 0, 0.28))
        add_ico(bm, vw, "Head", (-0.108, -0.270, 1.525), (0.038, 0.038, 0.042), 1, 11)
        add_ico(bm, vw, "Head", (-0.125, -0.280, 1.595), (0.052, 0.048, 0.055), 1, 11)

        add_lofted_tube(bm, vw, [
            (0, 0, 0.875, 0.405, 0.245, "Hips", 7),
            (0, 0, 0.965, 0.415, 0.252, {"Hips": 0.4, "Chest": 0.6}, 6),
            (0, 0, 1.205, 0.445, 0.270, "Chest", 6),
            (0, 0, 1.360, 0.455, 0.265, "Chest", 6),
        ], 6, chamfer=0.66)
        for side in (-1.0, 1.0):
            add_box(bm, vw, "Chest", (side * 0.145, -0.004, 1.175), (0.185, 0.292, 0.405), 4, bevel=0.014)
            add_box(bm, vw, "Chest", (side * 0.082, -0.152, 1.245), (0.088, 0.024, 0.225), 4, rot=(0, side * -0.18, 0), bevel=0.005)
            add_cyl(bm, vw, "Chest", (side * 0.105, -0.166, 1.295), 0.010, 0.010, 0.010, 6, 5, rot=(math.pi / 2, 0, 0))
            add_box(bm, vw, "Chest", (side * 0.155, -0.152, 1.075), (0.012, 0.016, 0.092), 5, rot=(0, side * 0.24, 0))
            # Biker shoulder strap + silver stud!
            add_box(bm, vw, "Chest", (side * 0.175, 0.0, 1.382), (0.11, 0.065, 0.020), 4, bevel=0.004)
            add_cyl(bm, vw, "Chest", (side * 0.145, 0.0, 1.394), 0.009, 0.009, 0.008, 6, 5)
        add_box(bm, vw, "Chest", (0, 0.118, 1.175), (0.44, 0.072, 0.405), 4, bevel=0.014)
        add_box(bm, vw, "Hips", (0, 0.0, 0.935), (0.435, 0.268, 0.048), 4, bevel=0.005)
        add_box(bm, vw, "Hips", (0, -0.138, 0.935), (0.076, 0.026, 0.052), 5, bevel=0.004)

        build_seamless_arms(bm, vw, 4, 4, 0, 1, cuff_mat=4, short_sleeve=False)
        build_seamless_pants_and_shoes(bm, vw, 7, 7, 8, 8, toe_cap_mat=8, high_top=True)
        for side, sbone in [(-1.0, "Shin_L"), (1.0, "Shin_R")]:
            add_cyl(bm, vw, sbone, (side * 0.072, -0.015, 0.108), 0.022, 0.022, 0.010, 8, 8, rot=(0, math.pi / 2, 0))

    attach_and_export("don_micio", [skin, skin_sh, dark, hair, leather, silver, teal, pants, white, cigar, ember, smoke], fn)


# ==============================================================================
# 5. EPICALEE — Fluorescent lime-yellow tee, backwards grey snapback cap ("Pelata"), dark-grey joggers, grey Yeezys
# ==============================================================================
def build_epicalee():
    skin = make_mat("Epi_Skin", (0.76, 0.53, 0.38, 1.0))
    skin_sh = make_mat("Epi_SkinShade", (0.62, 0.41, 0.28, 1.0))
    dark = make_mat("Epi_Dark", (0.12, 0.09, 0.08, 1.0))
    bald_mirror = make_mat("Epi_BaldMirror", (0.86, 0.64, 0.48, 1.0), roughness=0.06, metallic=0.22)
    neon = make_mat("Epi_NeonLime", (0.82, 0.98, 0.06, 1.0), 0.60)
    neon_sh = make_mat("Epi_NeonCollar", (0.68, 0.84, 0.05, 1.0), 0.65)
    pants = make_mat("Epi_Pants", (0.22, 0.24, 0.26, 1.0), 0.82)
    shoe = make_mat("Epi_Shoe", (0.46, 0.48, 0.51, 1.0), 0.74)
    sole = make_mat("Epi_Sole", (0.58, 0.60, 0.63, 1.0), 0.76)
    cap_grey = make_mat("Epi_Cap", (0.50, 0.52, 0.55, 1.0), 0.72)

    def fn(bm, vw):
        build_seamless_head(bm, vw, 0, 1, 2, 2, nose_scale=1.0, brow_tilt=0.16, crown_mat=3)
        add_lofted_tube(bm, vw, [
            (0, 0, 0.865, 0.410, 0.248, "Hips", 4),
            (0, 0, 0.965, 0.425, 0.258, {"Hips": 0.4, "Chest": 0.6}, 4),
            (0, 0, 1.195, 0.465, 0.285, "Chest", 4),
            (0, 0, 1.355, 0.475, 0.280, "Chest", 4),
            (0, 0.01, 1.385, 0.240, 0.195, "Chest", 5),
        ], 4, chamfer=0.66)
        # Jogger waist drawstring + smart watch on right/left wrist
        for sx in (-0.025, 0.025):
            add_cyl(bm, vw, "Hips", (sx, -0.132, 0.855), 0.006, 0.006, 0.065, 6, 8)
        build_seamless_arms(bm, vw, 4, 0, 0, 1, cuff_mat=5, short_sleeve=True)
        add_cyl(bm, vw, "Forearm_L", (-0.332, -0.042, 0.882), 0.055, 0.055, 0.024, 10, 2)
        build_seamless_pants_and_shoes(bm, vw, 6, 7, 8, 8)

    def extra_cap(arm_obj):
        cap_mesh = bpy.data.meshes.new("Epicalee_CapMesh")
        cap_obj = bpy.data.objects.new("Cap_Backward", cap_mesh)
        bpy.context.scene.collection.objects.link(cap_obj)
        cap_obj.data.materials.append(cap_grey)
        cap_obj.data.materials.append(dark)
        cap_obj.data.materials.append(skin)
        bm = bmesh.new()
        tmp = {}
        add_lofted_tube(bm, tmp, [
            (0, 0.00, 1.655, 0.328, 0.308, "Head", 0),
            (0, 0.005, 1.725, 0.314, 0.294, "Head", 0),
            (0, 0.01, 1.775, 0.236, 0.222, "Head", 0),
        ], 0, chamfer=0.66)
        add_cyl(bm, tmp, "Head", (0, 0.01, 1.782), 0.022, 0.018, 0.016, 8, 1)  # top cap button
        add_box(bm, tmp, "Head", (0, -0.155, 1.678), (0.124, 0.020, 0.038), 2, bevel=0.003)
        add_box(bm, tmp, "Head", (0, -0.159, 1.662), (0.134, 0.020, 0.018), 1, bevel=0.002)
        add_box(bm, tmp, "Head", (0, 0.218, 1.668), (0.218, 0.165, 0.024), 0, rot=(-0.08, 0, 0), bevel=0.006)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.verts.ensure_lookup_table()
        bm.verts.index_update()
        cap_indices = [v.index for v in tmp if v.is_valid]
        bm.to_mesh(cap_mesh)
        bm.free()
        vg = cap_obj.vertex_groups.new(name="Head")
        if cap_indices:
            vg.add(cap_indices, 1.0, 'REPLACE')
        cap_obj.parent = arm_obj
        mod = cap_obj.modifiers.new(name="Armature", type='ARMATURE')
        mod.object = arm_obj

    attach_and_export("epicalee", [skin, skin_sh, dark, bald_mirror, neon, neon_sh, pants, shoe, sole, cap_grey], fn, extra_cap)


# ==============================================================================
# 6. LVI — Bald tactical officer, deep-black short-sleeve uniform, gold rank epaulets, brown sling & ammo belt, combat boots
# ==============================================================================
def build_lvi():
    skin = make_mat("Lvi_Skin", (0.76, 0.53, 0.39, 1.0))
    skin_sh = make_mat("Lvi_SkinShade", (0.62, 0.41, 0.29, 1.0))
    dark = make_mat("Lvi_Dark", (0.10, 0.08, 0.07, 1.0))
    uniform = make_mat("Lvi_Uniform", (0.14, 0.15, 0.17, 1.0), 0.74)
    uniform_hi = make_mat("Lvi_UniformTrim", (0.20, 0.21, 0.24, 1.0), 0.68)
    leather = make_mat("Lvi_Leather", (0.36, 0.21, 0.11, 1.0), 0.58)
    gold = make_mat("Lvi_Gold", (0.86, 0.68, 0.18, 1.0), 0.30, 0.85)
    silver = make_mat("Lvi_Silver", (0.68, 0.70, 0.74, 1.0), 0.32, 0.85)
    boots = make_mat("Lvi_Boots", (0.09, 0.09, 0.10, 1.0), 0.46)

    def fn(bm, vw):
        build_seamless_head(bm, vw, 0, 1, 2, 2, nose_scale=0.98, brow_tilt=0.20)
        add_lofted_tube(bm, vw, [
            (0, 0, 0.865, 0.415, 0.252, "Hips", 3),
            (0, 0, 0.965, 0.430, 0.262, {"Hips": 0.4, "Chest": 0.6}, 3),
            (0, 0, 1.195, 0.470, 0.288, "Chest", 3),
            (0, 0, 1.355, 0.480, 0.282, "Chest", 3),
            (0, 0.01, 1.385, 0.250, 0.200, "Chest", 4),
        ], 3, chamfer=0.66)
        for side in (-1.0, 1.0):
            add_box(bm, vw, "Chest", (side * 0.068, -0.088, 1.378), (0.090, 0.135, 0.034), 4, rot=(0.18, 0, side * -0.32), bevel=0.004)
            add_box(bm, vw, "Chest", (side * 0.175, 0, 1.378), (0.115, 0.095, 0.024), 4, bevel=0.004)
            add_box(bm, vw, "Chest", (side * 0.175, 0, 1.390), (0.095, 0.020, 0.010), 6)
            add_box(bm, vw, "Chest", (side * 0.105, -0.146, 1.225), (0.102, 0.022, 0.102), 4, bevel=0.004)
        add_box(bm, vw, "Chest", (0.01, 0, 1.195), (0.068, 0.305, 0.44), 5, rot=(0, -0.62, 0), bevel=0.006)
        add_box(bm, vw, "Chest", (-0.045, -0.156, 1.255), (0.085, 0.024, 0.058), 7, rot=(0, -0.62, 0), bevel=0.004)
        # Tactical shoulder radio mic
        add_box(bm, vw, "Chest", (-0.115, -0.152, 1.325), (0.045, 0.032, 0.068), 2, bevel=0.004)
        add_box(bm, vw, "Hips", (0, 0, 0.935), (0.445, 0.275, 0.072), 5, bevel=0.008)
        add_box(bm, vw, "Hips", (0, -0.144, 0.935), (0.065, 0.024, 0.062), 7, bevel=0.004)
        for px, py in [(-0.185, -0.115), (0.185, -0.115), (-0.215, 0.02), (0.215, 0.02)]:
            add_box(bm, vw, "Hips", (px, py, 0.935), (0.076, 0.076, 0.112), 5, bevel=0.008)

        build_seamless_arms(bm, vw, 3, 0, 0, 1, cuff_mat=4, short_sleeve=True)
        add_box(bm, vw, "UpperArm_L", (-0.352, 0, 1.265), (0.016, 0.065, 0.078), 7, bevel=0.003)
        build_seamless_pants_and_shoes(bm, vw, 3, 8, 8, 4, cuff_mat=8, high_top=True)
        # Molded tactical knee-pads!
        for side, sbone in [(-1.0, "Shin_L"), (1.0, "Shin_R")]:
            add_box(bm, vw, sbone, (side * 0.150, -0.115, 0.475), (0.115, 0.032, 0.115), 8, bevel=0.008)

    attach_and_export("lvi", [skin, skin_sh, dark, uniform, uniform_hi, leather, gold, silver, boots], fn)


def main():
    for fn in (build_baso, build_nima, build_twins_towers, build_don_micio, build_epicalee, build_lvi):
        reset_scene()
        fn()


if __name__ == "__main__":
    main()
