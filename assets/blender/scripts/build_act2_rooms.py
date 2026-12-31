"""
Blender 4.3 headless script generating detailed mobile-friendly PBR .glb environments for
Act II of WHITEOUT: STATION 9:
  1. assets/models/lower_shaft.glb  (Lower Shaft underground industrial tunnel)
  2. assets/models/room_204.glb     (Room 204 Radio Archive)

Coordinate convention (Blender glTF export_yup=True):
    Blender (X, Y, Z)  -->  Godot (X, Z, -Y)
    So Godot (gx, gy, gz)  <--  Blender (gx, -gz, gy)

Run headless:
    blender --background --python assets/blender/scripts/build_act2_rooms.py
"""

import math
from pathlib import Path
import bmesh
import bpy
from mathutils import Euler, Vector

ROOT = Path(__file__).resolve().parents[3]
MODELS_DIR = ROOT / "assets" / "models"
MODELS_DIR.mkdir(parents=True, exist_ok=True)
PREVIEW_DIR = Path("/tmp")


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


def make_cyl(name, radius, depth, loc, mat, col, verts=18, rot=(0.0, 0.0, 0.0), r_top=None, smooth=True):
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


def make_ring(name, major_r, minor_r, loc, rot, mat, col, major_segs=18, minor_segs=8):
    bm = bmesh.new()
    v_rings = []
    for i in range(major_segs):
        a = 2.0 * math.pi * i / major_segs
        center = Vector((math.cos(a) * major_r, 0.0, math.sin(a) * major_r))
        out = Vector((math.cos(a), 0.0, math.sin(a)))
        up = Vector((0.0, 1.0, 0.0))
        vr = []
        for j in range(minor_segs):
            b = 2.0 * math.pi * j / minor_segs
            vr.append(bm.verts.new(center + (out * math.cos(b) + up * math.sin(b)) * minor_r))
        v_rings.append(vr)
    for i in range(major_segs):
        r0, r1 = v_rings[i], v_rings[(i + 1) % major_segs]
        for j in range(minor_segs):
            nj = (j + 1) % minor_segs
            bm.faces.new([r0[j], r0[nj], r1[nj], r1[j]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    link(obj, col)
    return obj


def make_valve_wheel(prefix, loc, rot, radius, mat, col):
    make_ring(f"{prefix}_Rim", radius, radius * 0.14, loc, rot, mat, col, 14, 7)
    parent = bpy.data.objects.new(prefix, None)
    parent.location = Vector(loc)
    parent.rotation_euler = Euler(rot, "XYZ")
    link(parent, col)
    for k in range(3):
        sp = make_cyl(f"{prefix}_Sp_{k}", radius * 0.08, radius * 1.9, (0, 0, 0), mat, col, verts=8, rot=(0, k * math.pi / 3.0, 0))
        sp.parent = parent
    hub = make_cyl(f"{prefix}_Hub", radius * 0.22, radius * 0.32, (0, 0, 0), mat, col, verts=10, rot=(math.pi / 2, 0, 0))
    hub.parent = parent


def export_glb(out_path):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.data.objects:
        if obj.type in ("MESH", "EMPTY"):
            obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )
    print(f"[OK] Exported {out_path} ({out_path.stat().st_size // 1024} KB)")


def render_preview(cam_loc, target_loc, out_png, lights):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.filepath = str(out_png)
    scene.world = bpy.data.worlds.new("PreviewWorld")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.04, 0.055, 0.08, 1.0)
        bg.inputs["Strength"].default_value = 0.7

    for name, loc, color, energy in lights:
        ld = bpy.data.lights.new(name, type="POINT")
        ld.color = color
        ld.energy = energy
        lo = bpy.data.objects.new(name, ld)
        lo.location = Vector(loc)
        scene.collection.objects.link(lo)

    cd = bpy.data.cameras.new("PrevCam")
    cd.lens = 24
    co = bpy.data.objects.new("PrevCam", cd)
    co.location = Vector(cam_loc)
    direction = Vector(target_loc) - Vector(cam_loc)
    co.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(co)
    scene.camera = co
    bpy.ops.render.render(write_still=True)
    print(f"[OK] Rendered preview {out_png}")


