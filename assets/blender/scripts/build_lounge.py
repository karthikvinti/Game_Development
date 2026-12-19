"""
Blender 4.3 headless/GUI script to generate a richly detailed
Dining Hall & Observation Lounge for WHITEOUT: STATION 9 (Kestrel Ridge Station)
and export it as a .glb for Godot 4.

Coordinate convention:
    Blender (X, Y, Z)  -->  Godot (X, Z, -Y)
    Room bounds (Blender):
        X: -7.0 (West cliff)  to +7.0 (East interior)   [14m wide]
        Y: -6.0 (South lobby) to +6.0 (North cliff)     [12m deep]
        Z:  0.0 (floor)       to  4.0 (eaves) / 5.2 (roof peak)

Run headless on Windows or Linux:
    blender --background --python assets/blender/scripts/build_lounge.py
"""

import math
from pathlib import Path
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
BLEND_OUT = ROOT / "assets" / "blender" / "lounge.blend"
GLB_OUT = ROOT / "assets" / "models" / "lounge.glb"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_or_create_collection(name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def link_to_collection(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def make_material(
    name,
    color,
    roughness=0.72,
    metallic=0.0,
    emission=None,
    emission_strength=0.0,
    alpha=1.0,
):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_box(name, size, loc, mat, col, rot=(0.0, 0.0, 0.0), bevel=0.0, segments=2):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bevel,
            segments=segments,
            affect="EDGES",
            clamp_overlap=True,
        )
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    link_to_collection(obj, col)
    return obj


def make_cyl(
    name,
    radius,
    depth,
    loc,
    mat,
    col,
    verts=20,
    rot=(0.0, 0.0, 0.0),
    r_top=None,
    smooth=True,
):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    r2 = radius if r_top is None else r_top
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=verts,
        radius1=radius,
        radius2=r2,
        depth=depth,
    )
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True

    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    link_to_collection(obj, col)
    return obj


def make_sphere(name, radius, loc, mat, col, u_segs=16, v_segs=12, scale=(1, 1, 1)):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u_segs, v_segments=v_segs, radius=radius)
    if scale != (1, 1, 1):
        bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True

    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.data.materials.append(mat)
    link_to_collection(obj, col)
    return obj


