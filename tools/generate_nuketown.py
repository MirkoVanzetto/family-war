#!/usr/bin/env python3
"""
Full-scale proportioned 1950s Low-Poly Nuketown generator for FAMILY WAR (v2).
Arena footprint: 124m x 84m inside perimeter fence (+ surrounding desert mesas & dunes).
House-to-house distance across cul-de-sac street: 42m.
Uses accurate sRGB-to-Linear material colors and Godot 4 glTF collision suffixes (-col / -colonly).

Run via: blender --background --python tools/generate_nuketown.py
"""
import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix

OUT_PATH = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/models/maps/nuketown.glb"
os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)


def _srgb_ch(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def srgb(rgba: tuple) -> tuple:
    return (_srgb_ch(rgba[0]), _srgb_ch(rgba[1]), _srgb_ch(rgba[2]), rgba[3] if len(rgba) > 3 else 1.0)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, rgba: tuple, roughness: float = 0.84, metallic: float = 0.0, emission: tuple = None, emission_strength: float = 2.2):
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


def add_cyl(bm, center, r1, r2, depth, segs=10, mat_idx=0, rot_euler=(0.0, 0.0, 0.0)):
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


def add_wall_with_opening(bm, p0, p1, z_bot, z_top, thick, open_t0, open_t1, open_zb, open_zt, mat_idx, trim_mat=None):
    dx = p1[0] - p0[0]
    dy = p1[1] - p0[1]
    length = math.hypot(dx, dy)
    ang = math.atan2(dy, dx)
    nx = dx / length
    ny = dy / length

    def seg(t_a, t_b, zb, zt, m_idx=mat_idx):
        if t_b <= t_a + 0.005 or zt <= zb + 0.005:
            return
        mid_t = 0.5 * (t_a + t_b) * length
        cx = p0[0] + nx * mid_t
        cy = p0[1] + ny * mid_t
        cz = 0.5 * (zb + zt)
        add_box(bm, (cx, cy, cz), ((t_b - t_a) * length, thick, zt - zb), m_idx, rot_euler=(0, 0, ang))

    seg(0.0, open_t0, z_bot, z_top)
    seg(open_t1, 1.0, z_bot, z_top)
    seg(open_t0, open_t1, z_bot, open_zb)
    seg(open_t0, open_t1, open_zt, z_top)
    if trim_mat is not None:
        seg(open_t0, open_t1, max(z_bot, open_zb - 0.12), open_zb, trim_mat)
        seg(open_t0, open_t1, open_zt, min(z_top, open_zt + 0.12), trim_mat)


def add_crate(bm, x, y, z, size=1.6, yaw=0.0, mat_wood=0, mat_trim=1):
    r = (0, 0, yaw)
    add_box(bm, (x, y, z + size * 0.5), (size, size, size), mat_wood, r)
    add_box(bm, (x, y, z + size * 0.5), (size + 0.05, size * 0.16, size * 0.94), mat_trim, r)
    add_box(bm, (x, y, z + size * 0.5), (size * 0.16, size + 0.05, size * 0.94), mat_trim, r)


def add_blocky_tree(bm, x, y, z=0.0, scale=1.0, mat_trunk=0, mat_leaf=1):
    add_box(bm, (x, y, z + 1.8 * scale), (0.68 * scale, 0.68 * scale, 3.6 * scale), mat_trunk)
    add_box(bm, (x, y, z + 4.3 * scale), (3.4 * scale, 3.4 * scale, 2.4 * scale), mat_leaf)
    add_box(bm, (x + 0.45 * scale, y - 0.35 * scale, z + 5.9 * scale), (2.2 * scale, 2.2 * scale, 1.6 * scale), mat_leaf)


def add_mannequin(bm, x, y, z=0.0, yaw=0.0, mat_body=0, mat_shirt=1):
    r = (0.0, 0.0, yaw)
    add_box(bm, (x - 0.15 * math.cos(yaw), y - 0.15 * math.sin(yaw), z + 0.45), (0.15, 0.15, 0.90), mat_body, r)
    add_box(bm, (x + 0.15 * math.cos(yaw), y + 0.15 * math.sin(yaw), z + 0.45), (0.15, 0.15, 0.90), mat_body, r)
    add_box(bm, (x, y, z + 1.18), (0.42, 0.24, 0.60), mat_shirt, r)
    add_box(bm, (x - 0.29 * math.cos(yaw), y - 0.29 * math.sin(yaw), z + 1.18), (0.12, 0.12, 0.55), mat_body, r)
    add_box(bm, (x + 0.29 * math.cos(yaw), y + 0.29 * math.sin(yaw), z + 1.18), (0.12, 0.12, 0.55), mat_body, r)
    add_box(bm, (x, y, z + 1.64), (0.26, 0.26, 0.28), mat_body, r)