def build_lower_shaft():
    clear_scene()
    col_shell = get_col("Shell")
    col_pipes = get_col("Pipes")
    col_props = get_col("Props")

    m_floor = make_mat("ShaftFloor", (0.13, 0.145, 0.165), roughness=0.78)
    m_puddle = make_mat("ShaftPuddle", (0.06, 0.08, 0.105), roughness=0.08, metallic=0.18)
    m_conc = make_mat("ShaftConcrete", (0.20, 0.22, 0.25), roughness=0.92)
    m_dado = make_mat("ShaftDado", (0.15, 0.175, 0.195), roughness=0.82)
    m_steel = make_mat("ShaftSteel", (0.30, 0.34, 0.38), roughness=0.44, metallic=0.82)
    m_iron = make_mat("ShaftIron", (0.11, 0.12, 0.135), roughness=0.52, metallic=0.80)
    m_rust = make_mat("ShaftRust", (0.38, 0.21, 0.14), roughness=0.70, metallic=0.48)
    m_copper = make_mat("ShaftCopper", (0.56, 0.31, 0.19), roughness=0.38, metallic=0.86)
    m_red = make_mat("ShaftRed", (0.62, 0.12, 0.10), roughness=0.46, metallic=0.22)
    m_wood = make_mat("ShaftTimber", (0.34, 0.23, 0.14), roughness=0.80)
    m_crate = make_mat("ShaftCrate", (0.40, 0.29, 0.17), roughness=0.86)
    m_teal = make_mat("ShaftTeal", (0.14, 0.42, 0.44), roughness=0.48, metallic=0.35)
    m_yellow = make_mat("ShaftHazardY", (0.82, 0.62, 0.12), roughness=0.66)
    m_black = make_mat("ShaftHazardB", (0.06, 0.065, 0.075), roughness=0.72)
    m_paper = make_mat("ShaftPaper", (0.90, 0.85, 0.72), roughness=0.88)
    m_orange = make_mat("ShaftOrange", (0.88, 0.34, 0.09), roughness=0.58)
    m_brass = make_mat("ShaftBrass", (0.76, 0.58, 0.24), roughness=0.30, metallic=0.85)
    m_bulb = make_mat("ShaftAmberBulb", (1.0, 0.82, 0.50), roughness=0.2, emission=(1.0, 0.72, 0.34), emission_strength=8.0)
    m_led_g = make_mat("ShaftGreenLED", (0.28, 0.96, 0.58), roughness=0.2, emission=(0.24, 0.92, 0.52), emission_strength=5.5)
    m_led_r = make_mat("ShaftRedLED", (0.98, 0.28, 0.20), roughness=0.2, emission=(0.98, 0.24, 0.16), emission_strength=5.5)
    m_cable = make_mat("ShaftCable", (0.07, 0.08, 0.09), roughness=0.82)

    # 1. Room Shell (12m x 10m x 4m)
    make_box("Floor", (12.4, 10.4, 0.2), (0, 0, -0.1), m_floor, col_shell)
    make_box("Ceiling", (12.4, 10.4, 0.2), (0, 0, 4.1), m_conc, col_shell)
    make_box("WallNorth", (12.4, 0.25, 4.2), (0, 5.05, 2.0), m_conc, col_shell)
    make_box("WallSouth", (12.4, 0.25, 4.2), (0, -5.05, 2.0), m_conc, col_shell)
    make_box("WallWest", (0.25, 10.4, 4.2), (-6.05, 0, 2.0), m_conc, col_shell)
    make_box("WallEast", (0.25, 10.4, 4.2), (6.05, 0, 2.0), m_conc, col_shell)

    # Darker concrete lower dado band + trim strip
    for nm, sz, loc in [
        ("DadoN", (12.0, 0.06, 1.15), (0, 4.91, 0.575)),
        ("DadoS", (12.0, 0.06, 1.15), (0, -4.91, 0.575)),
        ("DadoW", (0.06, 10.0, 1.15), (-5.91, 0, 0.575)),
        ("DadoE", (0.06, 10.0, 1.15), (5.91, 0, 0.575)),
        ("TrimN", (12.0, 0.09, 0.06), (0, 4.90, 1.16)),
        ("TrimS", (12.0, 0.09, 0.06), (0, -4.90, 1.16)),
        ("TrimW", (0.09, 10.0, 0.06), (-5.90, 0, 1.16)),
        ("TrimE", (0.09, 10.0, 0.06), (5.90, 0, 1.16)),
    ]:
        make_box(nm, sz, loc, m_dado, col_shell)

    # Steel structural I-beam arches (ribs at X = -3.8, 0, +3.8)
    for i, rx in enumerate((-4.2, -1.6, 1.6, 4.2)):
        make_box(f"RibCeil_{i}", (0.24, 9.9, 0.28), (rx, 0, 3.86), m_iron, col_shell)
        make_box(f"RibN_{i}", (0.24, 0.22, 4.0), (rx, 4.82, 2.0), m_iron, col_shell)
        make_box(f"RibS_{i}", (0.24, 0.22, 4.0), (rx, -4.82, 2.0), m_iron, col_shell)

    # Wet floor puddles (smooth, clear of winch plinth)
    make_cyl("Puddle_1", 0.92, 0.008, (-1.85, 2.15, 0.004), m_puddle, col_shell, verts=24)
    make_cyl("Puddle_2", 0.78, 0.008, (2.25, -1.55, 0.004), m_puddle, col_shell, verts=24)

    # Subtle hazard chevron strip in front of Room 204 bulkhead (Godot z = -4.25 -> Blender y = +4.25)
    for i in range(7):
        sx = -1.2 + i * 0.4
        make_box(f"Haz_{i}", (0.2, 0.34, 0.014), (sx, 4.25, 0.007), m_yellow if i % 2 == 0 else m_black, col_shell)

    # 2. Ceiling Pipes & Valves
    for i, (py, pz, r, mat) in enumerate([
        (4.35, 3.46, 0.16, m_rust),
        (3.85, 3.52, 0.10, m_copper),
        (-3.85, 3.38, 0.14, m_steel),
        (-4.35, 3.12, 0.09, m_rust),
    ]):
        make_cyl(f"Pipe_{i}", r, 11.7, (0, py, pz), mat, col_pipes, verts=14, rot=(0, math.pi / 2, 0))
        for fx in (-4.0, -1.3, 1.3, 4.0):
            make_cyl(f"Flange_{i}_{fx}", r * 1.28, 0.07, (fx, py, pz), m_iron, col_pipes, verts=12, rot=(0, math.pi / 2, 0))

    # Red valves along north pipe
    make_valve_wheel("ValveNorth1", (-2.6, 4.18, 3.46), (0, 0, 0), 0.22, m_red, col_pipes)
    make_valve_wheel("ValveNorth2", (2.6, 4.18, 3.46), (0, 0, 0), 0.22, m_red, col_pipes)

    # West & East vertical drainpipes
    for i, (px, py) in enumerate([(-5.65, 3.8), (-5.65, -2.5), (5.65, 3.2), (4.85, -2.65)]):
        make_cyl(f"VPipe_{i}", 0.08, 3.9, (px, py, 1.95), m_rust if i % 2 == 0 else m_steel, col_pipes, verts=12)

    # Overhead caged pendant worklamp (Godot 0, 3.55, 0)
    make_cyl("LampRod", 0.025, 0.45, (0, 0, 3.78), m_iron, col_pipes, verts=8)
    make_cyl("LampShade", 0.34, 0.18, (0, 0, 3.56), m_iron, col_pipes, verts=14, r_top=0.14)
    make_cyl("LampBulb", 0.10, 0.18, (0, 0, 3.42), m_bulb, col_pipes, verts=12)
    make_ring("LampCage", 0.15, 0.012, (0, 0, 3.38), (math.pi / 2, 0, 0), m_steel, col_pipes, 10, 6)

    # 3. Room 204 Bulkhead Frame (Godot z = -4.75 -> Blender y = +4.75)
    make_box("DoorFrameTop", (2.1, 0.38, 0.26), (0, 4.80, 2.66), m_steel, col_shell, bevel=0.02)
    make_box("DoorFrameL", (0.24, 0.38, 2.6), (-0.82, 4.80, 1.3), m_steel, col_shell, bevel=0.02)
    make_box("DoorFrameR", (0.24, 0.38, 2.6), (0.82, 4.80, 1.3), m_steel, col_shell, bevel=0.02)
    make_box("DoorStenc", (0.95, 0.08, 0.24), (0, 4.65, 2.94), m_teal, col_shell)
    make_box("DoorBeacon", (0.22, 0.16, 0.14), (0, 4.64, 2.72), m_led_r, col_shell)
    make_box("Threshold204", (1.85, 0.45, 0.06), (0, 4.62, 0.03), m_iron, col_shell)

    # 4. Boiler Room Access Ladder (Godot z = +4.75 -> Blender y = -4.75)
    make_box("LadRailL", (0.06, 0.08, 3.85), (-0.34, -4.68, 1.925), m_steel, col_props)
    make_box("LadRailR", (0.06, 0.08, 3.85), (0.34, -4.68, 1.925), m_steel, col_props)
    for k in range(11):
        make_cyl(f"LadRung_{k}", 0.022, 0.68, (0, -4.68, 0.32 + k * 0.32), m_rust, col_props, verts=8, rot=(0, math.pi / 2, 0))
    for hz in (2.3, 3.0, 3.7):
        make_ring(f"LadHoop_{hz}", 0.42, 0.018, (0, -4.35, hz), (math.pi / 2, 0, 0), m_iron, col_props, 12, 6)

    # 5. Center Workbench & Logbook (Godot (0, 0, -0.4) -> Blender (0, 0.4, 0))
    bx, by = 0.0, 0.4
    make_box("BenchTop", (1.92, 0.96, 0.09), (bx, by, 0.88), m_wood, col_props, bevel=0.015)
    make_box("BenchShelf", (1.76, 0.82, 0.05), (bx, by, 0.28), m_wood, col_props)
    for lx in (-0.82, 0.82):
        for ly in (-0.36, 0.36):
            make_box(f"BenchLeg_{lx}_{ly}", (0.09, 0.09, 0.84), (bx + lx, by + ly, 0.42), m_iron, col_props)
    # Oil can + wrench + open logbook
    make_cyl("OilCan", 0.075, 0.19, (bx - 0.56, by + 0.12, 0.39), m_red, col_props, verts=12)
    make_box("ToolBox", (0.42, 0.22, 0.18), (bx + 0.52, by - 0.08, 1.01), m_red, col_props, bevel=0.015)
    make_box("LogCover", (0.48, 0.34, 0.025), (bx, by, 0.938), m_teal, col_props)
    make_box("LogPageL", (0.21, 0.29, 0.02), (bx - 0.11, by, 0.956), m_paper, col_props)
    make_box("LogPageR", (0.21, 0.29, 0.02), (bx + 0.11, by, 0.956), m_paper, col_props)

    # 6. Broken Winch Machinery (Godot (-3.85, 0, -1.65) -> Blender (-3.85, 1.65, 0))
    wx, wy = -3.85, 1.65
    make_box("WinchPlinth", (1.55, 1.35, 0.14), (wx, wy, 0.07), m_iron, col_props, bevel=0.02)
    make_box("WinchBase", (1.28, 1.05, 0.72), (wx, wy, 0.50), m_rust, col_props, bevel=0.03)
    make_box("WinchSideL", (0.14, 0.92, 0.72), (wx - 0.48, wy, 1.10), m_steel, col_props)
    make_box("WinchSideR", (0.14, 0.92, 0.72), (wx + 0.48, wy, 1.10), m_steel, col_props)
    make_cyl("WinchDrum", 0.34, 0.84, (wx, wy, 1.14), m_steel, col_props, verts=16, rot=(0, math.pi / 2, 0))
    for cx in (-0.28, -0.14, 0.0, 0.14, 0.28):
        make_ring(f"WinchCoil_{cx}", 0.36, 0.026, (wx + cx, wy, 1.14), (0, math.pi / 2, 0), m_iron, col_props, 14, 6)
    make_cyl("WinchGear", 0.44, 0.09, (wx + 0.60, wy, 1.14), m_brass, col_props, verts=14, rot=(0, math.pi / 2, 0))
    make_cyl("WinchFiber", 0.035, 0.38, (wx + 0.18, wy - 0.52, 0.92), m_orange, col_props, verts=8, rot=(0.6, 0.2, 0.4))

    # 7. Suspicious Splice Box (Godot (5.45, 1.45, -0.8) -> Blender (5.45, 0.8, 1.45))
    sx, sy, sz = 5.66, 0.8, 1.45
    make_box("SpliceBox", (0.34, 0.88, 1.02), (sx, sy, sz), m_steel, col_props, bevel=0.02)
    make_box("SpliceDoor", (0.04, 0.78, 0.90), (sx - 0.18, sy, sz), m_iron, col_props)
    make_box("SpliceLED1", (0.05, 0.06, 0.06), (sx - 0.20, sy - 0.22, sz + 0.32), m_led_g, col_props)
    make_box("SpliceLED2", (0.05, 0.06, 0.06), (sx - 0.20, sy - 0.08, sz + 0.32), m_led_r, col_props)
    # Bypass cable climbing straight to ceiling and north toward Room 204
    make_cyl("BypassCableV", 0.038, 1.85, (sx - 0.06, sy + 0.32, sz + 1.18), m_cable, col_pipes, verts=10)
    make_cyl("BypassCableN", 0.038, 4.05, (sx - 0.06, sy + 2.34, 3.26), m_cable, col_pipes, verts=10, rot=(math.pi / 2, 0, 0))

    # 8. Maya's Equipment Crate (Godot (-4.2, 0, 2.2) -> Blender (-4.2, -2.2, 0))
    kx, ky = -4.2, -2.2
    make_box("CrateBody", (1.22, 0.98, 0.78), (kx, ky, 0.39), m_crate, col_props, bevel=0.02)
    make_box("CrateLid", (1.28, 1.04, 0.12), (kx, ky, 0.82), m_wood, col_props, bevel=0.015)
    make_box("CrateBand", (1.25, 0.22, 0.80), (kx, ky, 0.40), m_teal, col_props)
    for clx in (-0.38, 0.38):
        make_box(f"CrateClasp_{clx}", (0.09, 0.06, 0.16), (kx + clx, ky + 0.50, 0.76), m_brass, col_props)
    make_ring("RopeCoil", 0.22, 0.04, (kx + 0.86, ky - 0.18, 0.05), (math.pi / 2, 0, 0), m_wood, col_props, 12, 6)

    # 9. Hidden Loose Wall Panel (Godot (4.35, 1.15, 2.65) -> Blender (4.35, -2.65, 1.15))
    hx, hy, hz = 4.35, -2.65, 1.15
    make_box("PanelRecess", (0.72, 0.10, 0.68), (hx, hy, hz), m_black, col_props)
    make_box("PanelPlate", (0.68, 0.06, 0.64), (hx - 0.04, hy - 0.08, hz), m_rust, col_props, rot=(0, 0, 0.16), bevel=0.01)
    make_box("PanelHandle", (0.14, 0.05, 0.05), (hx - 0.22, hy - 0.12, hz), m_brass, col_props)

    # Small side crate stack for visual grounding
    make_box("SmallCrate1", (0.75, 0.65, 0.55), (-4.7, -3.5, 0.275), m_wood, col_props, rot=(0, 0, 0.22), bevel=0.015)
    make_box("SmallCrate2", (0.58, 0.52, 0.44), (4.8, 3.8, 0.22), m_rust, col_props, rot=(0, 0, -0.35), bevel=0.015)

    out_glb = MODELS_DIR / "lower_shaft.glb"
    export_glb(out_glb)
    render_preview(
        (-2.2, -4.1, 2.3),
        (0.6, 2.5, 1.0),
        PREVIEW_DIR / "shaft_preview.png",
        [
            ("WorkL", (0, 0, 3.1), (1.0, 0.80, 0.52), 280),
            ("DoorL", (0, 4.1, 2.6), (0.96, 0.34, 0.24), 110),
            ("CoolL", (-4.2, -2.0, 2.2), (0.48, 0.72, 0.96), 130),
        ],
    )