def make_prism_roof_gable(name, width, y_pos, thick, eave_z, peak_z, mat, col):
    """Triangular gable fill above eaves on North/South walls."""
    hw = width / 2.0
    ht = thick / 2.0
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    verts_f = [
        bm.verts.new((-hw, y_pos - ht, eave_z)),
        bm.verts.new((hw, y_pos - ht, eave_z)),
        bm.verts.new((0.0, y_pos - ht, peak_z)),
    ]
    verts_b = [
        bm.verts.new((-hw, y_pos + ht, eave_z)),
        bm.verts.new((hw, y_pos + ht, eave_z)),
        bm.verts.new((0.0, y_pos + ht, peak_z)),
    ]
    bm.faces.new(verts_f)
    bm.faces.new(list(reversed(verts_b)))
    for i in range(3):
        ni = (i + 1) % 3
        bm.faces.new([verts_f[i], verts_b[i], verts_b[ni], verts_f[ni]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    link_to_collection(obj, col)
    return obj


def build_materials():
    return {
        "wood_floor": make_material("FloorOak", (0.14, 0.085, 0.05), roughness=0.52),
        "wood_floor_alt": make_material("FloorOakAlt", (0.115, 0.068, 0.04), roughness=0.58),
        "wood_dark": make_material("WoodDark", (0.11, 0.065, 0.038), roughness=0.56),
        "wood_warm": make_material("WoodWarm", (0.28, 0.16, 0.085), roughness=0.48),
        "wood_table": make_material("TableOak", (0.24, 0.135, 0.072), roughness=0.44),
        "wood_rafter": make_material("TimberRafter", (0.13, 0.078, 0.044), roughness=0.72),
        "plaster": make_material("WallPlaster", (0.19, 0.205, 0.225), roughness=0.88),
        "stone_dark": make_material("AlpineStone", (0.16, 0.17, 0.185), roughness=0.92),
        "stone_light": make_material("AlpineStoneLight", (0.22, 0.23, 0.245), roughness=0.89),
        "slate": make_material("SlateHearth", (0.09, 0.095, 0.105), roughness=0.68),
        "iron": make_material("CastIron", (0.075, 0.078, 0.084), roughness=0.46, metallic=0.82),
        "steel": make_material("BrushedSteel", (0.36, 0.38, 0.41), roughness=0.35, metallic=0.88),
        "brass": make_material("AgedBrass", (0.72, 0.53, 0.22), roughness=0.28, metallic=0.88),
        "bronze": make_material("DarkBronze", (0.18, 0.13, 0.09), roughness=0.38, metallic=0.78),
        "leather": make_material("OxbloodLeather", (0.24, 0.065, 0.055), roughness=0.46),
        "cushion_green": make_material("AlpineVelvet", (0.09, 0.18, 0.12), roughness=0.86),
        "rug_crimson": make_material("RugCrimson", (0.29, 0.065, 0.07), roughness=0.96),
        "rug_border": make_material("RugBorder", (0.16, 0.12, 0.09), roughness=0.95),
        "linen_burgundy": make_material("TableRunner", (0.32, 0.07, 0.08), roughness=0.92),
        "linen_cream": make_material("CreamLinen", (0.82, 0.77, 0.68), roughness=0.88),
        "ceramic": make_material("Porcelain", (0.86, 0.83, 0.77), roughness=0.26),
        "mug_dark": make_material("StonewareMug", (0.22, 0.26, 0.28), roughness=0.36),
        "paper": make_material("PaperWhite", (0.9, 0.87, 0.8), roughness=0.82),
        "stamp_red": make_material("StampRed", (0.68, 0.11, 0.1), roughness=0.72),
        "tab_yellow": make_material("StickyYellow", (0.9, 0.74, 0.18), roughness=0.78),
        "binder_navy": make_material("BinderNavy", (0.09, 0.14, 0.25), roughness=0.62),
        "map_teal": make_material("TopoMap", (0.64, 0.72, 0.67), roughness=0.82),
        "glass_frost": make_material("FrostedGlass", (0.58, 0.72, 0.84), roughness=0.16, alpha=0.18),
        "bottle_glass": make_material("WineBottle", (0.08, 0.16, 0.09), roughness=0.14, alpha=0.85),
        "snow": make_material("AlpineSnow", (0.76, 0.83, 0.92), roughness=0.88),
        "pine": make_material("SnowPine", (0.055, 0.11, 0.08), roughness=0.92),
        "bark": make_material("FirewoodBark", (0.19, 0.12, 0.075), roughness=0.92),
        "wood_cut": make_material("FirewoodCut", (0.66, 0.52, 0.34), roughness=0.85),
        "painting_sky": make_material("PaintingSky", (0.14, 0.2, 0.28), roughness=0.76),
        "painting_mtn": make_material("PaintingMtn", (0.08, 0.1, 0.13), roughness=0.82),
        "painting_peak": make_material("PaintingPeak", (0.66, 0.72, 0.78), roughness=0.76),
        "camera_body": make_material("CameraBody", (0.08, 0.082, 0.09), roughness=0.38, metallic=0.3),
        "lens_glass": make_material("LensGlass", (0.06, 0.16, 0.22), roughness=0.08, metallic=0.2),
        "bulb_warm": make_material(
            "WarmBulb",
            (1.0, 0.84, 0.55),
            roughness=0.15,
            emission=(1.0, 0.72, 0.34),
            emission_strength=7.5,
        ),
        "shade_glow": make_material(
            "LampShadeGlow",
            (0.96, 0.86, 0.68),
            roughness=0.85,
            emission=(1.0, 0.76, 0.42),
            emission_strength=1.9,
        ),
        "ember_glow": make_material(
            "StoveEmbers",
            (1.0, 0.36, 0.07),
            roughness=0.5,
            emission=(1.0, 0.38, 0.06),
            emission_strength=10.5,
        ),
        "candle_flame": make_material(
            "CandleFlame",
            (1.0, 0.78, 0.35),
            roughness=0.2,
            emission=(1.0, 0.68, 0.22),
            emission_strength=9.0,
        ),
        "beacon_amber": make_material(
            "BeaconAmber",
            (1.0, 0.55, 0.12),
            roughness=0.2,
            emission=(1.0, 0.48, 0.08),
            emission_strength=12.0,
        ),
        "led_amber": make_material(
            "IntercomLED",
            (1.0, 0.55, 0.14),
            roughness=0.2,
            emission=(1.0, 0.52, 0.1),
            emission_strength=6.0,
        ),
        "exit_glow": make_material(
            "ExitSignGlow",
            (0.96, 0.76, 0.42),
            roughness=0.3,
            emission=(0.98, 0.72, 0.32),
            emission_strength=2.8,
        ),
    }


def build_shell_and_roof(m, col):
    # Base subfloor
    make_box("Floor_Sub", (14.4, 12.4, 0.2), (0, 0, -0.11), m["wood_dark"], col)

    # Individual alternating hardwood planks running along Y (North-South)
    plank_w = 0.5
    num_planks = int(14.0 / plank_w)
    for i in range(num_planks):
        px = -7.0 + plank_w * 0.5 + i * plank_w
        pm = m["wood_floor"] if i % 2 == 0 else m["wood_floor_alt"]
        make_box(f"FloorPlank_{i:02d}", (plank_w - 0.012, 12.0, 0.024), (px, 0, -0.008), pm, col, bevel=0.004, segments=1)

    # Sloped cathedral roof panels (eaves z=4.0 at x=+/-7, peak z=5.2 at x=0)
    dx = 7.2
    dz = 1.2
    slope_len = math.hypot(dx, dz) + 0.3
    slope_ang = math.atan2(dz, dx)
    make_box(
        "Ceiling_West",
        (slope_len, 12.5, 0.18),
        (-3.6, 0.0, 4.66),
        m["wood_dark"],
        col,
        rot=(0.0, -slope_ang, 0.0),
    )
    make_box(
        "Ceiling_East",
        (slope_len, 12.5, 0.18),
        (3.6, 0.0, 4.66),
        m["wood_dark"],
        col,
        rot=(0.0, slope_ang, 0.0),
    )
    # Central ridge beam
    make_box("RidgeBeam", (0.28, 12.2, 0.36), (0.0, 0.0, 5.02), m["wood_rafter"], col, bevel=0.015, segments=1)

    # 5 heavy exposed alpine timber trusses along Y
    for idx, ty in enumerate((-4.6, -2.3, 0.0, 2.3, 4.6)):
        # Tie beam across eaves
        make_box(f"TrussTie_{idx}", (13.9, 0.22, 0.26), (0.0, ty, 3.88), m["wood_rafter"], col, bevel=0.012, segments=1)
        # King post
        make_box(f"TrussKing_{idx}", (0.2, 0.2, 1.05), (0.0, ty, 4.48), m["wood_rafter"], col, bevel=0.01, segments=1)
        # Left & right angled rafters
        make_box(
            f"TrussRafterW_{idx}",
            (7.35, 0.24, 0.26),
            (-3.55, ty, 4.52),
            m["wood_rafter"],
            col,
            rot=(0.0, -slope_ang, 0.0),
            bevel=0.01,
            segments=1,
        )
        make_box(
            f"TrussRafterE_{idx}",
            (7.35, 0.24, 0.26),
            (3.55, ty, 4.52),
            m["wood_rafter"],
            col,
            rot=(0.0, slope_ang, 0.0),
            bevel=0.01,
            segments=1,
        )
        # Diagonal knee struts from king post base
        for side in (-1, 1):
            make_box(
                f"TrussBrace_{idx}_{side}",
                (1.75, 0.14, 0.16),
                (side * 0.85, ty, 4.32),
                m["wood_rafter"],
                col,
                rot=(0.0, side * -0.46, 0.0),
            )
            # Wall timber corbels
            make_box(
                f"WallPost_{idx}_{side}",
                (0.24, 0.24, 3.9),
                (side * 6.84, ty, 1.95),
                m["wood_rafter"],
                col,
                bevel=0.01,
                segments=1,
            )
            make_box(
                f"Corbel_{idx}_{side}",
                (0.85, 0.18, 0.18),
                (side * 6.45, ty, 3.55),
                m["wood_rafter"],
                col,
                rot=(0.0, side * -0.78, 0.0),
            )
        # Iron gusset plate at king post / tie beam junction
        make_box(f"Gusset_{idx}", (0.56, 0.26, 0.34), (0.0, ty, 3.98), m["iron"], col, bevel=0.008, segments=1)


def build_walls_and_windows(m, col):
    # --- NORTH WALL (y = +6.0): panoramic cliffside wall with 3 large mullioned windows ---
    # Lower stone knee wall
    make_box("WallN_StoneBase", (14.2, 0.32, 0.82), (0.0, 6.0, 0.41), m["stone_dark"], col, bevel=0.02, segments=1)
    # Thick oak window sill
    make_box("WallN_Sill", (13.9, 0.44, 0.08), (0.0, 5.96, 0.85), m["wood_warm"], col, bevel=0.012, segments=1)
    # Upper lintel beam & gable fill
    make_box("WallN_Header", (14.2, 0.32, 0.56), (0.0, 6.0, 3.72), m["wood_rafter"], col, bevel=0.015, segments=1)
    make_prism_roof_gable("WallN_Gable", 14.2, 6.0, 0.28, 4.0, 5.2, m["plaster"], col)
    # 4 heavy stone/timber piers creating 3 bays (centered at x=-3.6, 0, +3.6? Let's make 3 bays across -6.6..+6.6)
    pier_xs = [-6.85, -2.25, 2.25, 6.85]
    for i, px in enumerate(pier_xs):
        pw = 0.56 if i in (0, 3) else 0.48
        make_box(f"WallN_Pier_{i}", (pw, 0.38, 3.1), (px, 6.0, 2.38), m["stone_light"], col, bevel=0.02, segments=1)
        make_box(f"WallN_PierTrim_{i}", (pw + 0.06, 0.42, 0.14), (px, 6.0, 3.42), m["wood_rafter"], col)

    # 3 panoramic mullioned windows in bays between piers
    bays_n = [(-6.57, -2.49), (-2.01, 2.01), (2.49, 6.57)]
    for b_idx, (x0, x1) in enumerate(bays_n):
        cx = 0.5 * (x0 + x1)
        bw = x1 - x0
        # Translucent frosted storm glass
        make_box(f"WinN_Glass_{b_idx}", (bw, 0.03, 2.55), (cx, 6.0, 2.15), m["glass_frost"], col)
        # Outer frame
        make_box(f"WinN_Top_{b_idx}", (bw, 0.12, 0.09), (cx, 6.0, 3.42), m["iron"], col)
        make_box(f"WinN_Bot_{b_idx}", (bw, 0.12, 0.09), (cx, 6.0, 0.91), m["iron"], col)
        # Vertical mullions (split into 3 tall panes)
        for j in (1, 2):
            mx = x0 + (bw * j / 3.0)
            make_box(f"WinN_Mull_{b_idx}_{j}", (0.065, 0.1, 2.55), (mx, 6.0, 2.15), m["iron"], col)
        # Horizontal transoms
        make_box(f"WinN_TransomA_{b_idx}", (bw, 0.085, 0.055), (cx, 6.0, 1.85), m["iron"], col)
        make_box(f"WinN_TransomB_{b_idx}", (bw, 0.085, 0.055), (cx, 6.0, 2.72), m["iron"], col)

    # --- WEST WALL (x = -7.0): panoramic cliffside wall with 2 wide windows ---
    make_box("WallW_StoneBase", (0.32, 12.2, 0.82), (-7.0, 0.0, 0.41), m["stone_dark"], col, bevel=0.02, segments=1)
    make_box("WallW_Sill", (0.44, 11.9, 0.08), (-6.96, 0.0, 0.85), m["wood_warm"], col, bevel=0.012, segments=1)
    make_box("WallW_Header", (0.32, 12.2, 0.56), (-7.0, 0.0, 3.72), m["wood_rafter"], col, bevel=0.015, segments=1)
    # 3 piers: South corner, center, North corner
    for i, py in enumerate((-5.7, 0.0, 5.7)):
        pw = 0.62 if i in (0, 2) else 0.52
        make_box(f"WallW_Pier_{i}", (0.38, pw, 3.1), (-7.0, py, 2.38), m["stone_light"], col, bevel=0.02, segments=1)
    # Solid wall segment at South-West corner
    make_box("WallW_SWFill", (0.32, 1.6, 2.6), (-7.0, -5.0, 2.18), m["plaster"], col)
    bays_w = [(-4.15, -0.26), (0.26, 5.4)]
    for b_idx, (y0, y1) in enumerate(bays_w):
        cy = 0.5 * (y0 + y1)
        bw = y1 - y0
        make_box(f"WinW_Glass_{b_idx}", (0.03, bw, 2.55), (-7.0, cy, 2.15), m["glass_frost"], col)
        make_box(f"WinW_Top_{b_idx}", (0.12, bw, 0.09), (-7.0, cy, 3.42), m["iron"], col)
        make_box(f"WinW_Bot_{b_idx}", (0.12, bw, 0.09), (-7.0, cy, 0.91), m["iron"], col)
        for j in (1, 2):
            my = y0 + (bw * j / 3.0)
            make_box(f"WinW_Mull_{b_idx}_{j}", (0.1, 0.065, 2.55), (-7.0, my, 2.15), m["iron"], col)
        make_box(f"WinW_TransomA_{b_idx}", (0.085, bw, 0.055), (-7.0, cy, 1.85), m["iron"], col)
        make_box(f"WinW_TransomB_{b_idx}", (0.085, bw, 0.055), (-7.0, cy, 2.72), m["iron"], col)

    # --- EAST WALL (x = +7.0): solid interior wood-wainscoted wall ---
    make_box("WallE_Main", (0.28, 12.2, 4.1), (7.0, 0.0, 2.05), m["plaster"], col)
    make_box("WallE_Wainscot", (0.08, 11.9, 1.24), (6.84, 0.0, 0.62), m["wood_warm"], col)
    make_box("WallE_ChairRail", (0.13, 11.9, 0.075), (6.81, 0.0, 1.25), m["wood_dark"], col, bevel=0.01, segments=1)
    make_box("WallE_Baseboard", (0.12, 11.9, 0.14), (6.82, 0.0, 0.07), m["wood_dark"], col)
    # Vertical wainscoting slats
    for i in range(18):
        sy = -5.4 + i * 0.62
        make_box(f"WallE_Slat_{i}", (0.035, 0.05, 1.1), (6.79, sy, 0.64), m["wood_dark"], col)

    # --- SOUTH WALL (y = -6.0): lobby entrance double doors ---
    # Left & right wall segments around doorway (doorway x in [-1.1, +1.1], z in [0, 2.55])
    make_box("WallS_Left", (5.9, 0.28, 4.1), (-4.05, -6.0, 2.05), m["plaster"], col)
    make_box("WallS_Right", (5.9, 0.28, 4.1), (4.05, -6.0, 2.05), m["plaster"], col)
    make_box("WallS_AboveDoor", (2.4, 0.28, 1.55), (0.0, -6.0, 3.32), m["plaster"], col)
    make_prism_roof_gable("WallS_Gable", 14.2, -6.0, 0.28, 4.0, 5.2, m["plaster"], col)
    make_box("WallS_WainscotL", (5.7, 0.08, 1.24), (-4.05, -5.84, 0.62), m["wood_warm"], col)
    make_box("WallS_WainscotR", (5.7, 0.08, 1.24), (4.05, -5.84, 0.62), m["wood_warm"], col)
    make_box("WallS_RailL", (5.7, 0.12, 0.075), (-4.05, -5.81, 1.25), m["wood_dark"], col)
    make_box("WallS_RailR", (5.7, 0.12, 0.075), (4.05, -5.81, 1.25), m["wood_dark"], col)

    # Heavy double-door architrave frame
    make_box("DoorFrame_L", (0.18, 0.36, 2.66), (-1.18, -5.94, 1.33), m["wood_dark"], col, bevel=0.012, segments=1)
    make_box("DoorFrame_R", (0.18, 0.36, 2.66), (1.18, -5.94, 1.33), m["wood_dark"], col, bevel=0.012, segments=1)
    make_box("DoorFrame_Top", (2.56, 0.38, 0.2), (0.0, -5.94, 2.64), m["wood_dark"], col, bevel=0.012, segments=1)
    # Recessed paneled double oak doors
    for side in (-1, 1):
        dx = side * 0.545
        make_box(f"LobbyDoor_{side}", (1.06, 0.1, 2.52), (dx, -5.96, 1.26), m["wood_warm"], col, bevel=0.01, segments=1)
        # Upper & lower raised decorative panels
        make_box(f"DoorPanelU_{side}", (0.72, 0.04, 0.88), (dx, -5.89, 1.72), m["wood_dark"], col, bevel=0.01, segments=1)
        make_box(f"DoorPanelL_{side}", (0.72, 0.04, 0.72), (dx, -5.89, 0.72), m["wood_dark"], col, bevel=0.01, segments=1)
        # Brass kickplate
        make_box(f"DoorKick_{side}", (0.98, 0.02, 0.22), (dx, -5.89, 0.12), m["brass"], col)
        # Brass pull bar handle
        make_box(f"DoorPull_{side}", (0.04, 0.08, 0.36), (side * 0.14, -5.82, 1.12), m["brass"], col, bevel=0.006, segments=1)
    # Overhead illuminated transom plaque
    make_box("ExitSign_Housing", (0.86, 0.12, 0.24), (0.0, -5.82, 2.94), m["iron"], col, bevel=0.008, segments=1)
    make_box("ExitSign_Face", (0.76, 0.04, 0.16), (0.0, -5.75, 2.94), m["exit_glow"], col)


def build_exterior_terrace_and_pines(m, col):
    # Snow-covered exterior deck outside North & West cliffside windows
    make_box("Terrace_North", (20.0, 3.8, 0.24), (-1.5, 8.0, -0.14), m["snow"], col, bevel=0.04, segments=1)
    make_box("Terrace_West", (3.8, 16.0, 0.24), (-9.0, 0.0, -0.14), m["snow"], col, bevel=0.04, segments=1)

    # Outer steel guardrail along North terrace (y = 9.65)
    for rx in (-10.0, -7.2, -4.4, -1.6, 1.2, 4.0, 6.8):
        make_box(f"RailPostN_{rx}", (0.07, 0.07, 1.12), (rx, 9.65, 0.56), m["iron"], col)
    make_box("RailTopN", (17.2, 0.06, 0.06), (-1.6, 9.65, 1.08), m["iron"], col)
    make_box("RailMidN", (17.2, 0.045, 0.045), (-1.6, 9.65, 0.62), m["iron"], col)

    # Outer steel guardrail along West terrace (x = -10.65)
    for ry in (-6.0, -3.0, 0.0, 3.0, 6.0, 9.0):
        make_box(f"RailPostW_{ry}", (0.07, 0.07, 1.12), (-10.65, ry, 0.56), m["iron"], col)
    make_box("RailTopW", (0.06, 15.8, 0.06), (-10.65, 1.5, 1.08), m["iron"], col)
    make_box("RailMidW", (0.045, 15.8, 0.045), (-10.65, 1.5, 0.62), m["iron"], col)

    # Snow drifts piling softly against window bases
    make_box("SnowDriftN", (13.6, 0.9, 0.28), (0.0, 6.55, 0.08), m["snow"], col, bevel=0.1, segments=2)
    make_box("SnowDriftW", (0.9, 11.4, 0.28), (-7.55, 0.0, 0.08), m["snow"], col, bevel=0.1, segments=2)

    # Distant alpine pine trees for rich parallax depth through the windows
    pine_spots = [
        (-13.2, 12.8, 1.15),
        (-9.4, 14.5, 1.35),
        (-5.2, 13.0, 1.05),
        (-1.1, 15.2, 1.45),
        (3.6, 13.8, 1.2),
        (7.4, 14.6, 1.1),
        (-13.8, 6.4, 1.28),
        (-12.8, 1.5, 1.1),
        (-14.4, -3.6, 1.32),
        (-12.6, -7.8, 1.0),
    ]
    for i, (px, py, sc) in enumerate(pine_spots):
        make_cyl(f"PineTrunk_{i}", 0.16 * sc, 2.2 * sc, (px, py, 0.8 * sc), m["bark"], col, verts=10)
        for tier, (tz, tr, th) in enumerate(((2.1, 1.45, 2.1), (3.4, 1.12, 1.9), (4.6, 0.78, 1.65))):
            make_cyl(
                f"PineCone_{i}_{tier}",
                tr * sc,
                th * sc,
                (px, py, tz * sc),
                m["pine"],
                col,
                verts=12,
                r_top=0.04,
            )

    # Distant cable-car station pylon silhouette + amber beacon outside North-West cliff
    make_box("BeaconTower", (0.42, 0.42, 9.5), (-11.2, 17.5, 2.6), m["iron"], col)
    make_box("BeaconArm", (1.8, 0.22, 0.22), (-10.6, 17.5, 6.8), m["iron"], col)
    make_sphere("BeaconLightMesh", 0.24, (-9.85, 17.5, 6.95), m["beacon_amber"], col)


def build_woodstove_and_hearth(m, col):
    """Hero North-East corner cast-iron woodstove on slate hearth with stovepipe & firewood."""
    hx, hy = 4.6, 3.8  # Godot (4.6, 0, -3.8)

    # Stone hearth base
    make_box("HearthSlab", (2.6, 2.3, 0.14), (hx, hy, 0.07), m["slate"], col, bevel=0.02, segments=1)
    make_box("HearthTrimW", (0.06, 2.34, 0.15), (hx - 1.3, hy, 0.075), m["brass"], col)
    make_box("HearthTrimS", (2.64, 0.06, 0.15), (hx, hy - 1.15, 0.075), m["brass"], col)

    # Dressed-stone fireproof backing wall running up to ceiling
    make_box("ChimneyBackN", (2.7, 0.24, 4.45), (hx, hy + 1.05, 2.22), m["stone_dark"], col, bevel=0.02, segments=1)
    make_box("ChimneyBackE", (0.24, 2.2, 4.45), (hx + 1.3, hy, 2.22), m["stone_light"], col, bevel=0.02, segments=1)
    # Stone courses for crisp relief
    for row in range(6):
        sz = 0.45 + row * 0.62
        make_box(f"ChimneyCourseN_{row}", (2.4, 0.06, 0.18), (hx, hy + 0.91, sz), m["stone_light"], col, bevel=0.01, segments=1)

    # Cast-iron woodstove body
    sx, sy = hx - 0.1, hy + 0.1
    # 4 legs
    for lx in (-0.36, 0.36):
        for ly in (-0.28, 0.28):
            make_box(f"StoveLeg_{lx}_{ly}", (0.08, 0.08, 0.32), (sx + lx, sy + ly, 0.3), m["iron"], col, bevel=0.01, segments=1)
    # Main firebox body & top warming plate
    make_box("StoveBaseLip", (0.94, 0.78, 0.06), (sx, sy, 0.46), m["iron"], col, bevel=0.012, segments=1)
    make_box("StoveBody", (0.86, 0.68, 0.72), (sx, sy, 0.84), m["iron"], col, bevel=0.025, segments=2)
    make_box("StoveTopPlate", (0.98, 0.8, 0.07), (sx, sy, 1.22), m["iron"], col, bevel=0.014, segments=1)
    # Decorative front door facing South-West (toward room center)
    make_box("StoveDoorFrame", (0.56, 0.06, 0.44), (sx, sy - 0.35, 0.84), m["iron"], col, bevel=0.01, segments=1)
    make_box("StoveFireGlow", (0.42, 0.04, 0.3), (sx, sy - 0.365, 0.84), m["ember_glow"], col)
    # Door mullion lattice bars over glowing glass
    make_box("StoveGrateV", (0.025, 0.03, 0.32), (sx, sy - 0.39, 0.84), m["iron"], col)
    make_box("StoveGrateH", (0.44, 0.03, 0.025), (sx, sy - 0.39, 0.84), m["iron"], col)
    # Brass door latch & damper knob
    make_box("StoveLatch", (0.04, 0.07, 0.14), (sx - 0.3, sy - 0.4, 0.84), m["brass"], col, bevel=0.006, segments=1)
    make_cyl("StoveDamper", 0.055, 0.04, (sx + 0.24, sy - 0.39, 0.58), m["brass"], col, rot=(math.pi / 2, 0, 0))
    # Ash lip & brass ashtray corner
    make_box("StoveAshLip", (0.76, 0.22, 0.035), (sx, sy - 0.46, 0.47), m["iron"], col, bevel=0.006, segments=1)
    # Tea kettle resting warmly on top of the stove
    make_cyl("KettleBody", 0.12, 0.14, (sx + 0.22, sy, 1.33), m["bronze"], col, r_top=0.08)
    make_cyl("KettleLid", 0.06, 0.03, (sx + 0.22, sy, 1.41), m["brass"], col)

    # Vertical matte-black stovepipe rising cleanly through the ceiling
    make_cyl("StovePipe_Lower", 0.105, 1.75, (sx, sy + 0.08, 2.12), m["iron"], col, verts=24)
    make_cyl("StovePipe_Collar1", 0.125, 0.07, (sx, sy + 0.08, 2.15), m["iron"], col, verts=24)
    make_cyl("StovePipe_Upper", 0.105, 1.75, (sx, sy + 0.08, 3.85), m["iron"], col, verts=24)
    make_cyl("StovePipe_Collar2", 0.145, 0.09, (sx, sy + 0.08, 4.46), m["iron"], col, verts=24)

    # Wrought-iron firewood rack beside stove
    rx, ry = hx + 0.85, hy - 0.55
    for dx in (-0.28, 0.28):
        for dy in (-0.2, 0.2):
            make_box(f"WoodRackPost_{dx}_{dy}", (0.03, 0.03, 0.72), (rx + dx, ry + dy, 0.5), m["iron"], col)
    make_box("WoodRackBase", (0.6, 0.44, 0.03), (rx, ry, 0.22), m["iron"], col)
    # Stacked split firewood logs
    log_coords = [
        (-0.18, 0.29), (0.0, 0.29), (0.18, 0.29),
        (-0.1, 0.41), (0.1, 0.41),
        (-0.18, 0.53), (0.02, 0.53), (0.19, 0.53),
        (-0.08, 0.65), (0.1, 0.65),
    ]
    for i, (lx, lz) in enumerate(log_coords):
        r = 0.068 if i % 2 == 0 else 0.058
        make_cyl(f"FireLog_{i}", r, 0.46, (rx + lx, ry, lz), m["bark"], col, verts=10, rot=(math.pi / 2, 0, (i % 3 - 1) * 0.06))
        make_cyl(f"FireLogEnd_{i}", r * 0.86, 0.47, (rx + lx, ry, lz), m["wood_cut"], col, verts=10, rot=(math.pi / 2, 0, (i % 3 - 1) * 0.06))

    # Fireplace poker stand
    px, py = hx - 0.92, hy - 0.42
    make_cyl("ToolStandBase", 0.13, 0.03, (px, py, 0.155), m["iron"], col)
    make_cyl("ToolStandRod", 0.014, 0.72, (px, py, 0.52), m["iron"], col, verts=10)
    make_cyl("ToolStandHandle", 0.028, 0.09, (px, py, 0.88), m["brass"], col, verts=12)


def build_chair(prefix, loc, yaw, m, col):
    """Detailed slatted alpine wooden dining chair with upholstered seat cushion."""
    parent = bpy.data.objects.new(prefix, None)
    parent.location = Vector(loc)
    parent.rotation_euler = Euler((0.0, 0.0, yaw), "XYZ")
    link_to_collection(parent, col)

    def attach(obj):
        obj.parent = parent
        return obj

    # 4 legs
    for lx in (-0.19, 0.19):
        for ly in (-0.18, 0.18):
            attach(make_box(f"{prefix}_Leg_{lx}_{ly}", (0.045, 0.045, 0.46), (lx, ly, 0.23), m["wood_dark"], col, bevel=0.005, segments=1))
    # Stretchers
    attach(make_box(f"{prefix}_StrL", (0.03, 0.36, 0.03), (-0.19, 0.0, 0.16), m["wood_dark"], col))
    attach(make_box(f"{prefix}_StrR", (0.03, 0.36, 0.03), (0.19, 0.0, 0.16), m["wood_dark"], col))
    # Seat frame & green velvet cushion
    attach(make_box(f"{prefix}_Seat", (0.45, 0.44, 0.045), (0.0, 0.0, 0.46), m["wood_table"], col, bevel=0.008, segments=1))
    attach(make_box(f"{prefix}_Cushion", (0.39, 0.38, 0.04), (0.0, 0.0, 0.50), m["cushion_green"], col, bevel=0.012, segments=2))
    # Backrest posts (at -Y side of chair local frame; chair faces +Y)
    for lx in (-0.19, 0.19):
        attach(make_box(f"{prefix}_BackPost_{lx}", (0.042, 0.042, 0.52), (lx, -0.2, 0.72), m["wood_dark"], col, rot=(-0.09, 0, 0), bevel=0.005, segments=1))
    attach(make_box(f"{prefix}_TopRail", (0.44, 0.042, 0.075), (0.0, -0.225, 0.96), m["wood_table"], col, bevel=0.008, segments=1))
    attach(make_box(f"{prefix}_MidRail", (0.38, 0.032, 0.04), (0.0, -0.21, 0.68), m["wood_dark"], col))
    for sx in (-0.09, 0.0, 0.09):
        attach(make_box(f"{prefix}_Spindle_{sx}", (0.024, 0.024, 0.28), (sx, -0.218, 0.82), m["wood_dark"], col))


def build_dining_table(prefix, cx, cy, m, col, has_notebook=False):
    """Heavy oak dining table (2.8m x 1.1m x 0.78m) with runner, plates, mugs & candles."""
    # Tabletop planks + apron
    make_box(f"{prefix}_Top", (2.8, 1.1, 0.07), (cx, cy, 0.76), m["wood_table"], col, bevel=0.014, segments=2)
    make_box(f"{prefix}_Apron", (2.48, 0.82, 0.11), (cx, cy, 0.68), m["wood_dark"], col)
    for lx in (-1.18, 1.18):
        for ly in (-0.38, 0.38):
            make_box(f"{prefix}_Leg_{lx}_{ly}", (0.11, 0.11, 0.72), (cx + lx, cy + ly, 0.36), m["wood_dark"], col, bevel=0.01, segments=1)
    # Lower stretcher
    make_box(f"{prefix}_Stretcher", (2.36, 0.08, 0.08), (cx, cy, 0.22), m["wood_dark"], col)
    # Burgundy linen table runner
    make_box(f"{prefix}_Runner", (2.94, 0.38, 0.012), (cx, cy, 0.8), m["linen_burgundy"], col, bevel=0.004, segments=1)

    # Brass hurricane candlesticks along runner
    for idx, ox in enumerate((-0.78, 0.78)):
        make_cyl(f"{prefix}_CBase_{idx}", 0.068, 0.022, (cx + ox, cy, 0.816), m["brass"], col)
        make_cyl(f"{prefix}_CStem_{idx}", 0.016, 0.14, (cx + ox, cy, 0.89), m["brass"], col)
        make_cyl(f"{prefix}_CWax_{idx}", 0.022, 0.1, (cx + ox, cy, 1.0), m["linen_cream"], col)
        make_sphere(f"{prefix}_CFlame_{idx}", 0.018, (cx + ox, cy, 1.068), m["candle_flame"], col, scale=(0.65, 0.65, 1.6))

    # Place settings (plates + stoneware mugs + folded napkins)
    settings = [(-0.85, -0.35), (0.0, -0.35), (0.85, -0.35), (-0.85, 0.35), (0.85, 0.35)]
    for i, (ox, oy) in enumerate(settings):
        make_cyl(f"{prefix}_Plate_{i}", 0.125, 0.016, (cx + ox, cy + oy, 0.805), m["ceramic"], col, verts=20)
        make_box(f"{prefix}_Napkin_{i}", (0.14, 0.08, 0.014), (cx + ox + 0.17, cy + oy, 0.805), m["linen_cream"], col, rot=(0, 0, 0.12))
        if i % 2 == 0:
            make_cyl(f"{prefix}_Mug_{i}", 0.042, 0.092, (cx + ox - 0.16, cy + oy + (0.05 if oy < 0 else -0.05), 0.842), m["mug_dark"], col, verts=16)

    # Dark green wine bottle center
    make_cyl(f"{prefix}_BottleBody", 0.042, 0.21, (cx + 0.18, cy + 0.04, 0.91), m["bottle_glass"], col, verts=18)
    make_cyl(f"{prefix}_BottleNeck", 0.016, 0.12, (cx + 0.18, cy + 0.04, 1.06), m["bottle_glass"], col, verts=16)

    if has_notebook:
        make_box(f"{prefix}_Notebook", (0.28, 0.21, 0.025), (cx - 0.12, cy + 0.32, 0.81), m["binder_navy"], col, rot=(0, 0, -0.22), bevel=0.004, segments=1)
        make_box(f"{prefix}_NotePage", (0.24, 0.18, 0.01), (cx - 0.11, cy + 0.32, 0.824), m["paper"], col, rot=(0, 0, -0.18))


def build_armchair(prefix, loc, yaw, m, col):
    """Tufted oxblood leather observation armchair."""
    parent = bpy.data.objects.new(prefix, None)
    parent.location = Vector(loc)
    parent.rotation_euler = Euler((0.0, 0.0, yaw), "XYZ")
    link_to_collection(parent, col)

    def attach(obj):
        obj.parent = parent
        return obj

    for lx in (-0.34, 0.34):
        for ly in (-0.32, 0.32):
            attach(make_cyl(f"{prefix}_Foot_{lx}_{ly}", 0.036, 0.16, (lx, ly, 0.08), m["wood_dark"], col, r_top=0.048, verts=12))
    attach(make_box(f"{prefix}_Base", (0.86, 0.82, 0.22), (0.0, 0.0, 0.26), m["leather"], col, bevel=0.03, segments=2))
    attach(make_box(f"{prefix}_SeatCushion", (0.64, 0.66, 0.14), (0.0, 0.05, 0.42), m["leather"], col, bevel=0.04, segments=2))
    attach(make_box(f"{prefix}_ArmL", (0.15, 0.78, 0.28), (-0.38, 0.0, 0.48), m["leather"], col, bevel=0.045, segments=2))
    attach(make_box(f"{prefix}_ArmR", (0.15, 0.78, 0.28), (0.38, 0.0, 0.48), m["leather"], col, bevel=0.045, segments=2))
    attach(make_box(f"{prefix}_Back", (0.82, 0.22, 0.68), (0.0, -0.32, 0.68), m["leather"], col, rot=(-0.16, 0, 0), bevel=0.05, segments=2))


def build_lounge_nook(m, col):
    """Observation Lounge seating area facing the cliffside windows & woodstove."""
    # Deep alpine woven rug (Godot center around x=0.4, z=-3.6 -> Blender x=0.4, y=3.6)
    make_box("LoungeRug_Outer", (4.8, 3.8, 0.02), (0.2, 3.55, 0.01), m["rug_border"], col, bevel=0.005, segments=1)
    make_box("LoungeRug_Inner", (4.2, 3.2, 0.026), (0.2, 3.55, 0.013), m["rug_crimson"], col, bevel=0.005, segments=1)

    # Two leather armchairs angled toward the coffee table & cliff view
    build_armchair("Armchair_West", (-1.55, 3.65, 0.0), -1.18, m, col)
    build_armchair("Armchair_East", (1.95, 3.35, 0.0), 1.98, m, col)

    # Brass-and-walnut coffee table centered at (0.2, 3.55) -> Godot (0.2, 0, -3.55)
    tx, ty = 0.2, 3.55
    make_box("CoffeeTable_Top", (1.55, 0.88, 0.055), (tx, ty, 0.45), m["wood_table"], col, bevel=0.012, segments=2)
    make_box("CoffeeTable_Shelf", (1.36, 0.68, 0.03), (tx, ty, 0.16), m["wood_dark"], col)
    for lx in (-0.66, 0.66):
        for ly in (-0.34, 0.34):
            make_cyl(f"CoffeeLeg_{lx}_{ly}", 0.022, 0.44, (tx + lx, ty + ly, 0.22), m["brass"], col, verts=12)

    # HERO CLUE: Open glaciology survey binder with CRITICAL red stamp
    make_box("SurveyBinder_Cover", (0.44, 0.32, 0.026), (tx - 0.22, ty + 0.04, 0.49), m["binder_navy"], col, rot=(0, 0, 0.14), bevel=0.004, segments=1)
    make_box("SurveyBinder_PageL", (0.19, 0.27, 0.014), (tx - 0.32, ty + 0.025, 0.506), m["paper"], col, rot=(0, 0, 0.14))
    make_box("SurveyBinder_PageR", (0.19, 0.27, 0.014), (tx - 0.11, ty + 0.055, 0.506), m["paper"], col, rot=(0, 0, 0.14))
    make_box("SurveyBinder_Stamp", (0.09, 0.04, 0.006), (tx - 0.1, ty + 0.08, 0.516), m["stamp_red"], col, rot=(0, 0, 0.26))
    make_box("SurveyBinder_Tab", (0.045, 0.026, 0.004), (tx - 0.01, ty + 0.11, 0.514), m["tab_yellow"], col, rot=(0, 0, 0.14))

    # Folded topographic ridge map
    make_box("RidgeMap", (0.42, 0.3, 0.008), (tx + 0.34, ty - 0.08, 0.482), m["map_teal"], col, rot=(0, 0, -0.32))
    # Teacup + saucer
    make_cyl("Teacup_Saucer", 0.085, 0.014, (tx + 0.12, ty + 0.24, 0.485), m["ceramic"], col, verts=20)
    make_cyl("Teacup_Body", 0.045, 0.068, (tx + 0.12, ty + 0.24, 0.525), m["ceramic"], col, verts=18, r_top=0.052)

    # Tall brass floor lamp beside West armchair
    lx, ly = -2.15, 4.48
    make_cyl("FloorLamp_Base", 0.2, 0.04, (lx, ly, 0.02), m["brass"], col, verts=24)
    make_cyl("FloorLamp_Pole", 0.022, 1.56, (lx, ly, 0.8), m["brass"], col, verts=16)
    make_cyl("FloorLamp_Shade", 0.26, 0.32, (lx, ly, 1.58), m["shade_glow"], col, verts=24, r_top=0.14)
    make_sphere("FloorLamp_Bulb", 0.045, (lx, ly, 1.52), m["bulb_warm"], col)


def build_sideboard_and_art(m, col):
    """East-wall coffee credenza sideboard, framed alpine prints, sconces & intercom."""
    sx, sy = 6.32, -1.6  # Godot (6.32, 0, +1.6)
    make_box("Sideboard_Body", (0.62, 3.4, 0.82), (sx, sy, 0.48), m["wood_dark"], col, bevel=0.014, segments=1)
    make_box("Sideboard_Top", (0.7, 3.56, 0.065), (sx - 0.02, sy, 0.92), m["slate"], col, bevel=0.012, segments=1)
    for dy in (-1.35, -0.45, 0.45, 1.35):
        make_box(f"Sideboard_Door_{dy}", (0.04, 0.72, 0.56), (sx - 0.32, sy + dy, 0.44), m["wood_warm"], col, bevel=0.008, segments=1)
        make_box(f"Sideboard_Pull_{dy}", (0.04, 0.14, 0.03), (sx - 0.35, sy + dy, 0.64), m["brass"], col)
    # 4 legs
    for dy in (-1.52, 1.52):
        for dx in (-0.22, 0.22):
            make_box(f"Sideboard_Leg_{dx}_{dy}", (0.06, 0.06, 0.1), (sx + dx, sy + dy, 0.05), m["wood_dark"], col)

    # Vintage brass coffee urn on sideboard
    make_cyl("CoffeeUrn_Base", 0.11, 0.07, (sx - 0.04, sy + 0.82, 0.99), m["brass"], col, verts=20)
    make_cyl("CoffeeUrn_Tank", 0.135, 0.36, (sx - 0.04, sy + 0.82, 1.2), m["brass"], col, verts=24)
    make_cyl("CoffeeUrn_Lid", 0.14, 0.07, (sx - 0.04, sy + 0.82, 1.4), m["brass"], col, verts=20, r_top=0.04)
    make_box("CoffeeUrn_Spigot", (0.09, 0.03, 0.03), (sx - 0.21, sy + 0.82, 1.08), m["iron"], col)

    # Stacked porcelain saucers + stoneware mugs
    for i in range(4):
        make_cyl(f"SideSaucer_{i}", 0.088, 0.014, (sx - 0.02, sy + 0.12, 0.96 + i * 0.016), m["ceramic"], col, verts=18)
    for i, my in enumerate((-0.24, -0.42, -0.62)):
        make_cyl(f"SideMug_{i}", 0.044, 0.095, (sx - 0.08 + (i % 2) * 0.09, sy + my, 1.0), m["mug_dark"], col, verts=16)

    # Stack of vintage alpine survey magazines
    make_box("MagStack_1", (0.28, 0.34, 0.035), (sx - 0.04, sy - 1.18, 0.97), m["binder_navy"], col, rot=(0, 0, 0.12))
    make_box("MagStack_2", (0.26, 0.32, 0.025), (sx - 0.03, sy - 1.17, 1.0), m["paper"], col, rot=(0, 0, -0.08))

    # 3 framed alpine ridge paintings on East wall
    for idx, py in enumerate((-3.2, -1.6, 0.0)):
        pw = 1.08 if idx == 1 else 0.86
        ph = 0.72 if idx == 1 else 0.64
        make_box(f"Frame_{idx}", (0.06, pw + 0.12, ph + 0.12), (6.82, py, 2.28), m["brass"], col, bevel=0.008, segments=1)
        make_box(f"CanvasSky_{idx}", (0.025, pw, ph), (6.79, py, 2.28), m["painting_sky"], col)
        make_box(f"CanvasMtn_{idx}", (0.03, pw * 0.82, ph * 0.36), (6.782, py - 0.05, 2.13), m["painting_mtn"], col, rot=(0.24, 0, 0))
        make_box(f"CanvasPeak_{idx}", (0.032, pw * 0.28, ph * 0.18), (6.778, py + 0.08, 2.24), m["painting_peak"], col, rot=(0.45, 0, 0))

    # 2 brass wall sconces flanking the East prints
    for idx, py in enumerate((-4.25, 1.05)):
        make_cyl(f"SconcePlate_{idx}", 0.11, 0.04, (6.83, py, 2.28), m["brass"], col, rot=(0, math.pi / 2, 0), verts=16)
        make_box(f"SconceArm_{idx}", (0.18, 0.03, 0.03), (6.72, py, 2.26), m["brass"], col)
        make_sphere(f"SconceGlobe_{idx}", 0.09, (6.62, py, 2.34), m["bulb_warm"], col)

    # Vintage rotary intercom wall box (ties directly into Maya's PA echoes)
    make_box("IntercomBox", (0.1, 0.28, 0.38), (6.8, -3.55, 1.56), m["bronze"], col, bevel=0.01, segments=1)
    make_box("IntercomGrille", (0.02, 0.2, 0.14), (6.74, -3.55, 1.63), m["iron"], col)
    make_sphere("IntercomLED", 0.016, (6.74, -3.49, 1.48), m["led_amber"], col)
    make_cyl("IntercomDial", 0.04, 0.03, (6.74, -3.58, 1.46), m["brass"], col, rot=(0, math.pi / 2, 0), verts=16)


def build_pendant_lamps(m, col):
    """Two wide industrial-alpine pendant lamps over the dining tables."""
    for idx, (px, py) in enumerate(((-2.5, -1.35), (-2.5, 1.65))):
        # Canopy at tie-beam / ceiling line
        make_cyl(f"PendantCanopy_{idx}", 0.09, 0.06, (px, py, 4.32), m["iron"], col, verts=16)
        # Hanging cord down to z=2.55
        make_cyl(f"PendantCord_{idx}", 0.012, 1.72, (px, py, 3.46), m["iron"], col, verts=10)
        # Flared bronze shade
        make_cyl(f"PendantShade_{idx}", 0.38, 0.22, (px, py, 2.54), m["bronze"], col, verts=28, r_top=0.11)
        make_cyl(f"PendantTrim_{idx}", 0.39, 0.025, (px, py, 2.43), m["brass"], col, verts=28)
        make_sphere(f"PendantBulb_{idx}", 0.065, (px, py, 2.45), m["bulb_warm"], col)


def build_tripod_camera(m, col):
    """Elena Morales' DSLR camera on a tall tripod aimed toward the cliffside & lodge."""
    cx, cy = -5.35, 1.65  # Godot (-5.35, 0, -1.65)
    head_z = 1.46
    for i in range(3):
        ang = i * (2.0 * math.pi / 3.0) + 0.4
        fx = cx + math.cos(ang) * 0.46
        fy = cy + math.sin(ang) * 0.46
        mid = Vector(((cx + fx) * 0.5, (cy + fy) * 0.5, head_z * 0.5))
        vec = Vector((cx - fx, cy - fy, head_z))
        length = vec.length
        quat = vec.normalized().to_track_quat("Z", "Y")
        mesh = bpy.data.meshes.new(f"TripodLeg_{i}")
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.015, radius2=0.02, depth=length)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(f"TripodLeg_{i}", mesh)
        obj.location = mid
        obj.rotation_euler = quat.to_euler()
        obj.data.materials.append(m["iron"])
        link_to_collection(obj, col)

    make_cyl("TripodHead", 0.055, 0.09, (cx, cy, head_z + 0.04), m["iron"], col, verts=16)
    make_box("DSLR_Body", (0.16, 0.12, 0.11), (cx, cy, head_z + 0.13), m["camera_body"], col, rot=(0, 0, 0.55), bevel=0.01, segments=1)
    make_cyl("DSLR_Lens", 0.044, 0.15, (cx + 0.06, cy + 0.095, head_z + 0.13), m["iron"], col, rot=(math.pi / 2, 0, 0.55), verts=20)
    make_cyl("DSLR_Glass", 0.036, 0.02, (cx + 0.1, cy + 0.155, head_z + 0.13), m["lens_glass"], col, rot=(math.pi / 2, 0, 0.55), verts=20)


def build_lind_satchel(m, col):
    """Dr. Henrik Lind's leather sample satchel resting near the East armchair."""
    sx, sy = 2.75, 3.15
    make_box("LindSatchel_Body", (0.42, 0.18, 0.3), (sx, sy, 0.15), m["wood_warm"], col, rot=(0, 0, 0.42), bevel=0.025, segments=2)
    make_box("LindSatchel_Flap", (0.43, 0.2, 0.12), (sx, sy, 0.25), m["leather"], col, rot=(0, 0, 0.42), bevel=0.02, segments=2)
    make_box("LindSatchel_BuckleL", (0.04, 0.04, 0.07), (sx - 0.1, sy - 0.06, 0.2), m["brass"], col, rot=(0, 0, 0.42))
    make_box("LindSatchel_BuckleR", (0.04, 0.04, 0.07), (sx + 0.1, sy + 0.04, 0.2), m["brass"], col, rot=(0, 0, 0.42))


def build_lounge():
    clear_scene()
    col_arch = get_or_create_collection("Architecture")
    col_ext = get_or_create_collection("Exterior")
    col_furn = get_or_create_collection("Furniture")
    col_props = get_or_create_collection("Props")

    m = build_materials()

    build_shell_and_roof(m, col_arch)
    build_walls_and_windows(m, col_arch)
    build_exterior_terrace_and_pines(m, col_ext)
    build_woodstove_and_hearth(m, col_furn)
    build_lounge_nook(m, col_furn)
    build_sideboard_and_art(m, col_furn)
    build_pendant_lamps(m, col_props)
    build_tripod_camera(m, col_props)
    build_lind_satchel(m, col_props)

    # Two heavy rustic oak dining tables (West-Center)
    build_dining_table("DiningTable_South", -2.5, -1.35, m, col_furn, has_notebook=False)
    build_dining_table("DiningTable_North", -2.5, 1.65, m, col_furn, has_notebook=True)

    # 8 wooden dining chairs arranged naturally (one pulled slightly askew)
    build_chair("Chair_S1", (-3.35, -2.18, 0.0), 0.08, m, col_furn)
    build_chair("Chair_S2", (-2.5, -2.26, 0.0), -0.05, m, col_furn)
    build_chair("Chair_S3", (-1.65, -2.16, 0.0), 0.22, m, col_furn)
    build_chair("Chair_S4", (-3.35, -0.52, 0.0), math.pi + 0.12, m, col_furn)
    build_chair("Chair_N1", (-3.35, 0.86, 0.0), -0.1, m, col_furn)
    build_chair("Chair_N2", (-1.6, 0.72, 0.0), 0.68, m, col_furn)  # pulled out hurriedly
    build_chair("Chair_N3", (-3.35, 2.48, 0.0), math.pi - 0.08, m, col_furn)
    build_chair("Chair_N4", (-1.65, 2.46, 0.0), math.pi + 0.16, m, col_furn)

    BLEND_OUT.parent.mkdir(parents=True, exist_ok=True)
    GLB_OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))
    bpy.ops.export_scene.gltf(filepath=str(GLB_OUT), export_format="GLB", export_apply=True)
    print(f"Saved {BLEND_OUT} and exported {GLB_OUT}")


if __name__ == "__main__":
    build_lounge()
