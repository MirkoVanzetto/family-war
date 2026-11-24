#!/usr/bin/env python3
"""
Blender Python script to generate the faceted low-poly Nuketown map for FAMILY WAR,
faithful to assets/concepts/Gemini_Generated_Image_kcwgankcwgankcwg.jpg.

Uses Godot 4 glTF import suffixes:
  - `-col`     -> visible mesh + StaticBody3D trimesh collider
  - `-colonly` -> invisible StaticBody3D collider (used for smooth stair ramps!)
  - no suffix  -> visual-only mesh (stripes, foliage details, visual stair steps)

Run via: blender --background --python tools/generate_nuketown.py
"""
import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix

OUT_PATH = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/maps/nuketown.glb"
os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, rgba: tuple, roughness: float = 0.85, metallic: float = 0.0, emission: tuple = None):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = emission
        bsdf.inputs["Emission Strength"].default_value = 2.0
    return mat


def add_box(bm, center, size, mat_idx=0, rot_euler=(0.0, 0.0, 0.0)):
    sx, sy, sz = size
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    mat_rot = Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    mat_scale = Matrix.Diagonal((sx, sy, sz, 1.0))
    mat_trans = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=mat_trans @ mat_rot @ mat_scale, verts=verts)
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat_idx
        f.smooth = False
    return verts


def add_cyl(bm, center, r1, r2, depth, segs=8, mat_idx=0, rot_euler=(0.0, 0.0, 0.0)):
    ret = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    verts = ret["verts"]
    mat_rot = Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    mat_trans = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=mat_trans @ mat_rot, verts=verts)
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat_idx
        f.smooth = False
    return verts