def build_room_204():
    clear_scene()
    col_shell = get_col("Shell")
    col_furn = get_col("Furniture")
    col_gear = get_col("RadioGear")

    m_floor = make_mat("R204Floor", (0.19, 0.145, 0.11), roughness=0.72)
    m_rug = make_mat("R204Rug", (0.28, 0.14, 0.12), roughness=0.94)
    m_wall = make_mat("R204Wall", (0.22, 0.27, 0.30), roughness=0.88)
    m_panel = make_mat("R204Walnut", (0.24, 0.16, 0.105), roughness=0.68)
    m_wood = make_mat("R204Mahogany", (0.35, 0.22, 0.135), roughness=0.58)
    m_metal = make_mat("R204Metal", (0.30, 0.36, 0.42), roughness=0.40, metallic=0.78)
    m_safe = make_mat("R204Safe", (0.17, 0.19, 0.23), roughness=0.38, metallic=0.82)
    m_brass = make_mat("R204Brass", (0.80, 0.62, 0.26), roughness=0.28, metallic=0.88)
    m_chrome = make_mat("R204Chrome", (0.76, 0.80, 0.84), roughness=0.20, metallic=0.92)
    m_cork = make_mat("R204Cork", (0.52, 0.36, 0.22), roughness=0.92)
    m_paper = make_mat("R204Paper", (0.92, 0.87, 0.75), roughness=0.86)
    m_card_b = make_mat("R204BlueCard", (0.36, 0.58, 0.74), roughness=0.84)
    m_yarn = make_mat("R204RedYarn", (0.78, 0.14, 0.12), roughness=0.70)
    m_teal = make_mat("R204TealGlow", (0.36, 0.94, 0.86), roughness=0.2, emission=(0.24, 0.90, 0.82), emission_strength=6.5)
    m_amber = make_mat("R204AmberGlow", (1.0, 0.80, 0.38), roughness=0.2, emission=(1.0, 0.72, 0.24), emission_strength=6.0)
    m_dark = make_mat("R204Dark", (0.08, 0.09, 0.11), roughness=0.75)

    # 1. Room Shell (12m x 10m x 4m)
    make_box("Floor", (12.4, 10.4, 0.2), (0, 0, -0.1), m_floor, col_shell)
    make_box("Rug", (5.4, 3.8, 0.025), (0, -0.3, 0.012), m_rug, col_shell)
    make_box("RugTrim", (5.6, 4.0, 0.018), (0, -0.3, 0.009), m_brass, col_shell)
    make_box("Ceiling", (12.4, 10.4, 0.2), (0, 0, 4.1), m_wall, col_shell)
    make_box("WallNorth", (12.4, 0.25, 4.2), (0, 5.05, 2.0), m_wall, col_shell)
    make_box("WallSouth", (12.4, 0.25, 4.2), (0, -5.05, 2.0), m_wall, col_shell)
    make_box("WallWest", (0.25, 10.4, 4.2), (-6.05, 0, 2.0), m_wall, col_shell)
    make_box("WallEast", (0.25, 10.4, 4.2), (6.05, 0, 2.0), m_wall, col_shell)

    # Walnut dado paneling & crown trim
    for nm, sz, loc in [
        ("DadoN", (12.0, 0.06, 1.08), (0, 4.91, 0.54)),
        ("DadoS", (12.0, 0.06, 1.08), (0, -4.91, 0.54)),
        ("DadoW", (0.06, 10.0, 1.08), (-5.91, 0, 0.54)),
        ("DadoE", (0.06, 10.0, 1.08), (5.91, 0, 0.54)),
        ("RailN", (12.0, 0.10, 0.07), (0, 4.89, 1.09)),
        ("RailS", (12.0, 0.10, 0.07), (0, -4.89, 1.09)),
        ("RailW", (0.10, 10.0, 0.07), (-5.89, 0, 1.09)),
        ("RailE", (0.10, 10.0, 0.07), (5.89, 0, 1.09)),
    ]:
        make_box(nm, sz, loc, m_panel, col_shell)

    # Ceiling acoustic wood beams
    for bx in (-3.8, -1.25, 1.25, 3.8):
        make_box(f"CeilBeam_{bx}", (0.22, 9.8, 0.22), (bx, 0, 3.88), m_panel, col_shell)

    # Hanging twin amber lamps
    for lx in (-2.4, 2.4):
        make_cyl(f"PendantRod_{lx}", 0.02, 0.72, (lx, 0.6, 3.62), m_brass, col_shell, verts=8)
        make_cyl(f"PendantShade_{lx}", 0.30, 0.16, (lx, 0.6, 3.24), m_metal, col_shell, verts=14, r_top=0.11)
        make_cyl(f"PendantBulb_{lx}", 0.08, 0.12, (lx, 0.6, 3.12), m_amber, col_shell, verts=10)

    # Framed alpine blueprint poster on north wall above radio desk
    make_box("BlueprintFrame", (2.6, 0.06, 1.28), (-0.18, 4.88, 2.66), m_panel, col_shell)
    make_box("BlueprintCanvas", (2.42, 0.04, 1.12), (-0.18, 4.85, 2.66), m_card_b, col_shell)
    make_box("BlueprintLine1", (1.8, 0.02, 0.03), (-0.18, 4.82, 2.83), m_paper, col_shell)
    make_box("BlueprintLine2", (1.4, 0.02, 0.03), (-0.33, 4.82, 2.50), m_paper, col_shell)
    # Station clock above doorway south wall
    make_cyl("ExitFrameTop", 0.02, 0.02, (0, -4.85, 3.0), m_dark, col_shell, verts=6)
    make_box("ExitTrimTop", (1.82, 0.32, 0.20), (0, -4.84, 2.60), m_metal, col_shell)
    make_box("ExitTrimL", (0.20, 0.32, 2.52), (-0.78, -4.84, 1.26), m_metal, col_shell)
    make_box("ExitTrimR", (0.20, 0.32, 2.52), (0.78, -4.84, 1.26), m_metal, col_shell)

    # 2. Main Radio Console Desk (Godot (0, 0, -3.55) -> Blender (0, 3.55, 0))
    dx, dy = 0.0, 3.55
    make_box("RadioDeskTop", (4.72, 1.42, 0.10), (dx, dy, 0.92), m_wood, col_furn, bevel=0.02)
    make_box("RadioDeskMod", (4.42, 0.12, 0.80), (dx, dy + 0.52, 0.48), m_panel, col_furn)
    for lx in (-2.12, -0.75, 0.75, 2.12):
        make_box(f"RDeskLeg_{lx}", (0.14, 1.18, 0.88), (dx + lx, dy, 0.44), m_panel, col_furn)
    # Chair slightly pulled out
    make_cyl("ChairBase", 0.28, 0.06, (-0.1, 2.38, 0.03), m_metal, col_furn, verts=12)
    make_cyl("ChairPost", 0.045, 0.44, (-0.1, 2.38, 0.26), m_metal, col_furn, verts=10)
    make_box("ChairSeat", (0.50, 0.48, 0.09), (-0.1, 2.38, 0.50), m_rug, col_furn, rot=(0, 0, 0.22), bevel=0.02)
    make_box("ChairBack", (0.48, 0.08, 0.52), (-0.15, 2.16, 0.79), m_rug, col_furn, rot=(-0.12, 0, 0.22), bevel=0.02)

    # Shortwave Radio Tuner dial bar + antenna clear of blueprint
    make_box("RadioBody", (1.22, 0.74, 0.64), (0, dy, 1.29), m_metal, col_gear, bevel=0.025)
    make_box("RadioDialGlow", (0.78, 0.05, 0.24), (0, dy - 0.37, 1.40), m_teal, col_gear)
    make_box("RadioDialNeedle", (0.022, 0.06, 0.23), (-0.12, dy - 0.38, 1.40), m_yarn, col_gear)
    make_box("RadioDialScale", (0.68, 0.056, 0.022), (0, dy - 0.378, 1.40), m_dark, col_gear)
    make_box("RadioSpeaker", (0.42, 0.04, 0.18), (-0.30, dy - 0.37, 1.14), m_dark, col_gear)
    for kx in (0.04, 0.22, 0.40):
        make_cyl(f"RadioKnob_{kx}", 0.055, 0.08, (kx, dy - 0.40, 1.14), m_brass, col_gear, verts=12, rot=(math.pi / 2, 0, 0))
    make_cyl("RadioAnt", 0.014, 1.45, (0.58, dy + 0.18, 2.26), m_chrome, col_gear, verts=8, r_top=0.005)

    # 4. Coded Archive Journal (Godot (-1.65, 1.15, -3.45) -> Blender (-1.65, 3.45, 1.15))
    make_box("JournalCover", (0.60, 0.46, 0.06), (-1.65, 3.45, 1.00), m_wood, col_gear, rot=(0, 0, -0.14), bevel=0.01)
    make_box("JournalPages", (0.54, 0.41, 0.045), (-1.65, 3.45, 1.045), m_paper, col_gear, rot=(0, 0, -0.14))
    make_box("JournalTag", (0.16, 0.09, 0.018), (-1.60, 3.46, 1.075), m_amber, col_gear, rot=(0, 0, 0.12))
    # Brass banker's lamp beside journal
    make_cyl("LampBase204", 0.11, 0.04, (-2.12, 3.72, 0.99), m_brass, col_gear, verts=12)
    make_cyl("LampStem204", 0.02, 0.40, (-2.12, 3.72, 1.19), m_brass, col_gear, verts=8)
    make_box("LampShade204", (0.28, 0.16, 0.10), (-2.04, 3.62, 1.40), m_amber, col_gear, rot=(0.25, 0, -0.35), bevel=0.015)

    # 5. Reel-to-Reel Tape Deck (Godot (1.68, 1.25, -3.5) -> Blender (1.68, 3.5, 1.25))
    tx, ty = 1.68, 3.50
    make_box("TapeBody", (0.96, 0.64, 0.48), (tx, ty, 1.21), m_metal, col_gear, bevel=0.02)
    make_box("TapeFace", (0.88, 0.04, 0.38), (tx, ty - 0.32, 1.21), m_dark, col_gear)
    for rx, rmat in ((-0.24, m_brass), (0.24, m_chrome)):
        make_cyl(f"Reel_{rx}", 0.18, 0.05, (tx + rx, ty - 0.35, 1.32), rmat, col_gear, verts=16, rot=(math.pi / 2, 0, 0))
        make_cyl(f"ReelHub_{rx}", 0.05, 0.07, (tx + rx, ty - 0.35, 1.32), m_dark, col_gear, verts=10, rot=(math.pi / 2, 0, 0))
    make_box("TapeLED", (0.06, 0.04, 0.04), (tx, ty - 0.34, 1.07), m_amber, col_gear)

    # 6. Archive Desk Drawer (Godot (-4.15, 0, -0.6) -> Blender (-4.15, 0.6, 0))
    ax, ay = -4.15, 0.60
    make_box("ArchDeskTop", (1.46, 1.02, 0.08), (ax, ay, 0.88), m_wood, col_furn, bevel=0.015)
    make_box("ArchDeskBody", (1.36, 0.90, 0.82), (ax, ay, 0.43), m_panel, col_furn, bevel=0.01)
    for i, dz in enumerate((0.20, 0.46, 0.70)):
        out = 0.12 if i == 1 else 0.0
        make_box(f"Drawer_{i}", (1.18, 0.06, 0.20), (ax, ay - 0.45 - out, dz), m_wood, col_furn)
        make_box(f"Pull_{i}", (0.18, 0.05, 0.04), (ax, ay - 0.49 - out, dz), m_brass, col_furn)
    make_box("FolderStack", (0.34, 0.26, 0.12), (ax - 0.28, ay + 0.12, 0.98), m_paper, col_furn, rot=(0, 0, 0.18))

    # 7. Archive Wall Safe (Godot (4.45, 0, -2.5) -> Blender (4.45, 2.5, 0))
    fx, fy = 4.45, 2.50
    make_box("SafeBody", (1.02, 0.92, 1.24), (fx, fy, 0.62), m_safe, col_furn, bevel=0.03)
    make_box("SafeDoor", (0.86, 0.08, 1.08), (fx, fy - 0.47, 0.62), m_metal, col_furn, bevel=0.02)
    make_cyl("SafeDial", 0.11, 0.06, (fx - 0.14, fy - 0.53, 0.76), m_chrome, col_furn, verts=16, rot=(math.pi / 2, 0, 0))
    make_valve_wheel("SafeHandle", (fx + 0.18, fy - 0.54, 0.62), (0, 0, 0), 0.14, m_brass, col_furn)
    for hz in (0.30, 0.94):
        make_cyl(f"SafeHinge_{hz}", 0.04, 0.16, (fx + 0.44, fy - 0.48, hz), m_brass, col_furn, verts=10)

    # 8. Classified Symbol Cabinet (Godot (4.45, 0, 1.45) -> Blender (4.45, -1.45, 0))
    cx, cy = 4.45, -1.45
    make_box("CabBody", (1.02, 1.32, 1.98), (cx, cy, 0.99), m_wood, col_furn, bevel=0.025)
    make_box("CabCrown", (1.14, 1.44, 0.12), (cx, cy, 2.02), m_panel, col_furn, bevel=0.02)
    make_box("CabDoorL", (0.06, 0.58, 1.72), (cx - 0.51, cy - 0.31, 0.96), m_panel, col_furn)
    make_box("CabDoorR", (0.06, 0.58, 1.72), (cx - 0.51, cy + 0.31, 0.96), m_panel, col_furn)
    for i, gy in enumerate((-0.24, -0.08, 0.08, 0.24)):
        make_box(f"GlyphStud_{i}", (0.04, 0.08, 0.08), (cx - 0.55, cy + gy, 1.24), m_amber if i % 2 == 0 else m_teal, col_furn)

    # 9. Final Case Board (Godot (-3.95, 1.25, 2.3) -> Blender (-3.95, -2.3, 1.25))
    px, py, pz = -3.95, -2.30, 1.32
    make_box("BoardStandL", (0.12, 0.12, 1.15), (px, py - 0.88, 0.575), m_panel, col_furn)
    make_box("BoardStandR", (0.12, 0.12, 1.15), (px, py + 0.88, 0.575), m_panel, col_furn)
    make_box("BoardFrame", (0.14, 1.94, 1.44), (px, py, pz), m_wood, col_furn, bevel=0.02)
    make_box("BoardCork", (0.16, 1.76, 1.26), (px + 0.01, py, pz), m_cork, col_furn)
    # Pinned cards + red yarn
    cards = [
        (-0.56, 0.32, m_paper),
        (0.0, 0.38, m_card_b),
        (0.56, 0.26, m_paper),
        (-0.36, -0.26, m_amber),
        (0.32, -0.30, m_paper),
    ]
    for i, (cyo, czo, cm) in enumerate(cards):
        make_box(f"PinCard_{i}", (0.02, 0.30, 0.24), (px + 0.10, py + cyo, pz + czo), cm, col_furn, rot=(0.06 * ((i % 3) - 1), 0, 0))
    for i, (y0, z0, y1, z1) in enumerate([
        (-0.56, 0.32, 0.0, 0.38),
        (0.0, 0.38, 0.56, 0.26),
        (-0.56, 0.32, -0.36, -0.26),
        (0.0, 0.38, 0.32, -0.30),
    ]):
        mid = Vector((px + 0.115, py + (y0 + y1) * 0.5, pz + (z0 + z1) * 0.5))
        dv = Vector((0, y1 - y0, z1 - z0))
        ln = dv.length
        ang = math.atan2(dv.z, dv.y)
        make_box(f"Yarn_{i}", (0.012, ln, 0.012), mid, m_yarn, col_furn, rot=(ang, 0, 0))

    # 10. Open Filing Shelf (back-west corner — back panel + side posts so all binders show!)
    make_box("ShelfBack", (1.6, 0.05, 2.25), (-4.4, 4.70, 1.125), m_metal, col_furn)
    make_box("ShelfSideL", (0.06, 0.52, 2.25), (-5.17, 4.46, 1.125), m_metal, col_furn)
    make_box("ShelfSideR", (0.06, 0.52, 2.25), (-3.63, 4.46, 1.125), m_metal, col_furn)
    make_box("ShelfTopCap", (1.62, 0.54, 0.06), (-4.4, 4.46, 2.24), m_metal, col_furn)
    for sz in (0.12, 0.64, 1.16, 1.68):
        make_box(f"ShelfPlank_{sz}", (1.50, 0.48, 0.04), (-4.4, 4.46, sz), m_dark, col_furn)
        for bi in range(4):
            make_box(
                f"Binder_{sz}_{bi}",
                (0.14, 0.30, 0.36),
                (-4.88 + bi * 0.30, 4.46, sz + 0.20),
                m_card_b if (bi + int(sz * 10)) % 2 == 0 else m_rug,
                col_furn,
            )

    out_glb = MODELS_DIR / "room_204.glb"
    export_glb(out_glb)
    render_preview(
        (-1.4, -3.9, 2.25),
        (0.3, 3.2, 1.1),
        PREVIEW_DIR / "room204_preview.png",
        [
            ("RadL", (0, 2.6, 2.2), (0.42, 0.90, 0.88), 220),
            ("LampL", (-2.6, -1.0, 2.8), (1.0, 0.78, 0.46), 240),
            ("EastL", (3.6, -1.0, 2.5), (0.94, 0.74, 0.52), 180),
        ],
    )


if __name__ == "__main__":
    build_lower_shaft()
    build_room_204()
