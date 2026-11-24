#!/usr/bin/env python3
"""
Full-scale Stylish 1950s Low-Poly Nuketown generator for FAMILY WAR (v3).
- Arena footprint: 124m x 84m inside perimeter fence (+ desert mesas, boulders & saguaro cacti).
- 100% ZERO-CLIP solid watertight wedge colliders + partition walls & upstairs banisters on all house stairs & vehicle ramps.
- Rich 1950s architectural & prop styling (window frames & shutters, checkered kitchen tiles, glowing interior ceiling lamps,
  retro TV, mailboxes, fire hydrants, flowerbeds, fallout shelter hatches, patio umbrellas, detailed bus/truck/cars & Nuketown sign).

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


def make_mat(name: str, rgba: tuple, roughness: float = 0.82, metallic: float = 0.0, emission: tuple = None, emission_strength: float = 2.4):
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


def add_solid_ramp_x(bm, x_foot: float, x_top: float, y0: float, y1: float, z_base: float, z_foot: float, z_top: float, mat_idx: int = 0):
    """
    Creates a 100% solid, closed watertight prism ramp rising along X from (x_foot, z_foot) to (x_top, z_top)
    with solid foundation down to z_base. Impossible to clip underneath or inside!
    """
    # 4 profile points in (X, Z) extruded from y0 to y1
    pts_xz = [
        (x_foot, z_base),
        (x_top, z_base),
        (x_top, z_top),
        (x_foot, z_foot),
    ]
    v_a = [bm.verts.new((px, y0, pz)) for (px, pz) in pts_xz]
    v_b = [bm.verts.new((px, y1, pz)) for (px, pz) in pts_xz]
    faces = [
        bm.faces.new(v_a),
        bm.faces.new(list(reversed(v_b))),
    ]
    for i in range(4):
        inext = (i + 1) % 4
        faces.append(bm.faces.new((v_a[i], v_a[inext], v_b[inext], v_b[i])))
    for f in faces:
        f.material_index = mat_idx
        f.smooth = False


def add_solid_ramp_y(bm, x0: float, x1: float, y_foot: float, y_top: float, z_base: float, z_foot: float, z_top: float, mat_idx: int = 0):
    """Solid closed prism ramp rising along Y from (y_foot, z_foot) to (y_top, z_top)."""
    pts_yz = [
        (y_foot, z_base),
        (y_top, z_base),
        (y_top, z_top),
        (y_foot, z_foot),
    ]
    v_a = [bm.verts.new((x0, py, pz)) for (py, pz) in pts_yz]
    v_b = [bm.verts.new((x1, py, pz)) for (py, pz) in pts_yz]
    faces = [
        bm.faces.new(v_a),
        bm.faces.new(list(reversed(v_b))),
    ]
    for i in range(4):
        inext = (i + 1) % 4
        faces.append(bm.faces.new((v_a[i], v_a[inext], v_b[inext], v_b[i])))
    for f in faces:
        f.material_index = mat_idx
        f.smooth = False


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


def add_wall_with_opening(bm, p0, p1, z_bot, z_top, thick, open_t0, open_t1, open_zb, open_zt, mat_idx, trim_mat=None, shutter_mat=None):
    dx = p1[0] - p0[0]
    dy = p1[1] - p0[1]
    length = math.hypot(dx, dy)
    ang = math.atan2(dy, dx)
    nx = dx / length
    ny = dy / length

    def seg(t_a, t_b, zb, zt, m_idx=mat_idx, extra_thick=0.0):
        if t_b <= t_a + 0.005 or zt <= zb + 0.005:
            return
        mid_t = 0.5 * (t_a + t_b) * length
        cx = p0[0] + nx * mid_t
        cy = p0[1] + ny * mid_t
        cz = 0.5 * (zb + zt)
        add_box(bm, (cx, cy, cz), ((t_b - t_a) * length, thick + extra_thick, zt - zb), m_idx, rot_euler=(0, 0, ang))

    seg(0.0, open_t0, z_bot, z_top)
    seg(open_t1, 1.0, z_bot, z_top)
    seg(open_t0, open_t1, z_bot, open_zb)
    seg(open_t0, open_t1, open_zt, z_top)
    if trim_mat is not None:
        # Crisp white window/door sill, header, and side jambs!
        if open_zb > z_bot + 0.2:
            seg(max(0.0, open_t0 - 0.015), min(1.0, open_t1 + 0.015), open_zb - 0.14, open_zb, trim_mat, 0.08)
        seg(max(0.0, open_t0 - 0.015), min(1.0, open_t1 + 0.015), open_zt, min(z_top, open_zt + 0.15), trim_mat, 0.08)
        seg(max(0.0, open_t0 - 0.014), open_t0, open_zb, open_zt, trim_mat, 0.06)
        seg(open_t1, min(1.0, open_t1 + 0.014), open_zb, open_zt, trim_mat, 0.06)
    if shutter_mat is not None and open_zb > z_bot + 0.4:
        if open_t0 >= 0.06:
            seg(open_t0 - 0.055, open_t0 - 0.016, open_zb + 0.05, open_zt - 0.05, shutter_mat, 0.07)
        if open_t1 <= 0.94:
            seg(open_t1 + 0.016, open_t1 + 0.055, open_zb + 0.05, open_zt - 0.05, shutter_mat, 0.07)


def add_crate(bm, x, y, z, size=1.6, yaw=0.0, mat_wood=0, mat_trim=1):
    r = (0, 0, yaw)
    add_box(bm, (x, y, z + size * 0.5), (size, size, size), mat_wood, r)
    add_box(bm, (x, y, z + size * 0.5), (size + 0.05, size * 0.16, size * 0.94), mat_trim, r)
    add_box(bm, (x, y, z + size * 0.5), (size * 0.16, size + 0.05, size * 0.94), mat_trim, r)


def add_blocky_tree(bm, x, y, z=0.0, scale=1.0, mat_trunk=0, mat_leaf=1):
    add_box(bm, (x, y, z + 1.8 * scale), (0.68 * scale, 0.68 * scale, 3.6 * scale), mat_trunk)
    add_box(bm, (x, y, z + 4.3 * scale), (3.5 * scale, 3.5 * scale, 2.4 * scale), mat_leaf)
    add_box(bm, (x + 0.45 * scale, y - 0.35 * scale, z + 5.9 * scale), (2.3 * scale, 2.3 * scale, 1.65 * scale), mat_leaf)
    add_box(bm, (x - 0.55 * scale, y + 0.45 * scale, z + 5.1 * scale), (1.9 * scale, 1.9 * scale, 1.35 * scale), mat_leaf)


def add_saguaro_cactus(bm, x, y, z=0.0, scale=1.0, mat_idx=0):
    add_box(bm, (x, y, z + 2.1 * scale), (0.55 * scale, 0.55 * scale, 4.2 * scale), mat_idx)
    add_box(bm, (x - 0.55 * scale, y, z + 2.2 * scale), (0.75 * scale, 0.42 * scale, 0.42 * scale), mat_idx)
    add_box(bm, (x - 0.82 * scale, y, z + 2.9 * scale), (0.42 * scale, 0.42 * scale, 1.55 * scale), mat_idx)
    add_box(bm, (x + 0.52 * scale, y, z + 1.7 * scale), (0.70 * scale, 0.42 * scale, 0.42 * scale), mat_idx)
    add_box(bm, (x + 0.78 * scale, y, z + 2.35 * scale), (0.42 * scale, 0.42 * scale, 1.35 * scale), mat_idx)


def add_mannequin(bm, x, y, z=0.0, yaw=0.0, mat_body=0, mat_shirt=1):
    r = (0.0, 0.0, yaw)
    add_box(bm, (x - 0.15 * math.cos(yaw), y - 0.15 * math.sin(yaw), z + 0.45), (0.15, 0.15, 0.90), mat_body, r)
    add_box(bm, (x + 0.15 * math.cos(yaw), y + 0.15 * math.sin(yaw), z + 0.45), (0.15, 0.15, 0.90), mat_body, r)
    add_box(bm, (x, y, z + 1.18), (0.42, 0.24, 0.60), mat_shirt, r)
    add_box(bm, (x - 0.29 * math.cos(yaw), y - 0.29 * math.sin(yaw), z + 1.18), (0.12, 0.12, 0.55), mat_body, r)
    add_box(bm, (x + 0.29 * math.cos(yaw), y + 0.29 * math.sin(yaw), z + 1.18), (0.12, 0.12, 0.55), mat_body, r)
    add_box(bm, (x, y, z + 1.64), (0.26, 0.26, 0.28), mat_body, r)


def add_retro_car(bm, x, y, yaw, body_mat, roof_mat, metal_mat, tire_mat, glass_mat, tail_mat):
    """Stylish 1950s Bel-Air / Cadillac sedan (~5.0m long x 2.05m wide) with tailfins, chrome & whitewalls!"""
    c, s = math.cos(yaw), math.sin(yaw)

    def pt(lx, ly, lz):
        return (x + lx * c - ly * s, y + lx * s + ly * c, lz)

    r = (0, 0, yaw)
    add_box(bm, pt(0, 0, 0.68), (2.06, 4.96, 0.72), body_mat, r)
    # 1950s rear tailfins + chrome side spear!
    for sx in (-0.92, 0.92):
        add_box(bm, pt(sx, -1.85, 1.08), (0.16, 1.25, 0.26), body_mat, r)
    add_box(bm, pt(0, 0.0, 0.72), (2.10, 4.40, 0.08), roof_mat, r)
    # Two-tone cabin + dark wrap-around windshields
    add_box(bm, pt(0, -0.15, 1.30), (1.78, 2.38, 0.56), roof_mat, r)
    add_box(bm, pt(0, -0.15, 1.26), (1.82, 2.15, 0.38), glass_mat, r)
    # Chrome bumpers, grille, headlights & red taillights
    add_box(bm, pt(0, 2.52, 0.46), (2.12, 0.20, 0.24), metal_mat, r)
    add_box(bm, pt(0, 2.49, 0.68), (1.35, 0.10, 0.20), metal_mat, r)
    add_box(bm, pt(0, -2.52, 0.46), (2.12, 0.20, 0.24), metal_mat, r)
    for sx in (-0.74, 0.74):
        add_cyl(bm, pt(sx, 2.50, 0.76), 0.15, 0.15, 0.08, 8, roof_mat, rot_euler=(math.pi / 2, 0, yaw))
        add_box(bm, pt(sx, -2.50, 0.78), (0.22, 0.08, 0.18), tail_mat, r)
    for wx in (-0.98, 0.98):
        for wy in (-1.48, 1.52):
            add_cyl(bm, pt(wx, wy, 0.38), 0.39, 0.39, 0.28, 10, tire_mat, rot_euler=(0, math.pi / 2, yaw))
            add_cyl(bm, pt(wx + (0.12 if wx > 0 else -0.12), wy, 0.38), 0.24, 0.24, 0.07, 10, roof_mat, rot_euler=(0, math.pi / 2, yaw))


def main():
    reset_scene()

    # Vibrant Mid-Century 1950s Palette
    M_SAND = make_mat("Sand", (0.81, 0.66, 0.47, 1.0), 0.94)
    M_DUNE = make_mat("Dune", (0.74, 0.58, 0.40, 1.0), 0.96)
    M_ASPHALT = make_mat("Asphalt", (0.22, 0.22, 0.23, 1.0), 0.90)
    M_STRIPE = make_mat("RoadStripe", (0.95, 0.79, 0.15, 1.0), 0.68)
    M_SIDEWALK = make_mat("Sidewalk", (0.78, 0.76, 0.73, 1.0), 0.86)
    M_CURB = make_mat("CurbWhite", (0.88, 0.87, 0.84, 1.0), 0.80)
    M_GRASS = make_mat("Grass", (0.35, 0.52, 0.22, 1.0), 0.88)
    M_HEDGE = make_mat("Hedge", (0.22, 0.40, 0.15, 1.0), 0.86)
    M_PICKET = make_mat("WhiteFence", (0.93, 0.92, 0.90, 1.0), 0.72)

    M_GREEN_WALL = make_mat("GreenHouseWall", (0.36, 0.58, 0.43, 1.0), 0.78)
    M_GREEN_SHUTTER = make_mat("GreenShutter", (0.18, 0.34, 0.24, 1.0), 0.74)
    M_YELLOW_WALL = make_mat("YellowHouseWall", (0.90, 0.75, 0.30, 1.0), 0.78)
    M_YELLOW_SHUTTER = make_mat("TerraShutter", (0.58, 0.24, 0.17, 1.0), 0.74)
    M_CONCRETE = make_mat("ConcreteTrim", (0.90, 0.90, 0.88, 1.0), 0.74)
    M_ROOF_DARK = make_mat("RoofDark", (0.26, 0.28, 0.31, 1.0), 0.82)
    M_BRICK = make_mat("Brick", (0.62, 0.30, 0.20, 1.0), 0.86)
    M_FLOOR_WOOD = make_mat("FloorWood", (0.59, 0.41, 0.25, 1.0), 0.74)
    M_FURNITURE = make_mat("FurnitureTeal", (0.22, 0.52, 0.55, 1.0), 0.70)
    M_LAMP_WARM = make_mat("WarmLamp", (1.0, 0.93, 0.74, 1.0), 0.25, 0.0, emission=(1.0, 0.90, 0.65, 1.0), emission_strength=3.5)
    M_TV_GLOW = make_mat("TvGlow", (0.35, 0.85, 0.98, 1.0), 0.18, 0.0, emission=(0.35, 0.85, 0.98, 1.0), emission_strength=2.6)

    M_BUS_YELLOW = make_mat("BusYellow", (0.95, 0.70, 0.11, 1.0), 0.48)
    M_TRUCK_WHITE = make_mat("TruckWhite", (0.92, 0.91, 0.89, 1.0), 0.56)
    M_CAR_TEAL = make_mat("CarTeal", (0.18, 0.62, 0.65, 1.0), 0.32, 0.22)
    M_CAR_RED = make_mat("CarRed", (0.82, 0.19, 0.17, 1.0), 0.32, 0.22)
    M_GLASS_DARK = make_mat("GlassDark", (0.14, 0.19, 0.25, 1.0), 0.18, 0.35)
    M_METAL_GREY = make_mat("MetalGrey", (0.52, 0.55, 0.58, 1.0), 0.38, 0.62)
    M_TIRE_BLACK = make_mat("TireBlack", (0.11, 0.11, 0.12, 1.0), 0.85)
    M_TAIL_RED = make_mat("TailRed", (0.92, 0.14, 0.12, 1.0), 0.30, 0.0, emission=(0.92, 0.14, 0.12, 1.0), emission_strength=1.6)

    M_SIGN_RED = make_mat("SignRed", (0.70, 0.20, 0.15, 1.0), 0.68)
    M_SIGN_GLOW = make_mat("SignGlow", (0.98, 0.76, 0.18, 1.0), 0.30, 0.0, emission=(0.98, 0.76, 0.18, 1.0), emission_strength=3.0)
    M_WOOD_CRATE = make_mat("WoodCrate", (0.57, 0.39, 0.22, 1.0), 0.82)
    M_WOOD_DARK = make_mat("WoodDark", (0.36, 0.23, 0.13, 1.0), 0.86)
    M_TRUNK = make_mat("Trunk", (0.35, 0.22, 0.13, 1.0), 0.90)
    M_MANNEQUIN = make_mat("MannequinWood", (0.80, 0.63, 0.45, 1.0), 0.76)
    M_FLOWER_RED = make_mat("FlowerRed", (0.92, 0.22, 0.28, 1.0), 0.75)
    M_CACTUS = make_mat("CactusGreen", (0.25, 0.48, 0.22, 1.0), 0.85)

    # ==========================================================================
    # 1. TERRAIN, WIDE STREET, CURBS, SIDEWALKS, LAWNS & DESERT MESAS
    # ==========================================================================
    def build_terrain(bm):
        # 0:Sand, 1:Dune, 2:Asphalt, 3:Sidewalk, 4:Grass, 5:CurbWhite
        add_box(bm, (0, 0, -0.5), (380, 380, 1.0), 0)
        add_box(bm, (0, 0, 0.04), (28.0, 84.0, 0.08), 2)
        # Raised sidewalks + crisp painted curb strips
        for sx, curb_x in [(-16.5, -14.1), (16.5, 14.1)]:
            add_box(bm, (sx, 0, 0.10), (5.0, 84.0, 0.20), 3)
            add_box(bm, (curb_x, 0, 0.11), (0.32, 84.0, 0.21), 5)
        # Front walkway paths from sidewalk to front porches & driveways to garages!
        for s in (-1.0, 1.0):
            add_box(bm, (s * 19.5, 0.0, 0.09), (4.5, 4.2, 0.14), 3)
            add_box(bm, (s * 22.0, 17.25, 0.08), (11.0, 7.6, 0.12), 2)
        add_box(bm, (-40.0, 0, 0.06), (42.0, 56.0, 0.12), 4)
        add_box(bm, (40.0, 0, 0.06), (42.0, 56.0, 0.12), 4)
        # Layered desert mesas & sandstone buttes on the horizon
        for dx, dy, sx, sy, sz, rot in [
            (-135, -110, 120, 80, 10.5, 0.25), (135, -115, 125, 85, 12.0, -0.2),
            (-140, 110, 115, 80, 9.5, -0.25), (140, 115, 120, 80, 10.5, 0.2),
            (0, -145, 220, 75, 11.5, 0.04), (0, 148, 220, 75, 10.0, -0.04),
            (-85, -135, 55, 45, 16.0, 0.15), (92, 138, 60, 48, 17.5, -0.18),
        ]:
            add_box(bm, (dx, dy, sz * 0.34), (sx, sy, sz), 1, rot_euler=(0.06, -0.04, rot))

    create_mesh_obj("Nuketown_Terrain-col", [M_SAND, M_DUNE, M_ASPHALT, M_SIDEWALK, M_GRASS, M_CURB], build_terrain)

    def build_stripes(bm):
        for y in range(-38, 40, 6):
            add_box(bm, (0, y, 0.088), (0.48, 3.2, 0.015), 0)
        # Crosswalk stripes at north & south ends
        for cy in (-35.0, 35.0):
            for cx in range(-11, 12, 3):
                add_box(bm, (cx, cy, 0.088), (1.3, 3.4, 0.015), 1)

    create_mesh_obj("Road_Stripes", [M_STRIPE, M_CURB], build_stripes)

    # ==========================================================================
    # 2. STYLISH 2-STORY GREEN HOUSE & YELLOW HOUSE + ZERO-CLIP SOLID STAIRS
    # ==========================================================================
    def build_house(bm, is_green: bool):
        # Materials: 0:Wall, 1:Concrete, 2:RoofDark, 3:Brick, 4:FloorWood, 5:FurnitureTeal, 6:Shutter, 7:WarmLamp, 8:TvGlow, 9:WoodDark
        side = -1.0 if is_green else 1.0
        x_front = -21.0 if is_green else 21.0
        x_back = -41.0 if is_green else 41.0
        x_mid = 0.5 * (x_front + x_back)  # -31.0 or +31.0
        y_s = -12.0
        y_n = 12.0

        # 1st Floor Slab (top at Z=0.24) & Stylish Checkered Diner Kitchen Tiles
        add_box(bm, (x_mid, 0, 0.15), (20.4, 24.4, 0.18), 4)
        for tx_i in range(5):
            for ty_i in range(5):
                tile_m = 1 if (tx_i + ty_i) % 2 == 0 else 5
                add_box(bm, (x_mid + side * (2.6 + tx_i * 1.4), 4.2 + ty_i * 1.4, 0.245), (1.36, 1.36, 0.015), tile_m)

        # Front Porch & 2F Sniper Balcony
        porch_x = x_front - side * 1.6
        add_box(bm, (porch_x, 0, 0.14), (3.2, 8.8, 0.16), 1)
        add_box(bm, (porch_x, 0, 4.45), (3.5, 9.0, 0.26), 1)
        for py in (-4.0, 4.0):
            add_box(bm, (x_front - side * 2.85, py, 2.3), (0.30, 0.30, 4.2), 1)
        add_box(bm, (x_front - side * 3.15, 0, 5.00), (0.22, 8.8, 0.88), 1)
        add_box(bm, (x_front - side * 3.15, 0, 5.46), (0.30, 9.0, 0.08), 9)  # wooden handrail cap

        # 2nd Floor Slab (top at Z=4.69) — Wide, generous stairwell opening (X = x_back .. x_top, Y = -12.0 .. -7.50)
        # so headroom on stairs is > 4.0m everywhere and top of stairs meets Z=4.69 with ZERO gap!
        x_stair_bot = -38.4 if is_green else 38.4
        x_stair_top = -30.4 if is_green else 30.4
        add_box(bm, (x_mid, 2.25, 4.55), (20.4, 19.5, 0.28), 4)  # Y = -7.50 .. +12.0
        add_box(bm, (side * 25.6, -9.75, 4.55), (9.6, 4.6, 0.28), 4)  # X = +/-20.8 .. +/-30.4, Y = -12.05 .. -7.45

        # ZERO-CLIP Stairwell Partition Wall (1F) + 2F Hallway Safety Banister!
        # Completely seals the side/underneath of the stairs from the living room!
        stair_cx = 0.5 * (x_stair_bot + x_stair_top)
        add_box(bm, (stair_cx, -7.62, 2.46), (8.1, 0.28, 4.46), 9)  # rich dark-wood stair wall up to 2F slab!
        add_box(bm, (stair_cx, -7.46, 2.20), (7.6, 0.08, 3.80), 0)  # painted accent panel on living room side
        # Upstairs safety railing along stairwell opening (Y = -7.42, X = x_back .. x_stair_top) so 2F players funnel cleanly to stair landing!
        rail_cx = 0.5 * (x_back + x_stair_top)
        add_box(bm, (rail_cx, -7.42, 5.18), (abs(x_stair_top - x_back), 0.20, 0.98), 9)

        # 1st Floor Exterior Walls (with white window frames & contrasting shutters!)
        add_wall_with_opening(bm, (x_front, y_s), (x_front, 0.0), 0.24, 4.45, 0.50, 0.24, 0.62, 1.35, 3.20, 0, 1, 6)
        add_wall_with_opening(bm, (x_front, 0.0), (x_front, y_n), 0.24, 4.45, 0.50, 0.0, 0.24, 0.24, 3.35, 0, 1)
        add_wall_with_opening(bm, (x_back, y_s), (x_back, y_n), 0.24, 4.45, 0.50, 0.45, 0.68, 0.24, 3.35, 0, 1)
        add_wall_with_opening(bm, (x_back, y_n), (x_front, y_n), 0.24, 4.45, 0.50, 0.35, 0.58, 0.24, 3.35, 0, 1)
        add_wall_with_opening(bm, (x_back, y_s), (x_front, y_s), 0.24, 4.45, 0.50, 0.32, 0.64, 1.65, 3.35, 0, 1, 6)

        # Interior 1F Mid-Century Living Room & Kitchen Furniture + Glowing Ceiling Lamps!
        add_box(bm, (x_mid + side * 1.5, 3.8, 1.65), (0.50, 6.0, 2.8), 1)             # hallway divider
        add_box(bm, (x_mid - side * 3.2, -3.2, 0.62), (1.45, 3.8, 0.76), 5)            # teal sofa seat
        add_box(bm, (x_mid - side * 3.7, -3.2, 1.05), (0.40, 3.8, 0.55), 5)            # teal sofa backrest
        # Retro wooden TV console + glowing cyan CRT screen!
        add_box(bm, (x_mid - side * 6.8, -3.2, 0.65), (0.95, 1.8, 0.82), 9)
        add_box(bm, (x_mid - side * 6.8, -3.2, 1.38), (0.72, 1.15, 0.72), 9)
        add_box(bm, (x_mid - side * 6.42, -3.2, 1.40), (0.06, 0.88, 0.52), 8)
        # Kitchen island + retro fridge
        add_box(bm, (x_mid + side * 4.5, 5.5, 0.75), (1.6, 4.2, 1.05), 4)
        add_box(bm, (x_mid + side * 4.5, 5.5, 1.30), (1.72, 4.32, 0.08), 1)
        add_box(bm, (x_back - side * 0.9, 9.8, 1.35), (1.1, 1.3, 2.2), 1)
        # Warm glowing ceiling light fixtures (1F & 2F)
        for lz in (4.36, 8.76):
            for ly in (-2.5, 5.5):
                add_cyl(bm, (x_mid - side * 2.0, ly, lz), 0.55, 0.45, 0.12, 8, 7)

        # 2nd Floor Exterior Walls
        add_wall_with_opening(bm, (x_front, y_s), (x_front, 0.0), 4.68, 8.85, 0.50, 0.56, 0.96, 5.58, 7.75, 0, 1, 6)
        add_wall_with_opening(bm, (x_front, 0.0), (x_front, y_n), 4.68, 8.85, 0.50, 0.02, 0.32, 4.68, 7.75, 0, 1)
        add_wall_with_opening(bm, (x_back, y_s), (x_back, y_n), 4.68, 8.85, 0.50, 0.34, 0.68, 5.58, 7.75, 0, 1, 6)
        add_box(bm, (x_mid, y_s, 6.76), (20.4, 0.50, 4.18), 0)
        add_box(bm, (x_mid, y_n, 6.76), (20.4, 0.50, 4.18), 0)
        # Upstairs bedroom cover (bed + desk)
        add_box(bm, (x_mid, 5.8, 5.12), (3.0, 2.4, 0.82), 5)
        add_box(bm, (x_mid + side * 1.1, 5.8, 5.62), (0.65, 2.2, 0.25), 1)

        # Roof Architecture
        if is_green:
            add_box(bm, (x_mid, 0, 9.05), (21.8, 25.8, 0.42), 1)
            add_box(bm, (x_mid, 0, 9.38), (20.6, 24.6, 0.26), 2)
            add_box(bm, (x_mid + 3.0, -5.5, 10.5), (1.9, 1.9, 2.4), 3)
            add_box(bm, (x_mid + 3.0, -5.5, 11.78), (2.2, 2.2, 0.18), 1)
            add_box(bm, (x_mid - 3.5, y_n + 0.65, 6.2), (1.6, 1.0, 1.3), 1)
        else:
            add_box(bm, (x_mid, 0, 9.00), (21.8, 25.8, 0.36), 1)
            add_box(bm, (x_mid - 5.2, 0, 10.45), (11.5, 25.6, 0.38), 2, rot_euler=(0, -0.32, 0))
            add_box(bm, (x_mid + 5.2, 0, 10.45), (11.5, 25.6, 0.38), 2, rot_euler=(0, 0.32, 0))
            add_box(bm, (x_mid, 0, 12.15), (0.65, 25.8, 0.28), 1)  # white ridge cap!
            for gy in (y_s + 0.25, y_n - 0.25):
                add_box(bm, (x_mid, gy, 9.55), (14.2, 0.48, 0.95), 0)
                add_box(bm, (x_mid, gy, 10.35), (8.2, 0.48, 0.85), 0)
                add_box(bm, (x_mid, gy, 11.00), (3.2, 0.48, 0.65), 0)

        # Attached Brick Garage (North side)
        gx_in = x_mid - side * 4.5
        gx_out = x_mid + side * 6.5
        gx_c = 0.5 * (gx_in + gx_out)
        add_box(bm, (gx_c, 17.25, 0.15), (11.2, 10.6, 0.18), 1)
        add_box(bm, (gx_c, 17.25, 4.45), (11.8, 11.2, 0.34), 2)
        add_box(bm, (gx_c, 17.25, 4.68), (12.0, 11.4, 0.14), 1)
        add_box(bm, (gx_out, 17.25, 2.30), (0.50, 10.5, 4.30), 3)
        add_wall_with_opening(bm, (gx_in, 12.0), (gx_in, 22.5), 0.24, 4.35, 0.50, 0.16, 0.84, 0.24, 3.45, 3, 1)
        add_wall_with_opening(bm, (gx_out, 22.5), (gx_in, 22.5), 0.24, 4.35, 0.50, 0.28, 0.72, 0.24, 3.35, 3, 1)

    def build_stairs_visual(bm, is_green: bool):
        # 0:FloorWood treads, 1:Concrete white risers — aligned underneath the exact solid wedge surface!
        x_s = -38.4 if is_green else 38.4
        x_e = -30.4 if is_green else 30.4
        steps = 16
        step_len = abs(x_e - x_s) / steps
        for i in range(steps):
            t0 = i / steps
            t1 = (i + 1) / steps
            sx = x_s + (x_e - x_s) * ((i + 0.5) / steps)
            z_riser_top = 0.24 + 4.45 * t0 + (4.45 / steps) * 0.88
            add_box(bm, (sx, -9.76, 0.5 * (0.24 + z_riser_top)), (step_len * 0.98, 3.96, z_riser_top - 0.24), 1)
            add_box(bm, (sx, -9.76, z_riser_top + 0.025), (step_len * 1.02, 3.98, 0.05), 0)

    def build_stair_wedge_col(bm, is_green: bool):
        # Solid watertight wedge from Z=0.10..0.24 at x_bot to Z=4.69 at x_top, Y=-11.88..-7.62!
        x_bot = -38.4 if is_green else 38.4
        x_top = -30.4 if is_green else 30.4
        add_solid_ramp_x(bm, x_bot, x_top, -11.88, -7.62, 0.10, 0.24, 4.69, 0)

    house_mats_g = [M_GREEN_WALL, M_CONCRETE, M_ROOF_DARK, M_BRICK, M_FLOOR_WOOD, M_FURNITURE, M_GREEN_SHUTTER, M_LAMP_WARM, M_TV_GLOW, M_WOOD_DARK]
    house_mats_y = [M_YELLOW_WALL, M_CONCRETE, M_ROOF_DARK, M_BRICK, M_FLOOR_WOOD, M_FURNITURE, M_YELLOW_SHUTTER, M_LAMP_WARM, M_TV_GLOW, M_WOOD_DARK]

    create_mesh_obj("GreenHouse-col", house_mats_g, lambda bm: build_house(bm, True))
    create_mesh_obj("GreenHouse_Stairs", [M_FLOOR_WOOD, M_CONCRETE], lambda bm: build_stairs_visual(bm, True))
    create_mesh_obj("GreenHouse_StairRamp-colonly", [M_CONCRETE], lambda bm: build_stair_wedge_col(bm, True))

    create_mesh_obj("YellowHouse-col", house_mats_y, lambda bm: build_house(bm, False))
    create_mesh_obj("YellowHouse_Stairs", [M_FLOOR_WOOD, M_CONCRETE], lambda bm: build_stairs_visual(bm, False))
    create_mesh_obj("YellowHouse_StairRamp-colonly", [M_CONCRETE], lambda bm: build_stair_wedge_col(bm, False))

    # ==========================================================================
    # 3. DETAILED YELLOW SCHOOL BUS, WHITE MOVING TRUCK & 1950s RETRO SEDANS
    # ==========================================================================
    def build_school_bus(bm):
        # 0:BusYellow, 1:TireBlack, 2:MetalGrey, 3:TailRed, 4:GlassDark, 5:ConcreteWhite
        bx, by = -4.2, 4.5
        add_box(bm, (bx, by, 0.52), (3.4, 13.5, 0.24), 2)
        add_box(bm, (bx, by + 7.9, 1.25), (3.1, 2.4, 1.55), 0)
        add_box(bm, (bx, by + 9.15, 1.15), (2.2, 0.14, 0.95), 2)
        # Headlights & front bumper
        add_box(bm, (bx, by + 9.22, 0.52), (3.3, 0.22, 0.24), 2)
        for sx in (-1.18, 1.18):
            add_cyl(bm, (bx + sx, by + 9.16, 1.18), 0.18, 0.18, 0.08, 8, 5, rot_euler=(math.pi / 2, 0, 0))
            add_box(bm, (bx + sx, by - 6.80, 1.10), (0.28, 0.10, 0.28), 3)
        add_box(bm, (bx, by + 0.1, 3.45), (3.48, 13.7, 0.28), 0)
        # Black school-bus side rub-rails + red octagonal STOP sign!
        add_box(bm, (bx - 1.74, by, 1.35), (0.05, 13.4, 0.14), 1)
        add_box(bm, (bx - 1.74, by, 0.85), (0.05, 13.4, 0.12), 1)
        add_cyl(bm, (bx - 1.95, by + 5.8, 1.65), 0.32, 0.32, 0.06, 8, 3, rot_euler=(0, math.pi / 2, 0))
        # Left wall + pillars
        add_box(bm, (bx - 1.62, by, 1.25), (0.20, 13.5, 1.35), 0)
        for wy in (-6.4, -3.8, -1.2, 1.4, 4.0, 6.4):
            add_box(bm, (bx - 1.62, by + wy, 2.65), (0.20, 0.42, 1.45), 0)
        # Right wall with open passenger doorway
        add_box(bm, (bx + 1.62, by - 1.2, 1.25), (0.20, 11.0, 1.35), 0)
        for wy in (-6.4, -3.8, -1.2, 1.4, 3.8):
            add_box(bm, (bx + 1.62, by + wy, 2.65), (0.20, 0.42, 1.45), 0)
        # Rear wall with walk-through doorway
        add_box(bm, (bx - 1.25, by - 6.68, 2.0), (0.85, 0.22, 2.75), 0)
        add_box(bm, (bx + 1.25, by - 6.68, 2.0), (0.85, 0.22, 2.75), 0)
        add_box(bm, (bx, by - 6.68, 3.15), (1.75, 0.22, 0.55), 0)
        add_box(bm, (bx, by + 6.68, 3.05), (3.3, 0.25, 0.75), 0)
        # Visual metal boarding ramps (rear & front-right door)
        add_solid_ramp_y(bm, bx - 0.85, bx + 0.85, by - 8.2, by - 6.7, 0.02, 0.08, 0.64, 2)
        add_solid_ramp_x(bm, bx + 3.15, bx + 1.65, by + 4.4, by + 6.5, 0.02, 0.08, 0.64, 2)
        for wx in (-1.65, 1.65):
            for wy in (-4.4, 5.6):
                add_cyl(bm, (bx + wx, by + wy, 0.56), 0.56, 0.56, 0.42, 12, 1, rot_euler=(0, math.pi / 2, 0))
                add_cyl(bm, (bx + wx + (0.16 if wx > 0 else -0.16), by + wy, 0.56), 0.28, 0.28, 0.12, 10, 2, rot_euler=(0, math.pi / 2, 0))

    create_mesh_obj("SchoolBus-col", [M_BUS_YELLOW, M_TIRE_BLACK, M_METAL_GREY, M_TAIL_RED, M_GLASS_DARK, M_CONCRETE], build_school_bus)

    def build_moving_truck(bm):
        # 0:TruckWhite, 1:MetalGrey, 2:TireBlack, 3:TailRed, 4:FloorWood, 5:CarTeal, 6:GlassDark
        tx, ty = 4.8, -4.5
        add_box(bm, (tx, ty - 0.8, 0.75), (3.3, 9.6, 0.25), 4)
        add_box(bm, (tx, ty - 0.8, 3.65), (3.38, 9.65, 0.26), 0)
        add_box(bm, (tx - 1.58, ty - 0.8, 2.2), (0.20, 9.6, 2.75), 0)
        add_box(bm, (tx + 1.58, ty - 0.8, 2.2), (0.20, 9.6, 2.75), 0)
        # Stylish retro turquoise & red moving-company side stripes!
        for sx in (-1.70, 1.70):
            add_box(bm, (tx + sx, ty - 0.8, 2.35), (0.04, 9.2, 0.42), 5)
            add_box(bm, (tx + sx, ty - 0.8, 1.98), (0.04, 9.2, 0.14), 3)
        add_box(bm, (tx, ty + 3.92, 2.2), (3.3, 0.22, 2.75), 0)
        # Solid zero-clip rear loading ramp into truck cargo bay!
        add_solid_ramp_y(bm, tx - 1.45, tx + 1.45, ty - 8.4, ty - 5.6, 0.02, 0.08, 0.87, 1)
        # Detailed Cab (+Y) with dark glass windshield, grille & headlights
        add_box(bm, (tx, ty + 5.6, 1.65), (3.0, 3.0, 2.35), 5)
        add_box(bm, (tx, ty + 6.35, 2.25), (2.72, 1.58, 0.88), 6)
        add_box(bm, (tx, ty + 7.14, 1.05), (2.2, 0.12, 0.72), 1)
        add_box(bm, (tx, ty + 7.20, 0.55), (3.08, 0.22, 0.24), 1)
        for wx in (-1.58, 1.58):
            for wy in (-3.6, -0.4, 5.6):
                add_cyl(bm, (tx + wx, ty + wy, 0.56), 0.56, 0.56, 0.42, 12, 2, rot_euler=(0, math.pi / 2, 0))
                add_cyl(bm, (tx + wx + (0.16 if wx > 0 else -0.16), ty + wy, 0.56), 0.28, 0.28, 0.12, 10, 1, rot_euler=(0, math.pi / 2, 0))

    create_mesh_obj("WhiteTruck-col", [M_TRUCK_WHITE, M_METAL_GREY, M_TIRE_BLACK, M_TAIL_RED, M_FLOOR_WOOD, M_CAR_TEAL, M_GLASS_DARK], build_moving_truck)

    def build_flank_cars(bm):
        add_retro_car(bm, 1.8, -21.5, 0.22, 0, 2, 3, 4, 5, 6)
        add_retro_car(bm, -2.5, 22.0, -0.25, 1, 2, 3, 4, 5, 6)

    create_mesh_obj("RetroCars-col", [M_CAR_TEAL, M_CAR_RED, M_TRUCK_WHITE, M_METAL_GREY, M_TIRE_BLACK, M_GLASS_DARK, M_TAIL_RED], build_flank_cars)

    # ==========================================================================
    # 4. STYLISH NUKETOWN SIGN, WATER TOWER, HYDRANTS, MAILBOXES, FLOWERS, BUNKER, CACTI
    # ==========================================================================
    def build_props_and_fences(bm):
        # 0:SignRed, 1:Concrete, 2:SignGlow, 3:MetalGrey, 4:WoodCrate, 5:WoodDark, 6:WhiteFence,
        # 7:Hedge, 8:Trunk, 9:Mannequin, 10:GreenWall, 11:FlowerRed, 12:Cactus, 13:BusYellow
        sx, sy = -15.5, 25.5
        add_box(bm, (sx, sy, 0.85), (5.6, 1.05, 1.7), 3)
        add_box(bm, (sx, sy + 0.55, 0.85), (4.6, 0.10, 0.85), 2)
        add_box(bm, (sx, sy, 2.68), (6.8, 0.60, 2.00), 0)
        add_box(bm, (sx, sy + 0.32, 2.68), (6.4, 0.08, 1.70), 1)
        add_box(bm, (sx, sy + 0.37, 2.68), (6.0, 0.08, 1.40), 0)
        # 3D stylized white block letters across the red Nuketown board (both front & back faces!)
        for face_y in (sy + 0.43, sy - 0.33):
            for li in range(8):
                lx = sx - 2.45 + li * 0.70
                add_box(bm, (lx, face_y, 2.72), (0.46, 0.07, 0.78), 1)
        add_box(bm, (sx + 3.8, sy, 2.68), (1.45, 0.58, 1.45), 0, rot_euler=(0, math.pi / 4, 0))
        add_box(bm, (sx, sy, 4.40), (2.1, 0.45, 1.75), 1)
        add_cyl(bm, (sx, sy + 0.25, 4.45), 0.55, 0.55, 0.12, 10, 2, rot_euler=(math.pi / 2, 0, 0))

        # Towering 24m Water Tower (+28.0, -31.0)
        wtx, wty = 28.0, -31.0
        for lx, ly in [(-2.6, -2.6), (2.6, -2.6), (-2.6, 2.6), (2.6, 2.6)]:
            add_box(bm, (wtx + lx * 0.72, wty + ly * 0.72, 8.8), (0.45, 0.45, 17.8), 3, rot_euler=(ly * 0.04, -lx * 0.04, 0))
        add_box(bm, (wtx, wty, 6.5), (4.4, 4.4, 0.32), 3)
        add_box(bm, (wtx, wty, 12.5), (3.7, 3.7, 0.32), 3)
        add_cyl(bm, (wtx, wty, 20.2), 3.4, 3.4, 5.8, 14, 1)
        add_cyl(bm, (wtx, wty, 20.2), 3.45, 3.45, 0.9, 14, 0)  # red stripe around water tower!
        add_cyl(bm, (wtx, wty, 24.1), 3.7, 0.15, 2.2, 14, 0)

        # Backyard Spawn Cover Sheds + Fallout Shelter Cellar Hatches + Picnic Tables & Umbrellas!
        for s_sign, shed_y in [(-1.0, -9.0), (1.0, 9.0)]:
            shx = s_sign * 52.0
            add_box(bm, (shx, shed_y, 1.75), (4.6, 5.6, 3.5), 4)
            add_box(bm, (shx, shed_y, 3.65), (5.2, 6.2, 0.35), 5)
            # Yellow/Black Fallout Shelter bunker hatch
            bx_h = s_sign * 44.5
            by_h = -shed_y * 1.4
            add_box(bm, (bx_h, by_h, 0.22), (2.8, 3.2, 0.28), 3)
            add_box(bm, (bx_h, by_h, 0.38), (2.4, 2.8, 0.08), 13)
            # Backyard Picnic Table + Striped Umbrella!
            px = s_sign * 45.0
            py = shed_y * 0.15
            add_box(bm, (px, py, 0.78), (1.5, 2.6, 0.12), 4)
            add_box(bm, (px - 0.95, py, 0.45), (0.40, 2.5, 0.10), 4)
            add_box(bm, (px + 0.95, py, 0.45), (0.40, 2.5, 0.10), 4)
            add_cyl(bm, (px, py, 1.55), 0.08, 0.08, 2.9, 8, 1)
            add_cyl(bm, (px, py, 2.85), 1.85, 0.12, 0.65, 10, 0 if s_sign < 0 else 13)

        # Classic 1950s US Mailboxes + Red Fire Hydrants along Sidewalks!
        for s_sign in (-1.0, 1.0):
            mbx = s_sign * 18.2
            mby = s_sign * -2.8
            add_box(bm, (mbx, mby, 0.62), (0.14, 0.14, 1.15), 6)
            add_box(bm, (mbx, mby, 1.25), (0.52, 0.32, 0.30), 3)
            add_box(bm, (mbx, mby + 0.18, 1.38), (0.05, 0.06, 0.24), 11)  # red mail flag!
            # Fire hydrant
            fhx = s_sign * 14.8
            fhy = s_sign * 14.0
            add_cyl(bm, (fhx, fhy, 0.48), 0.20, 0.18, 0.72, 8, 11)
            add_cyl(bm, (fhx, fhy, 0.88), 0.22, 0.10, 0.22, 8, 1)

        # White Picket Fences around yards
        for fy in (-24.5, 24.5):
            add_box(bm, (-35.0, fy, 0.85), (22.0, 0.30, 1.65), 6)
            add_box(bm, (35.0, fy, 0.85), (22.0, 0.30, 1.65), 6)
        for side_x in (-18.5, 18.5):
            add_box(bm, (side_x, -18.0, 0.85), (0.30, 10.5, 1.65), 6)
            add_box(bm, (side_x, 14.0, 0.85), (0.30, 9.0, 1.65), 6)

        # Outer Arena Boundary Fence with Concrete Pillars (124m x 84m)
        add_box(bm, (0, -42.0, 2.2), (124.8, 0.5, 4.4), 3)
        add_box(bm, (0, 42.0, 2.2), (124.8, 0.5, 4.4), 3)
        add_box(bm, (-62.0, 0, 2.2), (0.5, 84.5, 4.4), 3)
        add_box(bm, (62.0, 0, 2.2), (0.5, 84.5, 4.4), 3)
        for px in range(-60, 64, 15):
            add_box(bm, (px, -42.0, 2.35), (0.85, 0.85, 4.7), 1)
            add_box(bm, (px, 42.0, 2.35), (0.85, 0.85, 4.7), 1)

        # Tactical Wooden Crates & Jump-ups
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

        # Trees, Flowerbeds & Desert Saguaro Cacti
        for tx, ty, ts in [
            (-23.0, 30.0, 1.15), (24.0, 28.0, 1.1), (-54.0, -28.0, 1.25),
            (53.0, -27.0, 1.2), (-53.0, 26.0, 1.15), (54.0, 27.0, 1.2),
            (-24.0, -29.0, 1.05), (22.0, -28.0, 1.0),
        ]:
            add_blocky_tree(bm, tx, ty, 0.0, ts, 8, 7)

        for hx, hy, sx_h, sy_h in [
            (-19.8, -6.8, 1.3, 4.8), (-19.8, 6.8, 1.3, 4.8),
            (19.8, -6.8, 1.3, 4.8), (19.8, 6.8, 1.3, 4.8),
            (-15.5, 22.8, 5.4, 1.5),
        ]:
            add_box(bm, (hx, hy, 0.72), (sx_h, sy_h, 1.25), 7)
            # Colorful blossoms on top of hedges!
            for bi in (-1.4, 0.0, 1.4):
                add_box(bm, (hx, hy + (bi if sy_h > sx_h else 0.0), 1.38), (0.38, 0.38, 0.24), 11 if bi != 0 else 13)

        for cx, cy, cs in [
            (-72.0, -32.0, 1.3), (-78.0, 18.0, 1.5), (74.0, -25.0, 1.4),
            (76.0, 29.0, 1.25), (-35.0, -56.0, 1.35), (38.0, 58.0, 1.4),
        ]:
            add_saguaro_cactus(bm, cx, cy, 0.0, cs, 12)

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

    props_mats = [
        M_SIGN_RED, M_CONCRETE, M_SIGN_GLOW, M_METAL_GREY, M_WOOD_CRATE, M_WOOD_DARK,
        M_PICKET, M_HEDGE, M_TRUNK, M_MANNEQUIN, M_GREEN_WALL, M_FLOWER_RED, M_CACTUS, M_BUS_YELLOW,
    ]
    create_mesh_obj("Nuketown_Props-col", props_mats, build_props_and_fences)

    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(
        filepath=OUT_PATH,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )
    print(f"Exported Stylish Full-Scale Nuketown v3 to {OUT_PATH}")


if __name__ == "__main__":
    main()