def create_mesh_obj(name: str, mats: list, build_fn):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m in mats:
        obj.data.materials.append(m)
    bm = bmesh.new()
    build_fn(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    return obj


def add_wall_with_opening(bm, p0, p1, y_bot, y_top, thick, open_t0, open_t1, open_yb, open_yt, mat_idx, trim_mat=None):
    """Builds a wall along XY plane (Blender top-down!) from p0 to p1 with a rectangular door/window opening."""
    dx = p1[0] - p0[0]
    dy = p1[1] - p0[1]
    length = math.hypot(dx, dy)
    ang = math.atan2(dy, dx)
    nx = dx / length
    ny = dy / length

    def seg(t_a, t_b, zb, zt, m_idx=mat_idx):
        if t_b <= t_a + 0.01 or zt <= zb + 0.01:
            return
        mid_t = 0.5 * (t_a + t_b) * length
        cx = p0[0] + nx * mid_t
        cy = p0[1] + ny * mid_t
        cz = 0.5 * (zb + zt)
        add_box(bm, (cx, cy, cz), ((t_b - t_a) * length, thick, zt - zb), m_idx, rot_euler=(0, 0, ang))

    seg(0.0, open_t0, y_bot, y_top)
    seg(open_t1, 1.0, y_bot, y_top)
    seg(open_t0, open_t1, y_bot, open_yb)
    seg(open_t0, open_t1, open_yt, y_top)
    if trim_mat is not None:
        # Subtle trim around opening
        seg(open_t0, open_t1, open_yb - 0.08, open_yb, trim_mat)
        seg(open_t0, open_t1, open_yt, open_yt + 0.08, trim_mat)


def add_crate(bm, x, y, z, size=1.4, mat_wood=0, mat_trim=1):
    add_box(bm, (x, y, z + size * 0.5), (size, size, size), mat_wood)
    add_box(bm, (x, y, z + size * 0.5), (size + 0.04, size * 0.14, size * 0.92), mat_trim)
    add_box(bm, (x, y, z + size * 0.5), (size * 0.14, size + 0.04, size * 0.92), mat_trim)


def add_blocky_tree(bm, x, y, z=0.0, mat_trunk=0, mat_leaf=1):
    add_box(bm, (x, y, z + 1.2), (0.55, 0.55, 2.4), mat_trunk)
    add_box(bm, (x, y, z + 3.0), (2.2, 2.2, 1.6), mat_leaf)
    add_box(bm, (x + 0.35, y - 0.25, z + 4.1), (1.4, 1.4, 1.1), mat_leaf)


def add_mannequin(bm, x, y, z=0.0, yaw=0.0, mat_body=0, mat_shirt=1):
    # Static/decorative wooden mannequin matching Nuketown aesthetic
    r = (0.0, 0.0, yaw)
    add_box(bm, (x - 0.14, y, z + 0.42), (0.14, 0.14, 0.84), mat_body, r)
    add_box(bm, (x + 0.14, y, z + 0.42), (0.14, 0.14, 0.84), mat_body, r)
    add_box(bm, (x, y, z + 1.12), (0.38, 0.22, 0.58), mat_shirt, r)
    add_box(bm, (x - 0.27, y, z + 1.12), (0.12, 0.12, 0.52), mat_body, (0.2, 0, yaw))
    add_box(bm, (x + 0.27, y, z + 1.12), (0.12, 0.12, 0.52), mat_body, (-0.1, 0, yaw))
    add_box(bm, (x, y, z + 1.56), (0.24, 0.24, 0.26), mat_body, r)


def main():
    reset_scene()

    # Palette from Gemini_Generated_Image_kcwgankcwgankcwg.jpg
    M_SAND = make_mat("Sand", (0.76, 0.62, 0.45, 1.0), 0.95)
    M_DUNE = make_mat("Dune", (0.71, 0.57, 0.41, 1.0), 0.96)
    M_ASPHALT = make_mat("Asphalt", (0.25, 0.24, 0.23, 1.0), 0.92)
    M_STRIPE = make_mat("RoadStripe", (0.88, 0.72, 0.16, 1.0), 0.75)
    M_SIDEWALK = make_mat("Sidewalk", (0.72, 0.70, 0.67, 1.0), 0.88)
    M_GRASS = make_mat("Grass", (0.36, 0.47, 0.21, 1.0), 0.90)
    M_HEDGE = make_mat("Hedge", (0.24, 0.35, 0.14, 1.0), 0.88)
    M_PICKET = make_mat("WhiteFence", (0.88, 0.87, 0.84, 1.0), 0.78)

    M_GREEN_WALL = make_mat("GreenHouseWall", (0.36, 0.54, 0.40, 1.0), 0.82)
    M_YELLOW_WALL = make_mat("YellowHouseWall", (0.85, 0.70, 0.29, 1.0), 0.82)
    M_CONCRETE = make_mat("ConcreteTrim", (0.76, 0.77, 0.75, 1.0), 0.80)
    M_ROOF_DARK = make_mat("RoofDark", (0.34, 0.34, 0.35, 1.0), 0.85)
    M_BRICK = make_mat("Brick", (0.58, 0.30, 0.22, 1.0), 0.88)
    M_DOOR = make_mat("DoorWood", (0.44, 0.27, 0.16, 1.0), 0.75)
    M_FLOOR_WOOD = make_mat("FloorWood", (0.56, 0.40, 0.26, 1.0), 0.80)
    M_WINDOW_DARK = make_mat("WindowDark", (0.14, 0.16, 0.18, 1.0), 0.35)

    M_BUS_YELLOW = make_mat("BusYellow", (0.89, 0.67, 0.14, 1.0), 0.55)
    M_TRUCK_WHITE = make_mat("TruckWhite", (0.87, 0.86, 0.84, 1.0), 0.65)
    M_METAL_GREY = make_mat("MetalGrey", (0.45, 0.46, 0.48, 1.0), 0.45, 0.4)
    M_TIRE_BLACK = make_mat("TireBlack", (0.12, 0.12, 0.13, 1.0), 0.85)
    M_TAIL_RED = make_mat("TailRed", (0.82, 0.15, 0.12, 1.0), 0.35)

    M_SIGN_RED = make_mat("SignRed", (0.58, 0.20, 0.15, 1.0), 0.75)
    M_SIGN_GLOW = make_mat("SignGlow", (0.95, 0.68, 0.18, 1.0), 0.4, 0.0, emission=(0.95, 0.68, 0.18, 1.0))
    M_WOOD_CRATE = make_mat("WoodCrate", (0.53, 0.36, 0.22, 1.0), 0.85)
    M_WOOD_DARK = make_mat("WoodDark", (0.35, 0.22, 0.13, 1.0), 0.88)
    M_TRUNK = make_mat("Trunk", (0.34, 0.21, 0.13, 1.0), 0.90)
    M_MANNEQUIN = make_mat("MannequinWood", (0.76, 0.60, 0.45, 1.0), 0.80)

    # Note: In Blender X=X, Y=Depth(-Z in Godot), Z=Height(+Y in Godot).
    # Let's place Green House at X < 0 (-28..-14), Yellow House at X > 0 (+14..+28),
    # Street running along Y (-28..+28)!

    # 1. TERRAIN & STREET (-col)
    def build_terrain(bm):
        # 0:Sand, 1:Dune, 2:Asphalt, 3:Sidewalk, 4:Grass
        add_box(bm, (0, 0, -0.5), (260, 260, 1.0), 0)
        # Road & Sidewalks
        add_box(bm, (0, 0, 0.03), (12.0, 56.0, 0.06), 2)
        add_box(bm, (-7.8, 0, 0.09), (3.6, 56.0, 0.18), 3)
        add_box(bm, (7.8, 0, 0.09), (3.6, 56.0, 0.18), 3)
        # Lawns under/around houses
        add_box(bm, (-22.0, 0, 0.06), (24.0, 38.0, 0.12), 4)
        add_box(bm, (22.0, 0, 0.06), (24.0, 38.0, 0.12), 4)
        # Distant desert dunes outside fence
        for dx, dy, sx, sy, sz, rot in [
            (-75, -55, 65, 42, 14, 0.3), (75, -60, 70, 48, 16, -0.2),
            (-80, 55, 60, 45, 12, -0.3), (82, 58, 65, 45, 13, 0.25),
            (0, -85, 110, 44, 15, 0.05), (0, 88, 110, 44, 12, -0.05),
        ]:
            add_box(bm, (dx, dy, sz * 0.35), (sx, sy, sz), 1, rot_euler=(0.06, -0.04, rot))

    create_mesh_obj("Nuketown_Terrain-col", [M_SAND, M_DUNE, M_ASPHALT, M_SIDEWALK, M_GRASS], build_terrain)

    # Visual-only road stripes
    def build_stripes(bm):
        for y in range(-24, 26, 4):
            add_box(bm, (0, y, 0.068), (0.35, 2.0, 0.015), 0)

    create_mesh_obj("Road_Stripes", [M_STRIPE], build_stripes)

    # ==========================================================================
    # 2. GREEN HOUSE (Left, X = -25..-13, Y = -9..+9) — 2 stories + garage!
    # ==========================================================================
    def build_house(bm, is_green: bool):
        # Materials: 0:Wall, 1:Concrete, 2:RoofDark, 3:Brick, 4:FloorWood, 5:Door, 6:WindowDark
        side = -1.0 if is_green else 1.0
        x_front = -13.5 if is_green else 13.5   # street-facing wall
        x_back = -25.5 if is_green else 25.5    # backyard-facing wall
        x_mid = 0.5 * (x_front + x_back)        # -19.5 or +19.5
        y_s = -8.5
        y_n = 8.5

        # Ground floor slab & 2nd floor slab (leave stair opening at back-south corner!)
        add_box(bm, (x_mid, 0, 0.14), (12.2, 17.2, 0.16), 4)
        # 2nd floor split around stair opening (stairwell at side X = x_back..x_mid, Y = -8.5..-4.5)
        add_box(bm, (x_mid, 2.0, 3.55), (12.2, 13.0, 0.25), 4)  # north 13m full width
        # Front half next to stairwell
        x_front_half = 0.5 * (x_front + x_mid)
        add_box(bm, (x_front_half, -6.5, 3.55), (6.0, 4.2, 0.25), 4)

        # Ground floor exterior walls (Y = 0.2 .. 3.5)
        # Street wall: Front door opening around Y = 0 (t = 0.42..0.58)
        add_wall_with_opening(bm, (x_front, y_s), (x_front, y_n), 0.2, 3.5, 0.45, 0.40, 0.60, 0.2, 2.7, 0, 1)
        # Back wall: Rear exit door opening around Y = +2 (t = 0.52..0.72)
        add_wall_with_opening(bm, (x_back, y_s), (x_back, y_n), 0.2, 3.5, 0.45, 0.52, 0.72, 0.2, 2.7, 0, 1)
        # North wall: Garage doorway (t = 0.35..0.58)
        add_wall_with_opening(bm, (x_back, y_n), (x_front, y_n), 0.2, 3.5, 0.45, 0.35, 0.58, 0.2, 2.7, 0, 1)
        # South wall: solid with window cut (closed glass frame visual or open flank)
        add_wall_with_opening(bm, (x_back, y_s), (x_front, y_s), 0.2, 3.5, 0.45, 0.35, 0.60, 1.1, 2.5, 0, 1)
        # Interior living room cover divider
        add_box(bm, (x_mid + side * 1.2, 2.2, 1.3), (0.4, 3.8, 2.2), 1)

        # 2nd floor exterior walls (Y = 3.65 .. 6.8)
        # Street wall: Iconic WIDE SNIPER WINDOW! (t = 0.28..0.72, sill 0.95m above floor -> Z = 4.55..6.2)
        add_wall_with_opening(bm, (x_front, y_s), (x_front, y_n), 3.65, 6.8, 0.45, 0.28, 0.72, 4.55, 6.2, 0, 1)
        # Back wall: Back sniper/overlook window (t = 0.32..0.68, Z = 4.55..6.2)
        add_wall_with_opening(bm, (x_back, y_s), (x_back, y_n), 3.65, 6.8, 0.45, 0.32, 0.68, 4.55, 6.2, 0, 1)
        # Side walls (2nd floor)
        add_box(bm, (x_mid, y_s, 5.22), (12.2, 0.45, 3.15), 0)
        add_box(bm, (x_mid, y_n, 5.22), (12.2, 0.45, 3.15), 0)

        # Roof!
        if is_green:
            # Flat roof with concrete overhang trim, chimney & AC unit (from photo!)
            add_box(bm, (x_mid, 0, 7.0), (13.0, 18.0, 0.35), 1)
            add_box(bm, (x_mid, 0, 7.22), (12.2, 17.2, 0.18), 2)
            add_box(bm, (x_mid + 2.0, -4.5, 8.0), (1.3, 1.3, 1.7), 3)  # brick chimney
            add_box(bm, (x_mid - 2.0, y_n + 0.5, 4.8), (1.2, 0.8, 1.0), 1)  # AC unit on wall
        else:
            # Gabled roof (dark grey ribbed)
            add_box(bm, (x_mid, 0, 6.95), (13.0, 18.0, 0.28), 1)
            add_box(bm, (x_mid - 3.1, 0, 7.95), (6.8, 17.8, 0.32), 2, rot_euler=(0, -0.34, 0))
            add_box(bm, (x_mid + 3.1, 0, 7.95), (6.8, 17.8, 0.32), 2, rot_euler=(0, 0.34, 0))
            add_box(bm, (x_mid, y_s + 0.22, 7.7), (10.5, 0.45, 1.6), 0)
            add_box(bm, (x_mid, y_n - 0.22, 7.7), (10.5, 0.45, 1.6), 0)

        # Brick Garage attached on North side (Y = +8.5 .. +14.5)
        gx_in = x_mid - side * 2.5   # closer to street or center (-17 or +17)
        gx_out = x_mid + side * 3.5  # -23 or +23
        gx_c = 0.5 * (gx_in + gx_out)
        add_box(bm, (gx_c, 11.5, 0.14), (6.2, 6.2, 0.16), 1)  # garage floor
        add_box(bm, (gx_c, 11.5, 3.45), (6.4, 6.4, 0.26), 2)  # garage roof
        add_box(bm, (gx_out, 11.5, 1.75), (0.45, 6.0, 3.2), 3)  # back brick wall
        # Garage front open arch facing street!
        add_wall_with_opening(bm, (gx_in, 8.5), (gx_in, 14.5), 0.2, 3.35, 0.45, 0.18, 0.82, 0.2, 2.75, 3, 1)
        # Garage north brick wall with open exit to north yard
        add_wall_with_opening(bm, (gx_out, 14.5), (gx_in, 14.5), 0.2, 3.35, 0.45, 0.25, 0.75, 0.2, 2.65, 3, 1)

    def build_house_stairs_visual(bm, is_green: bool):
        # Stepped visual stairs inside stairwell (X = -24..-19.5 or +19.5..+24, Y = -7.8..-5.0)
        x_s = -24.0 if is_green else 24.0
        x_e = -19.2 if is_green else 19.2
        steps = 12
        for i in range(steps):
            t = (i + 0.5) / steps
            sx = x_s + (x_e - x_s) * t
            sz = 0.2 + 3.4 * t
            add_box(bm, (sx, -6.5, sz * 0.5 + 0.1), (0.55, 2.6, sz), 0)

    def build_house_stair_ramp_col(bm, is_green: bool):
        # Smooth invisible ramp collider (-colonly) for silky Krunker slide-hopping upstairs!
        x_s = -24.4 if is_green else 24.4
        x_e = -19.0 if is_green else 19.0
        cx = 0.5 * (x_s + x_e)
        dx = abs(x_e - x_s)
        dz = 3.55
        hyp = math.hypot(dx, dz)
        ang = math.atan2(dz, dx) * (-1.0 if is_green else 1.0)
        add_box(bm, (cx, -6.5, 1.85), (hyp, 2.7, 0.25), 0, rot_euler=(0, ang, 0))

    green_mats = [M_GREEN_WALL, M_CONCRETE, M_ROOF_DARK, M_BRICK, M_FLOOR_WOOD, M_DOOR, M_WINDOW_DARK]
    yellow_mats = [M_YELLOW_WALL, M_CONCRETE, M_ROOF_DARK, M_BRICK, M_FLOOR_WOOD, M_DOOR, M_WINDOW_DARK]

    create_mesh_obj("GreenHouse-col", green_mats, lambda bm: build_house(bm, True))
    create_mesh_obj("GreenHouse_Stairs", [M_FLOOR_WOOD], lambda bm: build_house_stairs_visual(bm, True))
    create_mesh_obj("GreenHouse_StairRamp-colonly", [M_CONCRETE], lambda bm: build_house_stair_ramp_col(bm, True))

    create_mesh_obj("YellowHouse-col", yellow_mats, lambda bm: build_house(bm, False))
    create_mesh_obj("YellowHouse_Stairs", [M_FLOOR_WOOD], lambda bm: build_house_stairs_visual(bm, False))
    create_mesh_obj("YellowHouse_StairRamp-colonly", [M_CONCRETE], lambda bm: build_house_stair_ramp_col(bm, False))

    # ==========================================================================
    # 3. YELLOW SCHOOL BUS (Pass-through interior!) & WHITE BOX TRUCK
    # ==========================================================================
    def build_school_bus(bm):
        # 0:BusYellow, 1:TireBlack, 2:MetalGrey, 3:TailRed
        bx, by = -2.4, 2.5
        # Floor deck (Y=0.55)
        add_box(bm, (bx, by, 0.45), (2.7, 9.2, 0.22), 2)
        # Front engine hood (+Y = +7.5)
        add_box(bm, (bx, by + 5.2, 1.0), (2.5, 1.8, 1.35), 0)
        add_box(bm, (bx, by + 6.12, 1.0), (1.8, 0.12, 0.9), 2)  # grille
        # Roof (Y=2.85)
        add_box(bm, (bx, by + 0.1, 2.9), (2.75, 9.4, 0.25), 0)
        # Left wall (X = bx - 1.3, lower + pillars so windows are shoot-through!)
        add_box(bm, (bx - 1.3, by, 1.1), (0.18, 9.2, 1.2), 0)
        for wy in (-4.4, -2.2, 0.0, 2.2, 4.4):
            add_box(bm, (bx - 1.3, by + wy, 2.25), (0.18, 0.35, 1.15), 0)
        # Right wall (open doorway near front by +3.4!)
        add_box(bm, (bx + 1.3, by - 1.0, 1.1), (0.18, 7.0, 1.2), 0)
        for wy in (-4.4, -2.2, 0.0, 2.2):
            add_box(bm, (bx + 1.3, by + wy, 2.25), (0.18, 0.35, 1.15), 0)
        # Rear wall with open walk-through emergency door in middle!
        add_box(bm, (bx - 0.95, by - 4.55, 1.7), (0.8, 0.2, 2.3), 0)
        add_box(bm, (bx + 0.95, by - 4.55, 1.7), (0.8, 0.2, 2.3), 0)
        add_box(bm, (bx, by - 4.55, 2.65), (1.2, 0.2, 0.5), 0)
        # Front windshield header
        add_box(bm, (bx, by + 4.4, 2.55), (2.6, 0.25, 0.7), 0)
        # Wheels
        for wx in (-1.32, 1.32):
            for wy in (-3.2, 4.2):
                add_cyl(bm, (bx + wx, by + wy, 0.48), 0.48, 0.48, 0.35, 10, 1, rot_euler=(0, math.pi / 2, 0))

    create_mesh_obj("SchoolBus-col", [M_BUS_YELLOW, M_TIRE_BLACK, M_METAL_GREY, M_TAIL_RED], build_school_bus)

    def build_bus_ramps(bm):
        # Smooth ramps at rear door & front-side door so players slide straight into the bus!
        add_box(bm, (-2.4, -2.4, 0.24), (1.4, 1.5, 0.16), 0, rot_euler=(0.35, 0, 0))
        add_box(bm, (-0.7, 5.9, 0.24), (1.5, 1.6, 0.16), 0, rot_euler=(0, -0.35, 0))

    create_mesh_obj("SchoolBus_Ramps-colonly", [M_METAL_GREY], build_bus_ramps)

    def build_white_truck(bm):
        # 0:TruckWhite, 1:MetalGrey, 2:TireBlack, 3:TailRed
        tx, ty = 3.2, -3.5
        add_box(bm, (tx, ty - 0.6, 1.95), (2.6, 6.2, 2.65), 0)  # cargo box
        add_box(bm, (tx, ty + 3.4, 1.45), (2.4, 2.0, 2.0), 1)   # cab
        add_box(bm, (tx, ty + 3.9, 2.0), (2.2, 1.2, 0.75), 2)   # windshield
        add_box(bm, (tx - 0.9, ty - 3.72, 0.95), (0.35, 0.1, 0.22), 3)
        add_box(bm, (tx + 0.9, ty - 3.72, 0.95), (0.35, 0.1, 0.22), 3)
        for wx in (-1.25, 1.25):
            for wy in (-2.4, 0.2, 3.4):
                add_cyl(bm, (tx + wx, ty + wy, 0.48), 0.48, 0.48, 0.36, 10, 2, rot_euler=(0, math.pi / 2, 0))

    create_mesh_obj("WhiteTruck-col", [M_TRUCK_WHITE, M_METAL_GREY, M_TIRE_BLACK, M_TAIL_RED], build_white_truck)

    # ==========================================================================
    # 4. NUKETOWN SIGN, WATER TOWER, FENCES, CRATES, TREES, MANNEQUINS
    # ==========================================================================
    def build_props_and_fences(bm):
        # 0:SignRed, 1:Concrete, 2:SignGlow, 3:MetalGrey, 4:WoodCrate, 5:WoodDark, 6:WhiteFence, 7:Hedge, 8:Trunk, 9:Mannequin, 10:GreenHouseWall
        # NUKETOWN sign at front-left (-9.2, 16.5)
        sx, sy = -9.2, 16.5
        add_box(bm, (sx, sy, 0.55), (3.8, 0.75, 1.1), 3)        # counter housing
        add_box(bm, (sx, sy + 0.39, 0.55), (3.2, 0.08, 0.55), 2)  # glowing 861786 display
        add_box(bm, (sx, sy, 1.85), (4.6, 0.42, 1.4), 0)        # red arrow sign body
        add_box(bm, (sx + 2.6, sy, 1.85), (1.0, 0.40, 1.0), 0, rot_euler=(0, math.pi / 4, 0))  # arrow tip
        add_box(bm, (sx, sy, 3.05), (1.4, 0.32, 1.2), 1)        # nuclear crest
        add_cyl(bm, (sx, sy + 0.18, 3.05), 0.32, 0.32, 0.10, 6, 3, rot_euler=(math.pi / 2, 0, 0))

        # Water Tower in back-right (+15.5, -21.5)
        wtx, wty = 15.5, -21.5
        for lx, ly in [(-1.8, -1.8), (1.8, -1.8), (-1.8, 1.8), (1.8, 1.8)]:
            add_box(bm, (wtx + lx * 0.72, wty + ly * 0.72, 6.2), (0.32, 0.32, 12.6), 3, rot_euler=(ly * 0.05, -lx * 0.05, 0))
        add_box(bm, (wtx, wty, 4.5), (3.1, 3.1, 0.25), 3)
        add_box(bm, (wtx, wty, 8.5), (2.6, 2.6, 0.25), 3)
        add_cyl(bm, (wtx, wty, 14.2), 2.3, 2.3, 4.0, 10, 1)    # tank
        add_cyl(bm, (wtx, wty, 16.9), 2.5, 0.1, 1.6, 10, 1)    # cap

        # White picket fences (with flanking gaps!)
        for fy in (-15.5, 13.5):
            add_box(bm, (-20.0, fy, 0.7), (10.5, 0.25, 1.3), 6)
            add_box(bm, (20.0, fy, 0.7), (10.5, 0.25, 1.3), 6)
        # Side picket segments facing sidewalks (gaps in front of house doors & garages!)
        for side_x in (-10.8, 10.8):
            add_box(bm, (side_x, -11.5, 0.7), (0.25, 6.5, 1.3), 6)
            add_box(bm, (side_x, 9.5, 0.7), (0.25, 6.5, 1.3), 6)

        # Perimeter chain-link arena boundary fence (prevent falling off arena!)
        add_box(bm, (0, -27.5, 1.8), (74.0, 0.4, 3.6), 3)
        add_box(bm, (0, 27.5, 1.8), (74.0, 0.4, 3.6), 3)
        add_box(bm, (-36.5, 0, 1.8), (0.4, 55.0, 3.6), 3)
        add_box(bm, (36.5, 0, 1.8), (0.4, 55.0, 3.6), 3)

        # Tactical Wooden Crates (cover & climb jumps!)
        crates = [
            (-11.2, -5.5, 0.0, 1.5), (-11.2, -5.5, 1.5, 1.2),
            (11.2, 5.2, 0.0, 1.5), (11.2, 6.8, 0.0, 1.3),
            (-29.5, -2.0, 0.0, 1.6), (-29.5, 0.0, 0.0, 1.4), (-29.5, -1.0, 1.6, 1.3),
            (29.5, 2.0, 0.0, 1.6), (29.5, 0.2, 0.0, 1.4),
            (0.2, -14.5, 0.0, 1.5), (-5.2, 11.5, 0.0, 1.4),
        ]
        for cx, cy, cz, cs in crates:
            add_crate(bm, cx, cy, cz, cs, 4, 5)

        # Blocky trees & hedges
        for tx, ty in [(-14.5, 18.5), (15.5, 16.5), (-32.0, -18.0), (31.0, -17.0), (-31.0, 16.0)]:
            add_blocky_tree(bm, tx, ty, 0.0, 8, 7)
        for hx, hy, sx, sy in [
            (-12.2, -3.5, 0.9, 3.0), (-12.2, 3.5, 0.9, 3.0),
            (12.2, -3.5, 0.9, 3.0), (12.2, 3.5, 0.9, 3.0),
            (-9.2, 14.5, 3.6, 1.1),
        ]:
            add_box(bm, (hx, hy, 0.65), (sx, sy, 1.1), 7)

        # Iconic Wooden Mannequins around Nuketown!
        for mx, my, yaw in [
            (-8.5, 12.2, 0.3), (-11.8, 6.2, -0.4), (9.2, 3.0, 0.8),
            (11.6, -6.5, -0.5), (-28.5, 6.5, 0.2), (28.5, -6.5, -0.2),
        ]:
            add_mannequin(bm, mx, my, 0.12, yaw, 9, 10)

    props_mats = [M_SIGN_RED, M_CONCRETE, M_SIGN_GLOW, M_METAL_GREY, M_WOOD_CRATE, M_WOOD_DARK, M_PICKET, M_HEDGE, M_TRUNK, M_MANNEQUIN, M_GREEN_WALL]
    create_mesh_obj("Nuketown_Props-col", props_mats, build_props_and_fences)

    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(
        filepath=OUT_PATH,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )
    print(f"Exported Nuketown map to {OUT_PATH}")


if __name__ == "__main__":
    main()
