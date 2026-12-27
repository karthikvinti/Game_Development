"""
Blender 4.3 headless script generating the detailed Boiler Room & Service Tunnel
for WHITEOUT: STATION 9 (Kestrel Ridge Station) and exporting to .glb for Godot 4.

Coordinate convention:
    Blender (X, Y, Z)  -->  Godot (X, Z, -Y)
    Room bounds (Blender):
        X: -6.0 (West generator) to +6.0 (East breaker/tunnel)  [12m wide]
        Y: -5.0 (South stairs)   to +5.0 (North boiler/hatch)   [10m deep]
        Z:  0.0 (floor)          to  4.0 (ceiling)

Run headless:
    blender --background --python assets/blender/scripts/build_boiler_room.py
"""

import math
from pathlib import Path
import bmesh
import bpy
from mathutils import Euler, Vector

ROOT = Path(__file__).resolve().parents[3]
BLEND_OUT = ROOT / "assets" / "blender" / "boiler_room.blend"
GLB_OUT = ROOT / "assets" / "models" / "boiler_room.glb"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_col(name):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c


def link(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def make_mat(name, color, roughness=0.72, metallic=0.0, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_box(name, size, loc, mat, col, rot=(0.0, 0.0, 0.0), bevel=0.0, segments=1):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segments, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    link(obj, col)
    return obj


def make_cyl(name, radius, depth, loc, mat, col, verts=22, rot=(0.0, 0.0, 0.0), r_top=None, smooth=True):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=verts,
        radius1=radius,
        radius2=(radius if r_top is None else r_top),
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
    link(obj, col)
    return obj


def make_sphere(name, radius, loc, mat, col, scale=(1, 1, 1), u=18, v=12):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=radius)
    if scale != (1, 1, 1):
        bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.data.materials.append(mat)
    link(obj, col)
    return obj


def make_valve_wheel(prefix, loc, rot, radius, mat, col):
    """Spoked red industrial gate-valve wheel."""
    parent = bpy.data.objects.new(prefix, None)
    parent.location = Vector(loc)
    parent.rotation_euler = Euler(rot, "XYZ")
    link(parent, col)

    # Rim torus approximated with ring segments
    segs = 16
    bm = bmesh.new()
    ring_pts = []
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        ring_pts.append(Vector((math.cos(a) * radius, 0.0, math.sin(a) * radius)))
    tube_r = radius * 0.14
    v_rings = []
    for i in range(segs):
        p = ring_pts[i]
        out = p.normalized()
        up = Vector((0.0, 1.0, 0.0))
        vr = []
        for j in range(8):
            b = 2.0 * math.pi * j / 8
            vr.append(bm.verts.new(p + (out * math.cos(b) + up * math.sin(b)) * tube_r))
        v_rings.append(vr)
    for i in range(segs):
        r0, r1 = v_rings[i], v_rings[(i + 1) % segs]
        for j in range(8):
            nj = (j + 1) % 8
            bm.faces.new([r0[j], r0[nj], r1[nj], r1[j]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(f"{prefix}_Rim")
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    rim = bpy.data.objects.new(f"{prefix}_Rim", mesh)
    rim.data.materials.append(mat)
    rim.parent = parent
    link(rim, col)

    for k in range(3):
        sp = make_cyl(f"{prefix}_Spoke_{k}", radius * 0.08, radius * 1.9, (0, 0, 0), mat, col, verts=8, rot=(0, k * math.pi / 3.0, 0))
        sp.parent = parent
    hub = make_cyl(f"{prefix}_Hub", radius * 0.22, radius * 0.35, (0, 0, 0), mat, col, verts=12, rot=(math.pi / 2, 0, 0))
    hub.parent = parent


def build_materials():
    return {
        "concrete_floor": make_mat("ConcreteFloor", (0.14, 0.145, 0.155), roughness=0.72),
        "concrete_wall": make_mat("ConcreteWall", (0.2, 0.21, 0.22), roughness=0.9),
        "brick_dark": make_mat("BrickDado", (0.24, 0.125, 0.105), roughness=0.92),
        "puddle": make_mat("WetPuddle", (0.07, 0.085, 0.1), roughness=0.06, metallic=0.15),
        "iron": make_mat("DarkIron", (0.09, 0.095, 0.105), roughness=0.48, metallic=0.82),
        "steel": make_mat("WeatheredSteel", (0.28, 0.3, 0.33), roughness=0.42, metallic=0.85),
        "boiler_steel": make_mat("BoilerSteel", (0.13, 0.15, 0.165), roughness=0.44, metallic=0.84),
        "copper": make_mat("AgedCopper", (0.58, 0.31, 0.18), roughness=0.38, metallic=0.88),
        "brass": make_mat("AgedBrass", (0.74, 0.56, 0.23), roughness=0.28, metallic=0.88),
        "valve_red": make_mat("ValveRed", (0.58, 0.09, 0.08), roughness=0.44, metallic=0.25),
        "gen_yellow": make_mat("GeneratorYellow", (0.64, 0.44, 0.1), roughness=0.48, metallic=0.25),
        "hazard_yellow": make_mat("HazardYellow", (0.8, 0.62, 0.1), roughness=0.68),
        "hazard_black": make_mat("HazardBlack", (0.06, 0.06, 0.065), roughness=0.72),
        "wood_bench": make_mat("BenchTimber", (0.24, 0.145, 0.085), roughness=0.68),
        "clock_face": make_mat("ClockFace", (0.86, 0.83, 0.76), roughness=0.5),
        "rubber": make_mat("RubberBlack", (0.05, 0.05, 0.055), roughness=0.88),
        "orange_grip": make_mat("OrangeGrip", (0.82, 0.29, 0.07), roughness=0.62),
        "paper": make_mat("SurveyTag", (0.88, 0.85, 0.78), roughness=0.84),
        "oil_stain": make_mat("OilGrease", (0.04, 0.036, 0.032), roughness=0.28),
        "ember_glow": make_mat(
            "BoilerEmbers",
            (1.0, 0.4, 0.08),
            roughness=0.4,
            emission=(1.0, 0.38, 0.05),
            emission_strength=11.0,
        ),
        "bulb_amber": make_mat(
            "IndustrialAmber",
            (1.0, 0.8, 0.46),
            roughness=0.2,
            emission=(1.0, 0.68, 0.28),
            emission_strength=7.0,
        ),
        "bulb_cool": make_mat(
            "EmergencyCool",
            (0.76, 0.88, 1.0),
            roughness=0.2,
            emission=(0.56, 0.78, 1.0),
            emission_strength=5.5,
        ),
        "led_red": make_mat(
            "PilotRed",
            (0.95, 0.18, 0.12),
            roughness=0.2,
            emission=(1.0, 0.16, 0.1),
            emission_strength=6.0,
        ),
        "exit_glow": make_mat(
            "ExitAmber",
            (0.96, 0.74, 0.38),
            roughness=0.3,
            emission=(0.98, 0.66, 0.24),
            emission_strength=3.0,
        ),
    }


def build_shell(m, col):
    # Concrete floor & ceiling
    make_box("Floor", (12.4, 10.4, 0.2), (0, 0, -0.1), m["concrete_floor"], col)
    make_box("Ceiling", (12.4, 10.4, 0.2), (0, 0, 4.1), m["concrete_wall"], col)

    # Center steel drainage grate trench along Y
    make_box("DrainChannel", (0.58, 9.2, 0.014), (0.0, 0.0, 0.005), m["iron"], col)
    for i in range(28):
        gy = -4.2 + i * 0.31
        make_box(f"DrainBar_{i:02d}", (0.54, 0.08, 0.018), (0.0, gy, 0.008), m["steel"], col)

    # Damp floor puddles near boiler & hatch
    make_box("Puddle_Boiler", (1.6, 1.2, 0.008), (-0.8, 1.1, 0.004), m["puddle"], col, bevel=0.003)
    make_box("Puddle_Hatch", (1.1, 0.9, 0.008), (3.85, 3.85, 0.004), m["puddle"], col, bevel=0.003)

    # Painted safety walkway lines
    for sx in (-1.2, 1.2):
        make_box(f"WalkLine_{sx}", (0.07, 8.6, 0.006), (sx, -0.3, 0.003), m["hazard_yellow"], col)

    # 4 structural walls: upper weathered concrete + lower dark brick dado
    walls = [
        ("North", (12.2, 0.28, 4.2), (0.0, 5.0, 2.0), (11.9, 0.08, 1.2), (0.0, 4.84, 0.6)),
        ("South", (12.2, 0.28, 4.2), (0.0, -5.0, 2.0), (11.9, 0.08, 1.2), (0.0, -4.84, 0.6)),
        ("West", (0.28, 10.2, 4.2), (-6.0, 0.0, 2.0), (0.08, 9.9, 1.2), (-5.84, 0.0, 0.6)),
        ("East", (0.28, 10.2, 4.2), (6.0, 0.0, 2.0), (0.08, 9.9, 1.2), (5.84, 0.0, 0.6)),
    ]
    for name, wsize, wloc, dsize, dloc in walls:
        make_box(f"Wall_{name}", wsize, wloc, m["concrete_wall"], col)
        make_box(f"Dado_{name}", dsize, dloc, m["brick_dark"], col)

    # Structural steel I-beam pilasters & ceiling girders
    for py in (-3.2, 0.0, 3.2):
        make_box(f"Girder_{py}", (11.9, 0.24, 0.34), (0.0, py, 3.84), m["iron"], col, bevel=0.01)
        for sx in (-5.82, 5.82):
            make_box(f"Pilaster_{sx}_{py}", (0.22, 0.24, 4.0), (sx, py, 2.0), m["iron"], col, bevel=0.008)

    # Heavy South steel fire door back to Grand Lobby (Blender y = -4.82 -> Godot z = +4.82)
    make_box("LobbyDoorFrame", (1.62, 0.2, 2.48), (0.0, -4.86, 1.24), m["iron"], col, bevel=0.012)
    make_box("LobbyDoorLeaf", (1.32, 0.14, 2.34), (0.0, -4.82, 1.17), m["steel"], col, bevel=0.01)
    make_box("LobbyDoorKick", (1.28, 0.03, 0.28), (0.0, -4.74, 0.18), m["iron"], col)
    make_box("LobbyDoorBar", (0.92, 0.08, 0.07), (0.0, -4.7, 1.06), m["hazard_yellow"], col, bevel=0.008)
    make_box("LobbyDoorSlit", (0.36, 0.04, 0.24), (0.0, -4.74, 1.72), m["exit_glow"], col)
    make_box("ExitSignBox", (0.78, 0.12, 0.22), (0.0, -4.76, 2.66), m["iron"], col)
    make_box("ExitSignGlow", (0.68, 0.04, 0.14), (0.0, -4.69, 2.66), m["exit_glow"], col)

    # Caged industrial ceiling pendant lamps
    lamps = [
        (-2.2, 0.4, m["bulb_amber"]),
        (2.4, -0.6, m["bulb_amber"]),
        (3.4, 3.3, m["bulb_cool"]),
    ]
    for idx, (lx, ly, bmat) in enumerate(lamps):
        make_cyl(f"LampRod_{idx}", 0.018, 0.85, (lx, ly, 3.62), m["iron"], col, verts=10)
        make_cyl(f"LampShade_{idx}", 0.28, 0.14, (lx, ly, 3.16), m["steel"], col, verts=20, r_top=0.1)
        make_sphere(f"LampBulb_{idx}", 0.085, (lx, ly, 3.04), bmat, col)


def build_boiler(m, col):
    """Massive horizontal riveted alpine boiler tank (North-West side)."""
    bx, by, bz = -1.9, 2.85, 1.52  # Godot (-1.9, 1.52, -2.85)
    # Concrete cradle piers
    for dx in (-1.25, 1.25):
        make_box(f"BoilerCradle_{dx}", (0.48, 2.0, 1.15), (bx + dx, by, 0.575), m["concrete_wall"], col, bevel=0.02)
    # Main steel drum along X
    make_cyl("BoilerTank", 1.12, 3.9, (bx, by, bz), m["boiler_steel"], col, verts=32, rot=(0, math.pi / 2, 0))
    # Domed end caps
    for side in (-1, 1):
        make_sphere(f"BoilerCap_{side}", 1.12, (bx + side * 1.95, by, bz), m["boiler_steel"], col, scale=(0.36, 1.0, 1.0), u=28, v=16)
    # Steel reinforcement rivet bands
    for dx in (-1.7, -0.6, 0.6, 1.7):
        make_cyl(f"BoilerBand_{dx}", 1.16, 0.12, (bx + dx, by, bz), m["iron"], col, verts=32, rot=(0, math.pi / 2, 0))
    # Glowing firebox hatch facing South (-Y) toward player
    make_cyl("BoilerFireboxRim", 0.34, 0.12, (bx + 0.65, by - 1.11, bz - 0.12), m["iron"], col, verts=20, rot=(math.pi / 2, 0, 0))
    make_cyl("BoilerFireGlow", 0.25, 0.08, (bx + 0.65, by - 1.15, bz - 0.12), m["ember_glow"], col, verts=18, rot=(math.pi / 2, 0, 0))
    # Vertical flue stack climbing cleanly into ceiling
    make_cyl("BoilerFlue", 0.32, 1.65, (bx - 1.1, by + 0.15, 3.25), m["iron"], col, verts=22)
    make_cyl("BoilerFlueCollar", 0.38, 0.12, (bx - 1.1, by + 0.15, 3.94), m["steel"], col, verts=22)
    # Pressure gauges along front
    for idx, gx in enumerate((bx - 0.9, bx - 0.15, bx + 1.35)):
        make_cyl(f"GaugeStem_{idx}", 0.025, 0.32, (gx, by - 1.05, bz + 0.72), m["brass"], col, verts=10, rot=(0.45, 0, 0))
        make_cyl(f"GaugeRim_{idx}", 0.11, 0.06, (gx, by - 1.12, bz + 0.88), m["brass"], col, verts=18, rot=(math.pi / 2, 0, 0))
        make_cyl(f"GaugeFace_{idx}", 0.088, 0.03, (gx, by - 1.145, bz + 0.88), m["clock_face"], col, verts=18, rot=(math.pi / 2, 0, 0))
    # Two spoked red valve wheels
    make_valve_wheel("BoilerValve_Main", (bx - 0.45, by - 1.24, 1.48), (0, 0, 0), 0.22, m["valve_red"], col)
    make_valve_wheel("BoilerValve_Side", (bx + 2.25, by - 0.2, 1.45), (0, 0, math.pi / 2), 0.18, m["valve_red"], col)


def build_generator(m, col):
    """Backup diesel generator on West wall (Blender x=-4.15, y=-1.35 -> Godot x=-4.15, z=+1.35)."""
    gx, gy = -4.15, -1.35
    make_box("GenDripPan", (1.65, 3.0, 0.08), (gx, gy, 0.04), m["iron"], col, bevel=0.01)
    for dx in (-0.62, 0.62):
        for dy in (-1.1, 1.1):
            make_box(f"GenMount_{dx}_{dy}", (0.2, 0.2, 0.12), (gx + dx, gy + dy, 0.12), m["rubber"], col)
    make_box("GenBody", (1.28, 2.55, 1.18), (gx, gy, 0.77), m["gen_yellow"], col, bevel=0.04, segments=2)
    make_box("GenRoof", (1.36, 2.62, 0.1), (gx, gy, 1.4), m["iron"], col, bevel=0.015)
    # Louvered front radiator slats
    for i in range(6):
        make_box(f"GenGrille_{i}", (0.94, 0.05, 0.06), (gx, gy - 1.28, 0.46 + i * 0.12), m["iron"], col)
    # Exhaust pipe up to ceiling
    make_cyl("GenExhaust", 0.095, 2.65, (gx - 0.32, gy + 0.85, 2.75), m["steel"], col, verts=16)
    # Side meter console facing East (+X) toward room
    make_box("GenConsole", (0.14, 0.74, 0.56), (gx + 0.68, gy - 0.35, 1.02), m["steel"], col, bevel=0.01)
    make_cyl("GenMeter", 0.09, 0.04, (gx + 0.76, gy - 0.45, 1.1), m["clock_face"], col, verts=16, rot=(0, math.pi / 2, 0))
    make_sphere("GenPilotLED", 0.024, (gx + 0.76, gy - 0.2, 1.14), m["led_red"], col)
    # Oil stain beneath base
    make_box("GenOilStain", (0.95, 0.72, 0.006), (gx + 0.75, gy + 0.3, 0.003), m["oil_stain"], col)


def build_pipes(m, col):
    """Insulated copper & iron pipes crisscrossing walls and overhead ceiling."""
    # Overhead copper steam mains running East–West
    for idx, (py, pz, rad, pmat) in enumerate((
        (3.2, 3.25, 0.11, m["copper"]),
        (2.7, 3.45, 0.085, m["steel"]),
        (0.8, 3.55, 0.075, m["copper"]),
    )):
        make_cyl(f"PipeOverhead_{idx}", rad, 11.4, (0.0, py, pz), pmat, col, verts=16, rot=(0, math.pi / 2, 0))
        for fx in (-3.6, -1.2, 1.2, 3.6):
            make_cyl(f"PipeFlange_{idx}_{fx}", rad * 1.38, 0.07, (fx, py, pz), m["iron"], col, verts=16, rot=(0, math.pi / 2, 0))

    # Vertical copper risers flanking the hidden hatch
    for rx in (2.45, 5.15):
        make_cyl(f"PipeRiser_{rx}", 0.095, 3.8, (rx, 4.45, 1.9), m["copper"], col, verts=16)
        for rz in (0.9, 2.1, 3.2):
            make_cyl(f"PipeRiserCollar_{rx}_{rz}", 0.13, 0.06, (rx, 4.45, rz), m["iron"], col, verts=16)


def build_shaft_hatch(m, col):
    """Hidden circular riveted steel bulkhead hatch to Lower Monitoring Shaft."""
    hx, hy, hz = 3.85, 4.82, 1.35  # Godot (3.85, 1.35, -4.82)
    # Hazard chevron surround frame
    make_box("HatchFrame", (2.15, 0.14, 2.25), (hx, hy + 0.03, hz), m["hazard_yellow"], col, bevel=0.01)
    for i in range(5):
        make_box(f"HatchStripeL_{i}", (0.16, 0.16, 0.18), (hx - 1.0, hy + 0.03, 0.52 + i * 0.42), m["hazard_black"], col)
        make_box(f"HatchStripeR_{i}", (0.16, 0.16, 0.18), (hx + 1.0, hy + 0.03, 0.52 + i * 0.42), m["hazard_black"], col)
    # Heavy riveted circular bulkhead hatch
    make_cyl("HatchRing", 0.92, 0.18, (hx, hy - 0.02, hz), m["iron"], col, verts=28, rot=(math.pi / 2, 0, 0))
    make_cyl("HatchDoor", 0.8, 0.16, (hx, hy - 0.08, hz), m["boiler_steel"], col, verts=28, rot=(math.pi / 2, 0, 0))
    # 8 perimeter lug bolts
    for i in range(8):
        a = i * math.pi / 4.0
        make_cyl(
            f"HatchBolt_{i}",
            0.035,
            0.08,
            (hx + math.cos(a) * 0.86, hy - 0.12, hz + math.sin(a) * 0.86),
            m["brass"],
            col,
            verts=8,
            rot=(math.pi / 2, 0, 0),
        )
    # Spoked steel locking wheel
    make_valve_wheel("HatchLockWheel", (hx, hy - 0.24, hz), (0, 0, 0), 0.28, m["brass"], col)
    # Grease stain at foot of hatch indicating recent opening
    make_box("HatchGrease", (0.8, 0.35, 0.006), (hx, hy - 0.42, 0.003), m["oil_stain"], col)


def build_second_clock(m, col):
    """Industrial wall clock frozen at 22:18 — mirrors the Grand Lobby clock."""
    cx, cy, cz = 1.5, 4.82, 2.75  # Godot (1.5, 2.75, -4.82)
    make_cyl("BClockRim", 0.38, 0.1, (cx, cy, cz), m["iron"], col, verts=28, rot=(math.pi / 2, 0, 0))
    make_cyl("BClockFace", 0.32, 0.06, (cx, cy - 0.04, cz), m["clock_face"], col, verts=28, rot=(math.pi / 2, 0, 0))
    # 12 crisp hour tick marks on dial face (front of face = cy - 0.07)
    for i in range(12):
        ang = i * (math.pi / 6.0)
        tx = cx + math.sin(ang) * 0.265
        tz = cz + math.cos(ang) * 0.265
        major = (i % 3 == 0)
        make_box(
            f"BClockTick_{i}",
            (0.022 if major else 0.015, 0.014, 0.062 if major else 0.038),
            (tx, cy - 0.076, tz),
            m["hazard_black"],
            col,
            rot=(0.0, ang, 0.0),
        )
    # Exact 22:18 (10:18) hands rotated around Blender +Y (+Z tilts toward +X clockwise!)
    hour_ang = math.radians(-51.0)
    min_ang = math.radians(108.0)
    make_box(
        "BClockHour",
        (0.034, 0.02, 0.19),
        (cx + math.sin(hour_ang) * 0.082, cy - 0.088, cz + math.cos(hour_ang) * 0.082),
        m["hazard_black"],
        col,
        rot=(0.0, hour_ang, 0.0),
    )
    make_box(
        "BClockMin",
        (0.022, 0.02, 0.26),
        (cx + math.sin(min_ang) * 0.115, cy - 0.098, cz + math.cos(min_ang) * 0.115),
        m["hazard_black"],
        col,
        rot=(0.0, min_ang, 0.0),
    )
    make_sphere("BClockPin", 0.026, (cx, cy - 0.106, cz), m["valve_red"], col)


def build_breaker_panel(m, col):
    """East-wall auxiliary breaker cabinet (interactive 3-relay puzzle base)."""
    px, py, pz = 5.75, -0.35, 1.58  # Godot (5.75, 1.58, +0.35)
    make_box("BreakerBody", (0.28, 1.48, 1.24), (px, py, pz), m["steel"], col, bevel=0.015)
    make_box("BreakerBezel", (0.06, 1.32, 1.08), (px - 0.15, py, pz), m["iron"], col, bevel=0.01)
    # Thick steel conduit running up into overhead pipe tray toward shaft hatch
    make_cyl("BreakerConduit", 0.045, 2.0, (px - 0.02, py + 0.45, 3.0), m["iron"], col, verts=12)
    make_box("BreakerWarning", (0.02, 0.42, 0.12), (px - 0.19, py, pz + 0.4), m["hazard_yellow"], col)


def build_workbench(m, col):
    """Steel maintenance workbench with red toolbox & insulated wire cutters."""
    wx, wy = 3.85, -2.9  # Godot (3.85, 0, +2.9)
    make_box("BenchTop", (2.4, 0.9, 0.08), (wx, wy, 0.88), m["wood_bench"], col, bevel=0.012)
    make_box("BenchShelf", (2.2, 0.72, 0.04), (wx, wy, 0.28), m["steel"], col)
    for dx in (-1.08, 1.08):
        for dy in (-0.36, 0.36):
            make_box(f"BenchLeg_{dx}_{dy}", (0.07, 0.07, 0.86), (wx + dx, wy + dy, 0.43), m["iron"], col)
    # Red steel toolbox
    make_box("ToolboxBody", (0.58, 0.28, 0.26), (wx - 0.65, wy + 0.08, 1.05), m["valve_red"], col, rot=(0, 0, 0.14), bevel=0.01)
    make_box("ToolboxHandle", (0.28, 0.04, 0.04), (wx - 0.65, wy + 0.08, 1.2), m["steel"], col, rot=(0, 0, 0.14))
    # Insulated orange-handled wire cutters (links directly to Soren's red herring!)
    make_box("CuttersHandleL", (0.18, 0.028, 0.022), (wx + 0.32, wy - 0.12, 0.935), m["orange_grip"], col, rot=(0, 0, 0.32))
    make_box("CuttersHandleR", (0.18, 0.028, 0.022), (wx + 0.32, wy - 0.04, 0.935), m["orange_grip"], col, rot=(0, 0, -0.32))
    make_box("CuttersJaw", (0.09, 0.055, 0.02), (wx + 0.44, wy - 0.08, 0.935), m["steel"], col)
    # Clipboard with Maya's clipped survey tag
    make_box("Clipboard", (0.28, 0.36, 0.016), (wx + 0.78, wy + 0.12, 0.93), m["wood_bench"], col, rot=(0, 0, -0.24))
    make_box("ClipPaper", (0.23, 0.3, 0.008), (wx + 0.78, wy + 0.12, 0.94), m["paper"], col, rot=(0, 0, -0.24))
    # Brass oil can
    make_cyl("OilCanBase", 0.068, 0.11, (wx - 0.08, wy + 0.16, 0.975), m["brass"], col, verts=16, r_top=0.04)
    make_cyl("OilCanSpout", 0.012, 0.16, (wx - 0.08, wy + 0.16, 1.09), m["brass"], col, verts=10, r_top=0.004)


def build_all():
    clear_scene()
    c_arch = get_col("Architecture")
    c_mach = get_col("Machinery")
    c_prop = get_col("Props")

    m = build_materials()
    build_shell(m, c_arch)
    build_boiler(m, c_mach)
    build_generator(m, c_mach)
    build_pipes(m, c_mach)
    build_shaft_hatch(m, c_prop)
    build_second_clock(m, c_prop)
    build_breaker_panel(m, c_prop)
    build_workbench(m, c_prop)

    BLEND_OUT.parent.mkdir(parents=True, exist_ok=True)
    GLB_OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))
    bpy.ops.export_scene.gltf(filepath=str(GLB_OUT), export_format="GLB", export_apply=True)
    print(f"Saved {BLEND_OUT} and exported {GLB_OUT}")


if __name__ == "__main__":
    build_all()