def add_retro_car(bm, x, y, yaw, body_mat, roof_mat, metal_mat, tire_mat):
    """1950s suburban sedan for flanking cover (~4.8m long x 2.0m wide x 1.55m tall)."""
    c, s = math.cos(yaw), math.sin(yaw)

    def pt(lx, ly, lz):
        return (x + lx * c - ly * s, y + lx * s + ly * c, lz)

    r = (0, 0, yaw)
    add_box(bm, pt(0, 0, 0.68), (2.05, 4.90, 0.72), body_mat, r)       # lower body
    add_box(bm, pt(0, -0.15, 1.28), (1.78, 2.35, 0.56), roof_mat, r)   # cabin roof
    add_box(bm, pt(0, 2.48, 0.45), (2.10, 0.18, 0.22), metal_mat, r)   # front chrome bumper
    add_box(bm, pt(0, -2.48, 0.45), (2.10, 0.18, 0.22), metal_mat, r)  # rear chrome bumper
    for wx in (-0.98, 0.98):
        for wy in (-1.48, 1.52):
            add_cyl(bm, pt(wx, wy, 0.38), 0.38, 0.38, 0.28, 10, tire_mat, rot_euler=(0, math.pi / 2, yaw))


def main():
    reset_scene()

    # Faithful sRGB Palette matching Gemini_Generated_Image_kcwgankcwgankcwg.jpg
    M_SAND = make_mat("Sand", (0.80, 0.65, 0.46, 1.0), 0.95)
    M_DUNE = make_mat("Dune", (0.74, 0.59, 0.41, 1.0), 0.96)
    M_ASPHALT = make_mat("Asphalt", (0.24, 0.23, 0.22, 1.0), 0.92)
    M_STRIPE = make_mat("RoadStripe", (0.92, 0.76, 0.14, 1.0), 0.72)
    M_SIDEWALK = make_mat("Sidewalk", (0.75, 0.73, 0.70, 1.0), 0.88)
    M_GRASS = make_mat("Grass", (0.37, 0.50, 0.22, 1.0), 0.90)
    M_HEDGE = make_mat("Hedge", (0.24, 0.38, 0.15, 1.0), 0.88)
    M_PICKET = make_mat("WhiteFence", (0.91, 0.90, 0.87, 1.0), 0.76)

    M_GREEN_WALL = make_mat("GreenHouseWall", (0.38, 0.57, 0.42, 1.0), 0.80)
    M_YELLOW_WALL = make_mat("YellowHouseWall", (0.88, 0.73, 0.30, 1.0), 0.80)
    M_CONCRETE = make_mat("ConcreteTrim", (0.82, 0.82, 0.80, 1.0), 0.78)
    M_ROOF_DARK = make_mat("RoofDark", (0.30, 0.31, 0.33, 1.0), 0.85)
    M_BRICK = make_mat("Brick", (0.60, 0.30, 0.21, 1.0), 0.88)
    M_FLOOR_WOOD = make_mat("FloorWood", (0.58, 0.41, 0.26, 1.0), 0.78)
    M_FURNITURE = make_mat("FurnitureTeal", (0.25, 0.45, 0.48, 1.0), 0.78)

    M_BUS_YELLOW = make_mat("BusYellow", (0.93, 0.69, 0.12, 1.0), 0.52)
    M_TRUCK_WHITE = make_mat("TruckWhite", (0.89, 0.88, 0.86, 1.0), 0.62)
    M_CAR_TEAL = make_mat("CarTeal", (0.20, 0.60, 0.62, 1.0), 0.35, 0.2)
    M_CAR_RED = make_mat("CarRed", (0.78, 0.20, 0.18, 1.0), 0.35, 0.2)
    M_METAL_GREY = make_mat("MetalGrey", (0.48, 0.50, 0.53, 1.0), 0.42, 0.55)
    M_TIRE_BLACK = make_mat("TireBlack", (0.11, 0.11, 0.12, 1.0), 0.85)
    M_TAIL_RED = make_mat("TailRed", (0.88, 0.14, 0.12, 1.0), 0.35)

    M_SIGN_RED = make_mat("SignRed", (0.66, 0.21, 0.16, 1.0), 0.72)
    M_SIGN_GLOW = make_mat("SignGlow", (0.98, 0.74, 0.18, 1.0), 0.35, 0.0, emission=(0.98, 0.74, 0.18, 1.0), emission_strength=2.8)
    M_WOOD_CRATE = make_mat("WoodCrate", (0.56, 0.38, 0.22, 1.0), 0.84)
    M_WOOD_DARK = make_mat("WoodDark", (0.36, 0.23, 0.13, 1.0), 0.88)
    M_TRUNK = make_mat("Trunk", (0.35, 0.22, 0.13, 1.0), 0.90)
    M_MANNEQUIN = make_mat("MannequinWood", (0.78, 0.61, 0.44, 1.0), 0.78)

    # ==========================================================================
    # 1. TERRAIN, WIDE STREET, SIDEWALKS, LAWNS & DISTANT DESERT DUNES
    # ==========================================================================
    def build_terrain(bm):
        # 0:Sand, 1:Dune, 2:Asphalt, 3:Sidewalk, 4:Grass
        add_box(bm, (0, 0, -0.5), (380, 380, 1.0), 0)
        # Wide 28m Central Street + Cul-de-Sac + 5m Sidewalks!
        add_box(bm, (0, 0, 0.04), (28.0, 84.0, 0.08), 2)
        add_box(bm, (-16.5, 0, 0.10), (5.0, 84.0, 0.20), 3)
        add_box(bm, (16.5, 0, 0.10), (5.0, 84.0, 0.20), 3)
        # Spacious Green Lawns around both houses & backyards
        add_box(bm, (-40.0, 0, 0.06), (42.0, 56.0, 0.12), 4)
        add_box(bm, (40.0, 0, 0.06), (42.0, 56.0, 0.12), 4)
        # Gentle low-poly desert hills & mesas on the horizon (matching kcwgankcwgankcwg.jpg!)
        for dx, dy, sx, sy, sz, rot in [
            (-135, -110, 120, 80, 9.5, 0.25), (135, -115, 125, 85, 11.0, -0.2),
            (-140, 110, 115, 80, 8.5, -0.25), (140, 115, 120, 80, 9.5, 0.2),
            (0, -145, 220, 75, 10.5, 0.04), (0, 148, 220, 75, 9.0, -0.04),
        ]:
            add_box(bm, (dx, dy, sz * 0.32), (sx, sy, sz), 1, rot_euler=(0.08, -0.05, rot))

    create_mesh_obj("Nuketown_Terrain-col", [M_SAND, M_DUNE, M_ASPHALT, M_SIDEWALK, M_GRASS], build_terrain)

    def build_stripes(bm):
        for y in range(-38, 40, 6):
            add_box(bm, (0, y, 0.088), (0.48, 3.2, 0.015), 0)

    create_mesh_obj("Road_Stripes", [M_STRIPE], build_stripes)

    # ==========================================================================
    # 2. FULL-SCALE 2-STORY GREEN HOUSE (West, X=-41..-21) & YELLOW HOUSE (East, X=+21..+41)
    # ==========================================================================
    def build_house(bm, is_green: bool):
        # Materials: 0:Wall, 1:Concrete, 2:RoofDark, 3:Brick, 4:FloorWood, 5:FurnitureTeal
        side = -1.0 if is_green else 1.0
        x_front = -21.0 if is_green else 21.0   # street-facing wall (42m apart!)
        x_back = -41.0 if is_green else 41.0    # backyard-facing wall (20m house depth!)
        x_mid = 0.5 * (x_front + x_back)        # -31.0 or +31.0
        y_s = -12.0
        y_n = 12.0                              # 24m house width!

        # 1st Floor Slab (Z=0.18) & Porch Slab
        add_box(bm, (x_mid, 0, 0.15), (20.4, 24.4, 0.18), 4)
        porch_x = x_front - side * 1.6          # -19.4 or +19.4 (sticks toward street!)
        add_box(bm, (porch_x, 0, 0.14), (3.2, 8.5, 0.16), 1)
        add_box(bm, (porch_x, 0, 4.45), (3.4, 8.8, 0.25), 1)  # front porch roof / 2F sniper balcony!
        for py in (-3.9, 3.9):
            add_box(bm, (x_front - side * 2.8, py, 2.3), (0.28, 0.28, 4.2), 1)  # porch columns
        # Low balcony railing on 2F sniper deck (0.88m tall so you can crouch or shoot over!)
        add_box(bm, (x_front - side * 3.1, 0, 5.0), (0.22, 8.6, 0.88), 1)

        # 2nd Floor Slab (Z=4.55, leaving spacious 9m x 4.2m stairwell at Y = -12.0..-7.6, X = x_back..x_mid!)
        add_box(bm, (x_mid, 2.2, 4.55), (20.4, 19.6, 0.28), 4)  # Y = -7.6 .. +12.0 full width
        x_front_half = 0.5 * (x_front + x_mid)
        add_box(bm, (x_front_half, -9.8, 4.55), (10.2, 4.5, 0.28), 4)  # front half next to stairs

        # 1st Floor Exterior Walls (Z = 0.24 .. 4.45 -> 4.2m clear ceiling height!)
        # Street Wall: Wide Front Doorway (Y = -1.6 .. +1.6 -> t = 0.43..0.57) + Living Room Window (t = 0.15..0.32)
        add_wall_with_opening(bm, (x_front, y_s), (x_front, 0.0), 0.24, 4.45, 0.50, 0.25, 0.62, 1.35, 3.2, 0, 1)
        add_wall_with_opening(bm, (x_front, 0.0), (x_front, y_n), 0.24, 4.45, 0.50, 0.0, 0.24, 0.24, 3.35, 0, 1)
        # Back Wall: Wide Patio Doorway to Backyard (t = 0.45..0.68)
        add_wall_with_opening(bm, (x_back, y_s), (x_back, y_n), 0.24, 4.45, 0.50, 0.45, 0.68, 0.24, 3.35, 0, 1)
        # North Wall: Wide Interior Doorway into Brick Garage (t = 0.35..0.58)
        add_wall_with_opening(bm, (x_back, y_n), (x_front, y_n), 0.24, 4.45, 0.50, 0.35, 0.58, 0.24, 3.35, 0, 1)
        # South Wall: Window overlooking south flank
        add_wall_with_opening(bm, (x_back, y_s), (x_front, y_s), 0.24, 4.45, 0.50, 0.32, 0.64, 1.35, 3.2, 0, 1)

        # Interior 1F Living Room Tactical Cover (kitchen counter + sofa + partial divider wall)
        add_box(bm, (x_mid + side * 1.5, 3.8, 1.65), (0.50, 6.2, 2.8), 1)           # hallway divider
        add_box(bm, (x_mid - side * 3.2, -3.5, 0.72), (1.4, 3.6, 0.95), 5)          # 1950s teal sofa
        add_box(bm, (x_mid + side * 4.5, 5.5, 0.75), (1.6, 4.2, 1.05), 4)           # kitchen island counter

        # 2nd Floor Exterior Walls (Z = 4.68 .. 8.85 -> 4.15m clear ceiling height!)
        # Street Wall: Wide Sniper Window + Doorway out onto 2F Porch Balcony! (t = 0.30..0.70, Z = 4.68..7.85 or sill)
        # Left half of opening is crouchable sniper sill (Z=5.55..7.7), center has balcony doorway (Z=4.68..7.7)!
        add_wall_with_opening(bm, (x_front, y_s), (x_front, 0.0), 4.68, 8.85, 0.50, 0.58, 0.98, 5.58, 7.75, 0, 1)
        add_wall_with_opening(bm, (x_front, 0.0), (x_front, y_n), 4.68, 8.85, 0.50, 0.02, 0.32, 4.68, 7.75, 0, 1)
        # Back Wall: Wide Backyard Overlook Sniper Window (t = 0.34..0.68, Z = 5.58..7.75)
        add_wall_with_opening(bm, (x_back, y_s), (x_back, y_n), 4.68, 8.85, 0.50, 0.34, 0.68, 5.58, 7.75, 0, 1)
        # Side Walls 2F
        add_box(bm, (x_mid, y_s, 6.76), (20.4, 0.50, 4.18), 0)
        add_box(bm, (x_mid, y_n, 6.76), (20.4, 0.50, 4.18), 0)
        # Upstairs interior cover (desk / bed)
        add_box(bm, (x_mid, 5.5, 5.15), (2.8, 2.2, 0.85), 5)

        # Roof Architecture (faithful to kcwgankcwgankcwg.jpg!)
        if is_green:
            add_box(bm, (x_mid, 0, 9.05), (21.6, 25.6, 0.42), 1)
            add_box(bm, (x_mid, 0, 9.35), (20.4, 24.4, 0.22), 2)
            add_box(bm, (x_mid + 3.0, -5.5, 10.4), (1.8, 1.8, 2.2), 3)  # brick chimney
            add_box(bm, (x_mid - 3.5, y_n + 0.65, 6.2), (1.6, 1.0, 1.3), 1)  # wall AC unit
        else:
            add_box(bm, (x_mid, 0, 9.00), (21.6, 25.6, 0.34), 1)
            add_box(bm, (x_mid - 5.2, 0, 10.45), (11.4, 25.4, 0.38), 2, rot_euler=(0, -0.32, 0))
            add_box(bm, (x_mid + 5.2, 0, 10.45), (11.4, 25.4, 0.38), 2, rot_euler=(0, 0.32, 0))
            for gy in (y_s + 0.25, y_n - 0.25):
                add_box(bm, (x_mid, gy, 9.55), (14.2, 0.48, 0.95), 0)
                add_box(bm, (x_mid, gy, 10.35), (8.2, 0.48, 0.85), 0)
                add_box(bm, (x_mid, gy, 11.00), (3.2, 0.48, 0.65), 0)

        # Spacious Brick Garage attached on North side (Y = +12.0 .. +22.5 -> 10.5m x 11m!)
        gx_in = x_mid - side * 4.5   # -26.5 or +26.5
        gx_out = x_mid + side * 6.5  # -37.5 or +37.5
        gx_c = 0.5 * (gx_in + gx_out)
        add_box(bm, (gx_c, 17.25, 0.15), (11.2, 10.6, 0.18), 1)  # garage floor
        add_box(bm, (gx_c, 17.25, 4.45), (11.6, 11.0, 0.32), 2)  # garage roof
        add_box(bm, (gx_out, 17.25, 2.30), (0.50, 10.5, 4.30), 3)  # outer brick wall
        # Wide open garage bay facing street!
        add_wall_with_opening(bm, (gx_in, 12.0), (gx_in, 22.5), 0.24, 4.35, 0.50, 0.16, 0.84, 0.24, 3.45, 3, 1)
        # North exit door to north side-yard!
        add_wall_with_opening(bm, (gx_out, 22.5), (gx_in, 22.5), 0.24, 4.35, 0.50, 0.28, 0.72, 0.24, 3.35, 3, 1)

    def build_stairs_visual(bm, is_green: bool):
        x_s = -39.2 if is_green else 39.2
        x_e = -31.2 if is_green else 31.2
        steps = 15
        for i in range(steps):
            t = (i + 0.5) / steps
            sx = x_s + (x_e - x_s) * t
            sz = 0.24 + 4.35 * t
            add_box(bm, (sx, -9.8, sz * 0.5 + 0.12), (0.62, 3.8, sz), 0)

    def build_stair_ramp_col(bm, is_green: bool):
        x_s = -39.6 if is_green else 39.6
        x_e = -30.8 if is_green else 30.8
        cx = 0.5 * (x_s + x_e)
        dx = abs(x_e - x_s)
        dz = 4.55
        hyp = math.hypot(dx, dz)
        ang = math.atan2(dz, dx) * (-1.0 if is_green else 1.0)
        add_box(bm, (cx, -9.8, 2.40), (hyp, 3.9, 0.28), 0, rot_euler=(0, ang, 0))

    house_mats_g = [M_GREEN_WALL, M_CONCRETE, M_ROOF_DARK, M_BRICK, M_FLOOR_WOOD, M_FURNITURE]
    house_mats_y = [M_YELLOW_WALL, M_CONCRETE, M_ROOF_DARK, M_BRICK, M_FLOOR_WOOD, M_FURNITURE]

    create_mesh_obj("GreenHouse-col", house_mats_g, lambda bm: build_house(bm, True))
    create_mesh_obj("GreenHouse_Stairs", [M_FLOOR_WOOD], lambda bm: build_stairs_visual(bm, True))
    create_mesh_obj("GreenHouse_StairRamp-colonly", [M_CONCRETE], lambda bm: build_stair_ramp_col(bm, True))

    create_mesh_obj("YellowHouse-col", house_mats_y, lambda bm: build_house(bm, False))
    create_mesh_obj("YellowHouse_Stairs", [M_FLOOR_WOOD], lambda bm: build_stairs_visual(bm, False))
    create_mesh_obj("YellowHouse_StairRamp-colonly", [M_CONCRETE], lambda bm: build_stair_ramp_col(bm, False))

    # ==========================================================================
    # 3. FULL-SCALE YELLOW SCHOOL BUS (Walk-through!) & WHITE MOVING TRUCK + RETRO CARS
    # ==========================================================================
    def build_school_bus(bm):
        # 0:BusYellow, 1:TireBlack, 2:MetalGrey, 3:TailRed
        bx, by = -4.2, 4.5
        # Spacious 3.4m wide x 13.5m long School Bus!
        add_box(bm, (bx, by, 0.52), (3.4, 13.5, 0.24), 2)         # floor deck
        add_box(bm, (bx, by + 7.9, 1.25), (3.1, 2.4, 1.55), 0)    # front hood
        add_box(bm, (bx, by + 9.15, 1.15), (2.4, 0.14, 1.05), 2)  # chrome grille
        add_box(bm, (bx, by + 0.1, 3.45), (3.45, 13.7, 0.28), 0)  # roof (2.8m interior headroom!)
        # Left wall with shoot-through window openings
        add_box(bm, (bx - 1.62, by, 1.25), (0.20, 13.5, 1.35), 0)
        for wy in (-6.4, -3.8, -1.2, 1.4, 4.0, 6.4):
            add_box(bm, (bx - 1.62, by + wy, 2.65), (0.20, 0.42, 1.45), 0)
        # Right wall with wide open front passenger doorway (by + 4.8..6.6)!
        add_box(bm, (bx + 1.62, by - 1.2, 1.25), (0.20, 11.0, 1.35), 0)
        for wy in (-6.4, -3.8, -1.2, 1.4, 3.8):
            add_box(bm, (bx + 1.62, by + wy, 2.65), (0.20, 0.42, 1.45), 0)
        # Rear wall with wide open walk-through door (1.7m wide)!
        add_box(bm, (bx - 1.25, by - 6.68, 2.0), (0.85, 0.22, 2.75), 0)
        add_box(bm, (bx + 1.25, by - 6.68, 2.0), (0.85, 0.22, 2.75), 0)
        add_box(bm, (bx, by - 6.68, 3.15), (1.75, 0.22, 0.55), 0)
        # Front windshield header
        add_box(bm, (bx, by + 6.68, 3.05), (3.3, 0.25, 0.75), 0)
        # Wheels
        for wx in (-1.65, 1.65):
            for wy in (-4.4, 5.6):
                add_cyl(bm, (bx + wx, by + wy, 0.56), 0.56, 0.56, 0.42, 12, 1, rot_euler=(0, math.pi / 2, 0))

    create_mesh_obj("SchoolBus-col", [M_BUS_YELLOW, M_TIRE_BLACK, M_METAL_GREY, M_TAIL_RED], build_school_bus)

    def build_bus_ramps(bm):
        add_box(bm, (-4.2, -2.9, 0.28), (1.8, 1.8, 0.18), 0, rot_euler=(0.32, 0, 0))
        add_box(bm, (-2.0, 9.8, 0.28), (1.8, 1.9, 0.18), 0, rot_euler=(0, -0.32, 0))

    create_mesh_obj("SchoolBus_Ramps-colonly", [M_METAL_GREY], build_bus_ramps)

    def build_moving_truck(bm):
        # 0:TruckWhite, 1:MetalGrey, 2:TireBlack, 3:TailRed, 4:FloorWood
        tx, ty = 4.8, -4.5
        # Walk-in open-back Moving Box Truck (3.3m wide x 9.6m box + 3.0m cab + loading ramp!)
        add_box(bm, (tx, ty - 0.8, 0.75), (3.3, 9.6, 0.25), 4)    # cargo floor
        add_box(bm, (tx, ty - 0.8, 3.65), (3.35, 9.6, 0.25), 0)   # cargo roof
        add_box(bm, (tx - 1.58, ty - 0.8, 2.2), (0.20, 9.6, 2.75), 0)  # left wall
        add_box(bm, (tx + 1.58, ty - 0.8, 2.2), (0.20, 9.6, 2.75), 0)  # right wall
        add_box(bm, (tx, ty + 3.92, 2.2), (3.3, 0.22, 2.75), 0)        # front bulkhead
        # Rear loading ramp into truck cargo bay!
        add_box(bm, (tx, ty - 6.8, 0.40), (2.8, 2.6, 0.16), 1, rot_euler=(0.30, 0, 0))
        # Truck Cab (+Y)
        add_box(bm, (tx, ty + 5.6, 1.65), (3.0, 3.0, 2.35), 1)
        add_box(bm, (tx, ty + 6.4, 2.30), (2.7, 1.5, 0.95), 2)
        for wx in (-1.58, 1.58):
            for wy in (-3.6, -0.4, 5.6):
                add_cyl(bm, (tx + wx, ty + wy, 0.56), 0.56, 0.56, 0.42, 12, 2, rot_euler=(0, math.pi / 2, 0))

    create_mesh_obj("WhiteTruck-col", [M_TRUCK_WHITE, M_METAL_GREY, M_TIRE_BLACK, M_TAIL_RED, M_FLOOR_WOOD], build_moving_truck)

    def build_flank_cars(bm):
        # 0:CarTeal, 1:CarRed, 2:TruckWhite, 3:MetalGrey, 4:TireBlack
        add_retro_car(bm, 1.8, -21.5, 0.22, 0, 2, 3, 4)
        add_retro_car(bm, -2.5, 22.0, -0.25, 1, 2, 3, 4)

    create_mesh_obj("RetroCars-col", [M_CAR_TEAL, M_CAR_RED, M_TRUCK_WHITE, M_METAL_GREY, M_TIRE_BLACK], build_flank_cars)

    # ==========================================================================
    # 4. NUKETOWN SIGN, WATER TOWER, BACKYARD SHEDS, FENCES, CRATES, TREES, MANNEQUINS
    # ==========================================================================
    def build_props_and_fences(bm):
        # 0:SignRed, 1:Concrete, 2:SignGlow, 3:MetalGrey, 4:WoodCrate, 5:WoodDark, 6:WhiteFence, 7:Hedge, 8:Trunk, 9:Mannequin, 10:GreenWall
        # Iconic NUKETOWN Sign (-15.5, +25.5)
        sx, sy = -15.5, 25.5
        add_box(bm, (sx, sy, 0.85), (5.4, 1.0, 1.7), 3)
        add_box(bm, (sx, sy + 0.53, 0.85), (4.6, 0.10, 0.85), 2)   # glowing 861786 counter
        add_box(bm, (sx, sy, 2.65), (6.6, 0.58, 1.95), 0)          # red arrow board
        add_box(bm, (sx, sy + 0.31, 2.65), (6.2, 0.08, 1.65), 1)   # white inner trim
        add_box(bm, (sx, sy + 0.36, 2.65), (5.8, 0.08, 1.35), 0)   # red letter face
        add_box(bm, (sx + 3.7, sy, 2.65), (1.4, 0.55, 1.4), 0, rot_euler=(0, math.pi / 4, 0))
        add_box(bm, (sx, sy, 4.35), (2.0, 0.45, 1.7), 1)           # nuclear crest

        # Towering 24m Water Tower (+28.0, -31.0)
        wtx, wty = 28.0, -31.0
        for lx, ly in [(-2.6, -2.6), (2.6, -2.6), (-2.6, 2.6), (2.6, 2.6)]:
            add_box(bm, (wtx + lx * 0.72, wty + ly * 0.72, 8.8), (0.45, 0.45, 17.8), 3, rot_euler=(ly * 0.04, -lx * 0.04, 0))
        add_box(bm, (wtx, wty, 6.5), (4.4, 4.4, 0.32), 3)
        add_box(bm, (wtx, wty, 12.5), (3.7, 3.7, 0.32), 3)
        add_cyl(bm, (wtx, wty, 20.2), 3.4, 3.4, 5.8, 12, 1)
        add_cyl(bm, (wtx, wty, 24.1), 3.7, 0.15, 2.2, 12, 1)

        # Backyard Spawn Cover Sheds (protect team spawns from cross-map sightlines!)
        add_box(bm, (-52.0, -9.0, 1.75), (4.6, 5.6, 3.5), 4)
        add_box(bm, (-52.0, -9.0, 3.65), (5.2, 6.2, 0.35), 5)
        add_box(bm, (52.0, 9.0, 1.75), (4.6, 5.6, 3.5), 4)
        add_box(bm, (52.0, 9.0, 3.65), (5.2, 6.2, 0.35), 5)

        # White Picket Fences around yards (with wide flanking gaps!)
        for fy in (-24.5, 24.5):
            add_box(bm, (-35.0, fy, 0.85), (22.0, 0.30, 1.65), 6)
            add_box(bm, (35.0, fy, 0.85), (22.0, 0.30, 1.65), 6)
        for side_x in (-18.5, 18.5):
            add_box(bm, (side_x, -18.0, 0.85), (0.30, 10.5, 1.65), 6)
            add_box(bm, (side_x, 14.0, 0.85), (0.30, 9.0, 1.65), 6)

        # Outer Arena Boundary Fence (124m x 84m!)
        add_box(bm, (0, -42.0, 2.2), (124.8, 0.5, 4.4), 3)
        add_box(bm, (0, 42.0, 2.2), (124.8, 0.5, 4.4), 3)
        add_box(bm, (-62.0, 0, 2.2), (0.5, 84.5, 4.4), 3)
        add_box(bm, (62.0, 0, 2.2), (0.5, 84.5, 4.4), 3)

        # Tactical Wooden Crates & Jump-ups across Street, Sidewalks & Backyards
        crates = [
            (-15.2, -9.0, 0.0, 1.8, 0.1), (-15.2, -9.0, 1.8, 1.4, 0.3),
            (15.2, 9.0, 0.0, 1.8, -0.1), (15.2, 11.0, 0.0, 1.5, 0.2),
            (-47.5, 3.5, 0.0, 1.9, 0.15), (-47.5, 5.6, 0.0, 1.6, -0.1), (-47.5, 4.4, 1.9, 1.4, 0.0),
            (47.5, -3.5, 0.0, 1.9, -0.15), (47.5, -5.6, 0.0, 1.6, 0.1), (47.5, -4.4, 1.9, 1.4, 0.0),
            (-9.5, -16.5, 0.0, 1.7, 0.25), (9.5, 15.5, 0.0, 1.7, -0.2),
            (0.5, -12.5, 0.0, 1.6, 0.4), (-1.2, 14.5, 0.0, 1.6, -0.3),
        ]
        for cx, cy, cz, cs, cyaw in crates:
            add_crate(bm, cx, cy, cz, cs, cyaw, 4, 5)

        # Blocky Trees & Sculpted Hedges
        for tx, ty, ts in [
            (-23.0, 30.0, 1.15), (24.0, 28.0, 1.1), (-54.0, -28.0, 1.25),
            (53.0, -27.0, 1.2), (-53.0, 26.0, 1.15), (54.0, 27.0, 1.2),
            (-24.0, -29.0, 1.05), (22.0, -28.0, 1.0),
        ]:
            add_blocky_tree(bm, tx, ty, 0.0, ts, 8, 7)

        for hx, hy, sx, sy in [
            (-19.8, -6.5, 1.3, 4.8), (-19.8, 6.5, 1.3, 4.8),
            (19.8, -6.5, 1.3, 4.8), (19.8, 6.5, 1.3, 4.8),
            (-15.5, 22.8, 5.4, 1.5),
        ]:
            add_box(bm, (hx, hy, 0.78), (sx, sy, 1.35), 7)

        # Streetlights along Sidewalks
        for lx in (-14.6, 14.6):
            for ly in (-28.0, 0.0, 28.0):
                add_cyl(bm, (lx, ly, 3.6), 0.12, 0.09, 7.2, 8, 3)
                arm_dir = 1.0 if lx < 0 else -1.0
                add_box(bm, (lx + arm_dir * 0.9, ly, 7.1), (1.9, 0.14, 0.14), 3)
                add_box(bm, (lx + arm_dir * 1.7, ly, 6.95), (0.55, 0.35, 0.18), 2)

        # Nuketown Mannequins
        for mx, my, yaw in [
            (-13.8, 19.5, 0.3), (-17.5, 9.5, -0.4), (15.5, 4.5, 0.8),
            (17.5, -10.5, -0.5), (-45.5, 11.5, 0.2), (45.5, -11.5, -0.2),
            (-45.0, -16.0, 0.6), (45.0, 16.0, -0.6),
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
    print(f"Exported Full-Scale Nuketown v2 to {OUT_PATH}")


if __name__ == "__main__":
    main()
