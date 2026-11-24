#!/usr/bin/env python3
"""
Blender Python script to generate all 6 rigged, animated, faceted low-poly character models
for FAMILY WAR, matching the user's concept art in assets/concepts/.

Run via: blender --background --python tools/generate_characters.py
"""
import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

OUT_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/characters"
os.makedirs(OUT_DIR, exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, rgba: tuple, roughness: float = 0.72, metallic: float = 0.02, emission: tuple = None, emission_strength: float = 1.5):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = emission
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def add_part(bm, vgroups_map, vg_name, center, size, mat_idx, rot_euler=(0.0, 0.0, 0.0), bevel=0.0):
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
        res = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect='EDGES')
        new_verts = res.get("verts", [])
        verts = list(set(verts) | set(new_verts))
        for f in bm.faces:
            f.smooth = False
    vgroups_map[vg_name].extend(verts)
    return verts


def add_cyl_part(bm, vgroups_map, vg_name, center, r1, r2, depth, segs, mat_idx, rot_euler=(0.0, 0.0, 0.0)):
    ret = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segs,
        radius1=r1,
        radius2=r2,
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
    vgroups_map[vg_name].extend(verts)
    return verts


def create_armature(name: str):
    arm_data = bpy.data.armatures.new(name + "_ArmatureData")
    arm_obj = bpy.data.objects.new(name + "_Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')

    eb = arm_data.edit_bones

    def bone(bname, head, tail, parent=None, roll=0.0):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = roll
        if parent is not None:
            b.parent = parent
        return b

    # Character total height ~1.78m facing -Y in Blender (-Z in Godot)
    hips = bone("Hips", (0, 0, 0.88), (0, 0, 1.00))
    chest = bone("Chest", (0, 0, 1.00), (0, 0, 1.38), hips)
    head = bone("Head", (0, 0, 1.40), (0, 0, 1.76), chest)

    uarm_l = bone("UpperArm_L", (-0.27, 0, 1.34), (-0.31, 0, 1.10), chest)
    farm_l = bone("Forearm_L", (-0.31, 0, 1.10), (-0.33, -0.04, 0.88), uarm_l)

    uarm_r = bone("UpperArm_R", (0.27, 0, 1.34), (0.31, 0, 1.10), chest)
    farm_r = bone("Forearm_R", (0.31, 0, 1.10), (0.33, -0.04, 0.88), uarm_r)
    hand_r = bone("Hand_R", (0.33, -0.04, 0.88), (0.33, -0.18, 0.88), farm_r)

    thigh_l = bone("Thigh_L", (-0.13, 0, 0.86), (-0.14, 0, 0.48), hips)
    shin_l = bone("Shin_L", (-0.14, 0, 0.48), (-0.14, 0, 0.08), thigh_l)

    thigh_r = bone("Thigh_R", (0.13, 0, 0.86), (0.14, 0, 0.48), hips)
    shin_r = bone("Shin_R", (0.14, 0, 0.48), (0.14, 0, 0.08), thigh_r)

    bpy.ops.object.mode_set(mode='OBJECT')
    return arm_obj


BONE_NAMES = [
    "Hips", "Chest", "Head",
    "UpperArm_L", "Forearm_L",
    "UpperArm_R", "Forearm_R", "Hand_R",
    "Thigh_L", "Shin_L",
    "Thigh_R", "Shin_R",
]


def add_face_details(bm, vgroups_map, skin_idx, dark_idx, nose_scale=1.0, brow_tilt=0.14, smirk=False):
    # Faceted chunky head matching the exact style of the concepts
    add_part(bm, vgroups_map, "Head", (0, -0.01, 1.56), (0.30, 0.28, 0.32), skin_idx, bevel=0.025)
    # Sculpted blocky nose
    add_part(bm, vgroups_map, "Head", (0, -0.16, 1.54), (0.055 * nose_scale, 0.05, 0.08 * nose_scale), skin_idx, rot_euler=(-0.18, 0, 0), bevel=0.008)
    # Inset square eyes
    add_part(bm, vgroups_map, "Head", (-0.068, -0.148, 1.585), (0.032, 0.022, 0.038), dark_idx)
    add_part(bm, vgroups_map, "Head", (0.068, -0.148, 1.585), (0.032, 0.022, 0.038), dark_idx)
    # Angled eyebrows
    add_part(bm, vgroups_map, "Head", (-0.072, -0.152, 1.628), (0.072, 0.024, 0.024), dark_idx, rot_euler=(0, brow_tilt, 0))
    add_part(bm, vgroups_map, "Head", (0.072, -0.152, 1.628), (0.072, 0.024, 0.024), dark_idx, rot_euler=(0, -brow_tilt, 0))
    # Ears
    add_part(bm, vgroups_map, "Head", (-0.155, 0.0, 1.56), (0.035, 0.055, 0.075), skin_idx, bevel=0.008)
    add_part(bm, vgroups_map, "Head", (0.155, 0.0, 1.56), (0.035, 0.055, 0.075), skin_idx, bevel=0.008)
    # Mouth line
    add_part(bm, vgroups_map, "Head", (0.01 if smirk else 0.0, -0.148, 1.465), (0.085, 0.018, 0.014), dark_idx, rot_euler=(0, 0.08 if smirk else 0.0, 0))


def add_standard_arms(bm, vgroups_map, sleeve_idx, skin_idx, sleeve_full=True):
    # Left arm
    add_part(bm, vgroups_map, "UpperArm_L", (-0.27, 0, 1.24), (0.135, 0.135, 0.25), sleeve_idx, bevel=0.015)
    f_idx = sleeve_idx if sleeve_full else skin_idx
    add_part(bm, vgroups_map, "Forearm_L", (-0.31, -0.02, 1.01), (0.125, 0.125, 0.24), f_idx, bevel=0.015)
    add_part(bm, vgroups_map, "Forearm_L", (-0.32, -0.04, 0.85), (0.105, 0.11, 0.10), skin_idx, bevel=0.015)
    # Right arm
    add_part(bm, vgroups_map, "UpperArm_R", (0.27, 0, 1.24), (0.135, 0.135, 0.25), sleeve_idx, bevel=0.015)
    add_part(bm, vgroups_map, "Forearm_R", (0.31, -0.02, 1.01), (0.125, 0.125, 0.24), f_idx, bevel=0.015)
    add_part(bm, vgroups_map, "Hand_R", (0.32, -0.04, 0.85), (0.105, 0.11, 0.10), skin_idx, bevel=0.015)


def add_standard_legs(bm, vgroups_map, pants_idx, shoe_idx, sole_idx, shorts=False, skin_idx=0, sock_idx=0):
    if shorts:
        add_part(bm, vgroups_map, "Thigh_L", (-0.13, 0, 0.72), (0.17, 0.18, 0.28), pants_idx, bevel=0.018)
        add_part(bm, vgroups_map, "Thigh_R", (0.13, 0, 0.72), (0.17, 0.18, 0.28), pants_idx, bevel=0.018)
        add_part(bm, vgroups_map, "Thigh_L", (-0.135, 0, 0.52), (0.13, 0.13, 0.18), skin_idx, bevel=0.012)
        add_part(bm, vgroups_map, "Thigh_R", (0.135, 0, 0.52), (0.13, 0.13, 0.18), skin_idx, bevel=0.012)
        add_part(bm, vgroups_map, "Shin_L", (-0.14, 0, 0.28), (0.135, 0.135, 0.30), sock_idx, bevel=0.012)
        add_part(bm, vgroups_map, "Shin_R", (0.14, 0, 0.28), (0.135, 0.135, 0.30), sock_idx, bevel=0.012)
    else:
        add_part(bm, vgroups_map, "Thigh_L", (-0.13, 0, 0.68), (0.18, 0.19, 0.38), pants_idx, bevel=0.02)
        add_part(bm, vgroups_map, "Thigh_R", (0.13, 0, 0.68), (0.18, 0.19, 0.38), pants_idx, bevel=0.02)
        add_part(bm, vgroups_map, "Shin_L", (-0.14, 0, 0.31), (0.175, 0.185, 0.38), pants_idx, bevel=0.02)
        add_part(bm, vgroups_map, "Shin_R", (0.14, 0, 0.31), (0.175, 0.185, 0.38), pants_idx, bevel=0.02)

    # Chunky low-poly sneakers / boots
    add_part(bm, vgroups_map, "Shin_L", (-0.14, -0.05, 0.085), (0.16, 0.28, 0.11), shoe_idx, bevel=0.015)
    add_part(bm, vgroups_map, "Shin_L", (-0.14, -0.05, 0.025), (0.17, 0.30, 0.045), sole_idx, bevel=0.008)
    add_part(bm, vgroups_map, "Shin_R", (0.14, -0.05, 0.085), (0.16, 0.28, 0.11), shoe_idx, bevel=0.015)
    add_part(bm, vgroups_map, "Shin_R", (0.14, -0.05, 0.025), (0.17, 0.30, 0.045), sole_idx, bevel=0.008)


def create_animations(arm_obj):
    arm_obj.animation_data_create()
    fps = 30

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

    # 1. Idle (subtle breathing & combat ready pose)
    def anim_idle():
        for f, bob, arm_off in [(1, 0.0, 0.0), (20, 0.012, 0.03), (40, 0.0, 0.0)]:
            set_bone_rot("Hips", f, 0, 0, 0, (0, 0, bob))
            set_bone_rot("Chest", f, 0.03 + arm_off * 0.2, 0, 0)
            set_bone_rot("Head", f, -0.02, 0, 0)
            set_bone_rot("UpperArm_R", f, -0.45, 0, -0.06)
            set_bone_rot("Forearm_R", f, -0.55, 0, 0)
            set_bone_rot("UpperArm_L", f, -0.25, 0, 0.08)
            set_bone_rot("Forearm_L", f, -0.40, 0, 0)
            set_bone_rot("Thigh_L", f, 0, 0, 0)
            set_bone_rot("Thigh_R", f, 0, 0, 0)
            set_bone_rot("Shin_L", f, 0, 0, 0)
            set_bone_rot("Shin_R", f, 0, 0, 0)

    # 2. Run (snappy arcade sprint cycle)
    def anim_run():
        frames = [
            (1, 0.0, 0.65, -0.55, 0.25, 0.15, -0.60, 0.35),
            (6, 0.04, 0.0, 0.0, 0.15, 0.55, -0.45, -0.10),
            (11, 0.0, -0.55, 0.65, 0.15, 0.25, -0.35, -0.35),
            (16, 0.04, 0.0, 0.0, 0.55, 0.15, -0.45, 0.15),
            (21, 0.0, 0.65, -0.55, 0.25, 0.15, -0.60, 0.35),
        ]
        for f, hip_z, tl, tr, sl, sr, arm_r, arm_l in frames:
            set_bone_rot("Hips", f, 0.08, 0, 0, (0, 0, hip_z))
            set_bone_rot("Chest", f, 0.10, 0, 0)
            set_bone_rot("Head", f, -0.10, 0, 0)
            set_bone_rot("Thigh_L", f, tl, 0, 0)
            set_bone_rot("Thigh_R", f, tr, 0, 0)
            set_bone_rot("Shin_L", f, sl, 0, 0)
            set_bone_rot("Shin_R", f, sr, 0, 0)
            set_bone_rot("UpperArm_R", f, arm_r, 0, -0.05)
            set_bone_rot("Forearm_R", f, -0.65, 0, 0)
            set_bone_rot("UpperArm_L", f, arm_l, 0, 0.10)
            set_bone_rot("Forearm_L", f, -0.55, 0, 0)

    # 3. Jump (tucked knees)
    def anim_jump():
        for f in (1, 15):
            set_bone_rot("Hips", f, -0.06, 0, 0, (0, 0, 0.08))
            set_bone_rot("Chest", f, 0.08, 0, 0)
            set_bone_rot("Thigh_L", f, -0.65, 0, 0)
            set_bone_rot("Shin_L", f, 0.85, 0, 0)
            set_bone_rot("Thigh_R", f, -0.30, 0, 0)
            set_bone_rot("Shin_R", f, 0.55, 0, 0)
            set_bone_rot("UpperArm_R", f, -0.55, 0, -0.15)
            set_bone_rot("UpperArm_L", f, -0.35, 0, 0.25)

    # 4. Slide (Krunker low crouch slide)
    def anim_slide():
        for f in (1, 15):
            set_bone_rot("Hips", f, -0.35, 0, 0, (0, 0.10, -0.35))
            set_bone_rot("Chest", f, -0.18, 0, 0)
            set_bone_rot("Head", f, 0.42, 0, 0)
            set_bone_rot("Thigh_L", f, -0.95, 0, 0)
            set_bone_rot("Shin_L", f, 0.25, 0, 0)
            set_bone_rot("Thigh_R", f, -0.15, 0, 0)
            set_bone_rot("Shin_R", f, 1.15, 0, 0)
            set_bone_rot("UpperArm_R", f, -0.55, 0, -0.05)
            set_bone_rot("UpperArm_L", f, 0.25, 0, 0.20)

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
    vgroups_map = {b: [] for b in BONE_NAMES}
    build_fn(bm, vgroups_map)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vg_indices = {
        b: [v.index for v in vgroups_map[b] if v.is_valid]
        for b in BONE_NAMES
    }
    bm.to_mesh(mesh)
    bm.free()

    # Assign rigid vertex weights by bone name
    for bname in BONE_NAMES:
        vg = body_obj.vertex_groups.new(name=bname)
        indices = vg_indices[bname]
        if indices:
            vg.add(indices, 1.0, 'REPLACE')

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
    print(f"Exported character {out_path}")


# ==============================================================================
# 1. BASO — Felpa grigia, capelli lunghi castani, jeans blu, scarpe grigie
# ==============================================================================
def build_baso():
    skin = make_mat("Baso_Skin", (0.85, 0.65, 0.52, 1.0))
    dark = make_mat("Baso_Dark", (0.14, 0.11, 0.09, 1.0))
    hair = make_mat("Baso_Hair", (0.42, 0.27, 0.18, 1.0))
    hoodie = make_mat("Baso_Hoodie", (0.60, 0.62, 0.65, 1.0))
    hoodie_dark = make_mat("Baso_HoodieDark", (0.46, 0.48, 0.51, 1.0))
    white = make_mat("Baso_White", (0.90, 0.90, 0.92, 1.0))
    jeans = make_mat("Baso_Jeans", (0.15, 0.25, 0.42, 1.0))
    shoe = make_mat("Baso_Shoe", (0.45, 0.48, 0.51, 1.0))

    def fn(bm, vg):
        add_face_details(bm, vg, 0, 1, nose_scale=1.1, brow_tilt=0.05, smirk=True)
        # Long parted brown hair around head + shoulder strands!
        add_part(bm, vg, "Head", (0, 0.02, 1.72), (0.34, 0.33, 0.10), 2, bevel=0.02)
        add_part(bm, vg, "Head", (0, 0.15, 1.54), (0.35, 0.10, 0.36), 2, bevel=0.02)
        add_part(bm, vg, "Head", (-0.165, 0.0, 1.52), (0.075, 0.26, 0.36), 2, bevel=0.015)
        add_part(bm, vg, "Head", (0.165, 0.0, 1.52), (0.075, 0.26, 0.36), 2, bevel=0.015)
        # Hoodie torso + collar + folded hood + kangaroo pocket + drawstrings
        add_part(bm, vg, "Hips", (0, 0, 0.94), (0.42, 0.25, 0.18), 3, bevel=0.02)
        add_part(bm, vg, "Chest", (0, 0, 1.19), (0.44, 0.27, 0.36), 3, bevel=0.025)
        add_part(bm, vg, "Chest", (0, -0.08, 1.37), (0.16, 0.08, 0.05), 5)  # white undershirt collar
        add_part(bm, vg, "Chest", (0, 0.07, 1.39), (0.34, 0.20, 0.10), 4, bevel=0.02)  # folded hood
        add_part(bm, vg, "Chest", (0, -0.145, 1.06), (0.28, 0.04, 0.14), 4, bevel=0.01)  # kangaroo pocket
        add_part(bm, vg, "Chest", (-0.05, -0.148, 1.25), (0.018, 0.018, 0.16), 5)  # drawstring L
        add_part(bm, vg, "Chest", (0.05, -0.148, 1.25), (0.018, 0.018, 0.16), 5)   # drawstring R
        add_standard_arms(bm, vg, 3, 0, sleeve_full=True)
        add_standard_legs(bm, vg, 6, 7, 5)

    attach_and_export("baso", [skin, dark, hair, hoodie, hoodie_dark, white, jeans, shoe], fn)


# ==============================================================================
# 2. NIMA AL QUARISMI — Principe arabo (capelli ricci, barba, gilet blu/oro, fascia rossa, pantaloni rossi)
# ==============================================================================
def build_nima():
    skin = make_mat("Nima_Skin", (0.80, 0.58, 0.44, 1.0))
    hair = make_mat("Nima_Hair", (0.14, 0.11, 0.10, 1.0))
    shirt = make_mat("Nima_Shirt", (0.91, 0.89, 0.84, 1.0))
    vest = make_mat("Nima_Vest", (0.13, 0.27, 0.48, 1.0))
    gold = make_mat("Nima_Gold", (0.86, 0.68, 0.22, 1.0), 0.35, 0.7)
    red_sash = make_mat("Nima_Sash", (0.68, 0.14, 0.14, 1.0))
    pants = make_mat("Nima_Pants", (0.52, 0.15, 0.17, 1.0))
    shoe = make_mat("Nima_Shoe", (0.29, 0.20, 0.13, 1.0))

    def fn(bm, vg):
        add_face_details(bm, vg, 0, 1, nose_scale=1.15, brow_tilt=0.10)
        # Curly voluminous dark hair & full beard
        add_part(bm, vg, "Head", (0, 0.01, 1.73), (0.35, 0.33, 0.13), 1, bevel=0.03)
        add_part(bm, vg, "Head", (0, 0.14, 1.60), (0.35, 0.10, 0.26), 1, bevel=0.02)
        add_part(bm, vg, "Head", (-0.16, 0.02, 1.61), (0.06, 0.22, 0.20), 1, bevel=0.015)
        add_part(bm, vg, "Head", (0.16, 0.02, 1.61), (0.06, 0.22, 0.20), 1, bevel=0.015)
        # Beard & moustache
        add_part(bm, vg, "Head", (0, -0.07, 1.43), (0.31, 0.20, 0.12), 1, bevel=0.02)
        add_part(bm, vg, "Head", (0, -0.152, 1.495), (0.14, 0.03, 0.035), 1)
        # White tunic + blue/gold open vest + red waist sash
        add_part(bm, vg, "Hips", (0, 0, 0.94), (0.44, 0.27, 0.16), 5, bevel=0.02)
        add_part(bm, vg, "Hips", (0.08, -0.145, 0.80), (0.08, 0.04, 0.22), 5, rot_euler=(0, 0.1, 0))  # hanging sash tail
        add_part(bm, vg, "Chest", (0, 0, 1.20), (0.42, 0.25, 0.35), 2, bevel=0.02)  # white shirt
        add_part(bm, vg, "Chest", (-0.12, -0.01, 1.21), (0.18, 0.27, 0.34), 3, bevel=0.015)  # vest L
        add_part(bm, vg, "Chest", (0.12, -0.01, 1.21), (0.18, 0.27, 0.34), 3, bevel=0.015)   # vest R
        add_part(bm, vg, "Chest", (0, 0.12, 1.21), (0.38, 0.06, 0.34), 3)  # vest back
        add_part(bm, vg, "Chest", (-0.045, -0.145, 1.21), (0.03, 0.02, 0.32), 4)  # gold trim L
        add_part(bm, vg, "Chest", (0.045, -0.145, 1.21), (0.03, 0.02, 0.32), 4)   # gold trim R
        # Puffy white sleeves
        add_part(bm, vg, "UpperArm_L", (-0.27, 0, 1.24), (0.15, 0.15, 0.24), 2, bevel=0.02)
        add_part(bm, vg, "Forearm_L", (-0.31, -0.02, 1.02), (0.16, 0.16, 0.22), 2, bevel=0.02)
        add_part(bm, vg, "Forearm_L", (-0.32, -0.04, 0.85), (0.105, 0.11, 0.10), 0, bevel=0.015)
        add_part(bm, vg, "UpperArm_R", (0.27, 0, 1.24), (0.15, 0.15, 0.24), 2, bevel=0.02)
        add_part(bm, vg, "Forearm_R", (0.31, -0.02, 1.02), (0.16, 0.16, 0.22), 2, bevel=0.02)
        add_part(bm, vg, "Hand_R", (0.32, -0.04, 0.85), (0.105, 0.11, 0.10), 0, bevel=0.015)
        # Wide baggy harem pants + curled eastern shoes
        add_part(bm, vg, "Thigh_L", (-0.14, 0, 0.66), (0.23, 0.24, 0.40), 6, bevel=0.025)
        add_part(bm, vg, "Thigh_R", (0.14, 0, 0.66), (0.23, 0.24, 0.40), 6, bevel=0.025)
        add_part(bm, vg, "Shin_L", (-0.14, 0, 0.32), (0.19, 0.20, 0.36), 6, bevel=0.02)
        add_part(bm, vg, "Shin_R", (0.14, 0, 0.32), (0.19, 0.20, 0.36), 6, bevel=0.02)
        add_part(bm, vg, "Shin_L", (-0.14, -0.05, 0.08), (0.15, 0.28, 0.11), 7, bevel=0.015)
        add_part(bm, vg, "Shin_L", (-0.14, -0.21, 0.11), (0.08, 0.07, 0.08), 4, rot_euler=(-0.5, 0, 0))
        add_part(bm, vg, "Shin_R", (0.14, -0.05, 0.08), (0.15, 0.28, 0.11), 7, bevel=0.015)
        add_part(bm, vg, "Shin_R", (0.14, -0.21, 0.11), (0.08, 0.07, 0.08), 4, rot_euler=(-0.5, 0, 0))

    attach_and_export("nima_al_quarismi", [skin, hair, shirt, vest, gold, red_sash, pants, shoe], fn)


# ==============================================================================
# 3. TWINS TOWERS — Calciatore Brasile #10 (maglia gialla/verde, #10, calzettoni bianchi)
# ==============================================================================
def build_twins_towers():
    skin = make_mat("Twins_Skin", (0.82, 0.60, 0.47, 1.0))
    dark = make_mat("Twins_Dark", (0.12, 0.11, 0.12, 1.0))
    yellow = make_mat("Twins_Yellow", (0.95, 0.85, 0.14, 1.0))
    green = make_mat("Twins_Green", (0.10, 0.50, 0.23, 1.0))
    blue = make_mat("Twins_Blue", (0.14, 0.33, 0.65, 1.0))
    white = make_mat("Twins_White", (0.92, 0.92, 0.94, 1.0))
    shoe = make_mat("Twins_Shoe", (0.16, 0.24, 0.39, 1.0))

    def fn(bm, vg):
        add_face_details(bm, vg, 0, 1, nose_scale=0.95, brow_tilt=0.18)
        # Buzzcut
        add_part(bm, vg, "Head", (0, 0.005, 1.725), (0.31, 0.29, 0.075), 1, bevel=0.015)
        add_part(bm, vg, "Head", (0, 0.135, 1.65), (0.30, 0.04, 0.14), 1)
        # Brazil #10 Jersey + green collar & cuffs + crest + "10"
        add_part(bm, vg, "Hips", (0, 0, 0.95), (0.41, 0.24, 0.16), 2, bevel=0.018)
        add_part(bm, vg, "Chest", (0, 0, 1.20), (0.43, 0.25, 0.35), 2, bevel=0.02)
        add_part(bm, vg, "Chest", (0, 0, 1.385), (0.20, 0.18, 0.045), 3)  # green collar
        add_part(bm, vg, "Chest", (0.10, -0.13, 1.28), (0.06, 0.015, 0.07), 4)  # crest
        # Number "10" on front and back!
        for y_face in (-0.132, 0.132):
            add_part(bm, vg, "Chest", (-0.045, y_face, 1.15), (0.024, 0.014, 0.10), 3)  # "1"
            add_part(bm, vg, "Chest", (0.035, y_face, 1.19), (0.065, 0.014, 0.024), 3)  # "0" top
            add_part(bm, vg, "Chest", (0.035, y_face, 1.11), (0.065, 0.014, 0.024), 3)  # "0" bot
            add_part(bm, vg, "Chest", (0.008, y_face, 1.15), (0.02, 0.014, 0.08), 3)   # "0" L
            add_part(bm, vg, "Chest", (0.062, y_face, 1.15), (0.02, 0.014, 0.08), 3)   # "0" R
        # Short sleeves with green trim
        add_part(bm, vg, "UpperArm_L", (-0.27, 0, 1.26), (0.145, 0.145, 0.20), 2, bevel=0.015)
        add_part(bm, vg, "UpperArm_L", (-0.27, 0, 1.15), (0.148, 0.148, 0.035), 3)
        add_part(bm, vg, "Forearm_L", (-0.31, -0.02, 1.00), (0.115, 0.115, 0.24), 0, bevel=0.012)
        add_part(bm, vg, "Forearm_L", (-0.32, -0.04, 0.85), (0.105, 0.11, 0.10), 0, bevel=0.015)

        add_part(bm, vg, "UpperArm_R", (0.27, 0, 1.26), (0.145, 0.145, 0.20), 2, bevel=0.015)
        add_part(bm, vg, "UpperArm_R", (0.27, 0, 1.15), (0.148, 0.148, 0.035), 3)
        add_part(bm, vg, "Forearm_R", (0.31, -0.02, 1.00), (0.115, 0.115, 0.24), 0, bevel=0.012)
        add_part(bm, vg, "Hand_R", (0.32, -0.04, 0.85), (0.105, 0.11, 0.10), 0, bevel=0.015)

        # Blue shorts + bare knees + white socks + blue shoes
        add_standard_legs(bm, vg, 4, 6, 5, shorts=True, skin_idx=0, sock_idx=5)

    attach_and_export("twins_towers", [skin, dark, yellow, green, blue, white, shoe], fn)


# ==============================================================================
# 4. DON MICIO — Biker giacca pelle nera, mullet, sigaro acceso, Converse alte
# ==============================================================================
def build_don_micio():
    skin = make_mat("Micio_Skin", (0.84, 0.63, 0.50, 1.0))
    dark = make_mat("Micio_Dark", (0.12, 0.10, 0.09, 1.0))
    hair = make_mat("Micio_Hair", (0.36, 0.23, 0.15, 1.0))
    leather = make_mat("Micio_Leather", (0.18, 0.18, 0.20, 1.0), 0.45, 0.15)
    leather_trim = make_mat("Micio_Trim", (0.42, 0.43, 0.46, 1.0), 0.35, 0.3)
    shirt = make_mat("Micio_TealShirt", (0.20, 0.28, 0.31, 1.0))
    pants = make_mat("Micio_Pants", (0.11, 0.11, 0.13, 1.0))
    white = make_mat("Micio_White", (0.92, 0.92, 0.94, 1.0))
    cigar_brown = make_mat("Micio_Cigar", (0.44, 0.24, 0.12, 1.0))
    cigar_ember = make_mat("Micio_Ember", (1.0, 0.32, 0.05, 1.0), 0.4, 0.0, emission=(1.0, 0.35, 0.05, 1.0), emission_strength=3.0)

    def fn(bm, vg):
        add_face_details(bm, vg, 0, 1, nose_scale=1.0, brow_tilt=0.18)
        # Swept back mullet hair
        add_part(bm, vg, "Head", (0, 0.02, 1.73), (0.32, 0.31, 0.10), 2, bevel=0.02)
        add_part(bm, vg, "Head", (0, 0.15, 1.54), (0.32, 0.10, 0.34), 2, bevel=0.015)
        add_part(bm, vg, "Head", (-0.155, 0.03, 1.56), (0.05, 0.18, 0.22), 2)
        add_part(bm, vg, "Head", (0.155, 0.03, 1.56), (0.05, 0.18, 0.22), 2)
        # Lit cigar sticking out of mouth!
        add_cyl_part(bm, vg, "Head", (0.075, -0.20, 1.46), 0.016, 0.016, 0.12, 6, 8, rot_euler=(1.35, 0, -0.25))
        add_cyl_part(bm, vg, "Head", (0.090, -0.26, 1.45), 0.017, 0.014, 0.025, 6, 9, rot_euler=(1.35, 0, -0.25))
        # Open leather biker jacket over dark teal tee + silver belt buckle
        add_part(bm, vg, "Hips", (0, 0, 0.94), (0.42, 0.25, 0.16), 6, bevel=0.015)
        add_part(bm, vg, "Hips", (0, -0.135, 0.99), (0.08, 0.025, 0.055), 4)  # silver buckle
        add_part(bm, vg, "Chest", (0, 0, 1.20), (0.40, 0.24, 0.35), 5, bevel=0.02)  # inner tee
        add_part(bm, vg, "Chest", (-0.135, 0, 1.21), (0.18, 0.27, 0.36), 3, bevel=0.015)  # jacket L
        add_part(bm, vg, "Chest", (0.135, 0, 1.21), (0.18, 0.27, 0.36), 3, bevel=0.015)   # jacket R
        add_part(bm, vg, "Chest", (0, 0.11, 1.21), (0.44, 0.07, 0.36), 3)  # jacket back
        add_part(bm, vg, "Chest", (-0.07, -0.14, 1.24), (0.09, 0.02, 0.24), 4, rot_euler=(0, 0.15, 0))  # lapel L
        add_part(bm, vg, "Chest", (0.07, -0.14, 1.24), (0.09, 0.02, 0.24), 4, rot_euler=(0, -0.15, 0))   # lapel R
        add_standard_arms(bm, vg, 3, 0, sleeve_full=True)
        add_standard_legs(bm, vg, 6, 6, 7)
        # White Converse toe caps
        add_part(bm, vg, "Shin_L", (-0.14, -0.16, 0.08), (0.145, 0.08, 0.085), 7, bevel=0.01)
        add_part(bm, vg, "Shin_R", (0.14, -0.16, 0.08), (0.145, 0.08, 0.085), 7, bevel=0.01)

    attach_and_export("don_micio", [skin, dark, hair, leather, leather_trim, shirt, pants, white, cigar_brown, cigar_ember], fn)


# ==============================================================================
# 5. EPICALEE — Maglietta giallo fluo, cappellino grigio separabile ("Pelata"!), pantaloni grigi
# ==============================================================================
def build_epicalee():
    skin = make_mat("Epi_Skin", (0.85, 0.64, 0.50, 1.0))
    bald_shiny = make_mat("Epi_BaldShiny", (0.89, 0.69, 0.56, 1.0), roughness=0.14, metallic=0.1)  # extra shiny bald scalp!
    dark = make_mat("Epi_Dark", (0.14, 0.11, 0.10, 1.0))
    neon = make_mat("Epi_NeonYellow", (0.84, 0.96, 0.12, 1.0), roughness=0.55)
    pants = make_mat("Epi_Pants", (0.24, 0.26, 0.28, 1.0))
    shoe = make_mat("Epi_Shoe", (0.55, 0.57, 0.60, 1.0))
    white = make_mat("Epi_White", (0.90, 0.90, 0.92, 1.0))
    cap_grey = make_mat("Epi_Cap", (0.52, 0.54, 0.57, 1.0))

    def fn(bm, vg):
        add_face_details(bm, vg, 0, 1, nose_scale=1.0, brow_tilt=0.15)
        # Shiny bald dome under the cap!
        add_part(bm, vg, "Head", (0, -0.01, 1.70), (0.29, 0.27, 0.08), 7, bevel=0.025)
        # Neon yellow t-shirt + grey cargo pants + short bare arms
        add_part(bm, vg, "Hips", (0, 0, 0.94), (0.42, 0.24, 0.16), 3, bevel=0.018)
        add_part(bm, vg, "Chest", (0, 0, 1.20), (0.44, 0.26, 0.36), 2, bevel=0.022)
        add_standard_arms(bm, vg, 2, 0, sleeve_full=False)
        add_standard_legs(bm, vg, 3, 4, 5)

    def extra_cap(arm_obj):
        # Separate Cap object skinned 100% to Head bone so "Pelata" can hide it cleanly at exact head height!
        cap_mesh = bpy.data.meshes.new("Epicalee_CapMesh")
        cap_obj = bpy.data.objects.new("Cap_Backward", cap_mesh)
        bpy.context.scene.collection.objects.link(cap_obj)
        cap_obj.data.materials.append(cap_grey)
        cap_obj.data.materials.append(dark)
        bm = bmesh.new()
        tmp = {"Head": []}
        add_part(bm, tmp, "Head", (0, 0.0, 1.72), (0.325, 0.305, 0.11), 0, bevel=0.025)  # cap dome
        add_part(bm, tmp, "Head", (0, 0.21, 1.69), (0.24, 0.15, 0.03), 0, rot_euler=(-0.1, 0, 0), bevel=0.008)  # backwards brim!
        add_part(bm, tmp, "Head", (0, -0.152, 1.685), (0.14, 0.02, 0.035), 1)  # strap on forehead
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.verts.ensure_lookup_table()
        bm.verts.index_update()
        cap_indices = [v.index for v in tmp["Head"] if v.is_valid]
        bm.to_mesh(cap_mesh)
        bm.free()
        vg = cap_obj.vertex_groups.new(name="Head")
        if cap_indices:
            vg.add(cap_indices, 1.0, 'REPLACE')
        cap_obj.parent = arm_obj
        mod = cap_obj.modifiers.new(name="Armature", type='ARMATURE')
        mod.object = arm_obj

    attach_and_export("epicalee", [skin, dark, neon, pants, shoe, white, cap_grey, bald_shiny], fn, extra_cap)


# ==============================================================================
# 6. LVI — Militare/Poliziotto pelato in uniforme nera tattica, tracolla marrone, stivali
# ==============================================================================
def build_lvi():
    skin = make_mat("Lvi_Skin", (0.84, 0.64, 0.51, 1.0))
    dark = make_mat("Lvi_Dark", (0.12, 0.10, 0.09, 1.0))
    uniform = make_mat("Lvi_Uniform", (0.17, 0.18, 0.20, 1.0))
    pants = make_mat("Lvi_Pants", (0.13, 0.14, 0.16, 1.0))
    leather = make_mat("Lvi_Leather", (0.40, 0.25, 0.15, 1.0))
    gold = make_mat("Lvi_Gold", (0.82, 0.66, 0.22, 1.0), 0.3, 0.8)
    boots = make_mat("Lvi_Boots", (0.09, 0.09, 0.10, 1.0), 0.45)

    def fn(bm, vg):
        add_face_details(bm, vg, 0, 1, nose_scale=0.95, brow_tilt=0.18)
        # Clean bald dome
        add_part(bm, vg, "Head", (0, -0.01, 1.70), (0.29, 0.27, 0.075), 0, bevel=0.025)
        # Tactical short-sleeve shirt + collar + pockets + epaulets + diagonal brown strap + utility belt
        add_part(bm, vg, "Hips", (0, 0, 0.94), (0.43, 0.25, 0.16), 3, bevel=0.018)
        add_part(bm, vg, "Hips", (0, 0, 0.99), (0.45, 0.27, 0.06), 4)  # belt
        add_part(bm, vg, "Hips", (-0.18, -0.12, 0.98), (0.08, 0.07, 0.09), 4)  # pouch L
        add_part(bm, vg, "Hips", (0.18, -0.12, 0.98), (0.08, 0.07, 0.09), 4)   # pouch R
        add_part(bm, vg, "Chest", (0, 0, 1.20), (0.45, 0.26, 0.36), 2, bevel=0.022)
        add_part(bm, vg, "Chest", (-0.17, 0, 1.385), (0.10, 0.09, 0.03), 5)  # gold shoulder rank L
        add_part(bm, vg, "Chest", (0.17, 0, 1.385), (0.10, 0.09, 0.03), 5)   # gold shoulder rank R
        add_part(bm, vg, "Chest", (-0.10, -0.135, 1.23), (0.10, 0.02, 0.09), 3)  # pocket L
        add_part(bm, vg, "Chest", (0.10, -0.135, 1.23), (0.10, 0.02, 0.09), 3)   # pocket R
        add_part(bm, vg, "Chest", (0.0, 0.0, 1.20), (0.08, 0.28, 0.44), 4, rot_euler=(0, 0.65, 0))  # diagonal strap
        add_standard_arms(bm, vg, 2, 0, sleeve_full=False)
        add_standard_legs(bm, vg, 3, 6, 6)

    attach_and_export("lvi", [skin, dark, uniform, pants, leather, gold, boots], fn)


def main():
    for fn in (build_baso, build_nima, build_twins_towers, build_don_micio, build_epicalee, build_lvi):
        reset_scene()
        fn()


if __name__ == "__main__":
    main()
