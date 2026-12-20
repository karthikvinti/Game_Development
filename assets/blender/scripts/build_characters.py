"""
Blender 4.3 headless script generating sculpted, anatomically proportioned,
smooth-shaded human character .glb models for WHITEOUT: STATION 9.

Characters built:
    - Nadia Novak (hotel caretaker: wool cardigan, graying braid, steel glasses, brass key lanyard)
    - Dr. Henrik Lind (hydrologist: quilted navy parka, silver hair & beard)
    - Elena Morales (photographer: olive trench coat, draped crimson scarf, wavy dark hair, camera strap)
    - Soren Takahashi (technician: faded orange hi-vis jacket w/ reflective bands, knit beanie, oil gloves)

Coordinate convention:
    Character stands on Z=0, facing -Y in Blender  ==>  faces +Z in Godot (glTF +Y up).

Run headless:
    blender --background --python assets/blender/scripts/build_characters.py
"""

import math
from pathlib import Path
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
BLEND_OUT = ROOT / "assets" / "blender" / "characters.blend"
MODELS_DIR = ROOT / "assets" / "models"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, roughness=0.72, metallic=0.0, alpha=1.0, sheen=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
    if sheen > 0.0 and "Sheen Weight" in bsdf.inputs:
        bsdf.inputs["Sheen Weight"].default_value = sheen
    return mat


def finish_mesh(bm, name, mat, parent=None, smooth=True, subdiv=0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    if subdiv > 0:
        mod = obj.modifiers.new("Subsurf", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
    if parent is not None:
        obj.parent = parent
    return obj


def loft_rings(rings, name, mat, parent=None, segs=18, cap_bottom=True, cap_top=True, subdiv=1):
    """Create a smooth organic loft through (cx, cy, cz, rx, ry) elliptical rings."""
    bm = bmesh.new()
    vert_rings = []
    for cx, cy, cz, rx, ry in rings:
        ring = []
        for i in range(segs):
            a = 2.0 * math.pi * i / segs
            x = cx + math.cos(a) * rx
            y = cy + math.sin(a) * ry
            ring.append(bm.verts.new((x, y, cz)))
        vert_rings.append(ring)

    for r_idx in range(len(vert_rings) - 1):
        r0 = vert_rings[r_idx]
        r1 = vert_rings[r_idx + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new([r0[i], r0[ni], r1[ni], r1[i]])

    if cap_bottom and vert_rings:
        bm.faces.new(list(reversed(vert_rings[0])))
    if cap_top and vert_rings:
        bm.faces.new(vert_rings[-1])

    return finish_mesh(bm, name, mat, parent=parent, smooth=True, subdiv=subdiv)


def make_tube(points_radii, name, mat, parent=None, segs=12, cap=True, subdiv=1):
    """Sweep a circular tube along a list of ((x, y, z), radius) waypoints."""
    bm = bmesh.new()
    rings = []
    n = len(points_radii)
    for idx, (pt, rad) in enumerate(points_radii):
        p = Vector(pt)
        if idx == 0:
            tangent = (Vector(points_radii[1][0]) - p).normalized()
        elif idx == n - 1:
            tangent = (p - Vector(points_radii[idx - 1][0])).normalized()
        else:
            tangent = (Vector(points_radii[idx + 1][0]) - Vector(points_radii[idx - 1][0])).normalized()
        ref = Vector((0, 1, 0)) if abs(tangent.y) < 0.9 else Vector((1, 0, 0))
        side = tangent.cross(ref).normalized()
        up = side.cross(tangent).normalized()
        ring = []
        for i in range(segs):
            a = 2.0 * math.pi * i / segs
            v = p + (side * math.cos(a) + up * math.sin(a)) * rad
            ring.append(bm.verts.new(v))
        rings.append(ring)

    for r_idx in range(n - 1):
        r0, r1 = rings[r_idx], rings[r_idx + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new([r0[i], r0[ni], r1[ni], r1[i]])
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return finish_mesh(bm, name, mat, parent=parent, smooth=True, subdiv=subdiv)


def make_sphere(name, radius, loc, mat, parent=None, scale=(1, 1, 1), segs=16, v_segs=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=v_segs, radius=radius)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(loc), verts=bm.verts)
    return finish_mesh(bm, name, mat, parent=parent, smooth=True, subdiv=0)


def make_box(name, size, loc, mat, parent=None, rot=(0, 0, 0), bevel=0.004, subdiv=0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
    bmesh.ops.rotate(bm, verts=bm.verts, matrix=Euler(rot, "XYZ").to_matrix())
    bmesh.ops.translate(bm, vec=Vector(loc), verts=bm.verts)
    return finish_mesh(bm, name, mat, parent=parent, smooth=(bevel > 0.0), subdiv=subdiv)


def add_sculpted_head_and_face(prefix, head_z, skin_mat, hair_mat, eye_mat, lip_mat, brow_mat, parent, scale=1.0):
    """Build an anatomically contoured head facing -Y with jaw, nose, eyes, brows, ears & lips."""
    s = scale
    # Sculpted neck + chin + cranium loft
    head_rings = [
        (0.0, 0.015 * s, head_z - 0.145 * s, 0.056 * s, 0.056 * s),
        (0.0, 0.012 * s, head_z - 0.105 * s, 0.054 * s, 0.056 * s),
        (0.0, -0.018 * s, head_z - 0.088 * s, 0.062 * s, 0.072 * s),  # chin/jaw base
        (0.0, -0.014 * s, head_z - 0.055 * s, 0.078 * s, 0.094 * s),  # lower jaw
        (0.0, -0.006 * s, head_z - 0.015 * s, 0.088 * s, 0.104 * s),  # cheekbones
        (0.0, -0.002 * s, head_z + 0.032 * s, 0.091 * s, 0.108 * s),  # brow level
        (0.0, 0.008 * s, head_z + 0.082 * s, 0.086 * s, 0.102 * s),   # forehead/cranium
        (0.0, 0.014 * s, head_z + 0.118 * s, 0.062 * s, 0.075 * s),
        (0.0, 0.015 * s, head_z + 0.132 * s, 0.025 * s, 0.03 * s),
    ]
    loft_rings(head_rings, f"{prefix}_Head", skin_mat, parent=parent, segs=20, subdiv=1)

    # Ears
    for side in (-1, 1):
        make_sphere(
            f"{prefix}_Ear_{side}",
            0.022 * s,
            (side * 0.088 * s, 0.008 * s, head_z + 0.002 * s),
            skin_mat,
            parent=parent,
            scale=(0.55, 0.9, 1.35),
        )

    # Sculpted nose bridge & tip (pointing toward -Y)
    make_tube(
        [
            ((0.0, -0.098 * s, head_z + 0.022 * s), 0.01 * s),
            ((0.0, -0.114 * s, head_z - 0.004 * s), 0.0125 * s),
            ((0.0, -0.108 * s, head_z - 0.017 * s), 0.011 * s),
        ],
        f"{prefix}_Nose",
        skin_mat,
        parent=parent,
        segs=10,
        subdiv=1,
    )

    # Eyes (sclera + dark iris)
    sclera = make_mat(f"{prefix}_Sclera", (0.86, 0.85, 0.82), roughness=0.22)
    for side in (-1, 1):
        ex = side * 0.033 * s
        make_sphere(f"{prefix}_EyeW_{side}", 0.0135 * s, (ex, -0.094 * s, head_z + 0.022 * s), sclera, parent=parent)
        make_sphere(f"{prefix}_Iris_{side}", 0.0072 * s, (ex, -0.1045 * s, head_z + 0.022 * s), eye_mat, parent=parent)
        # Subtle eyebrow arch
        make_tube(
            [
                ((ex - side * 0.016 * s, -0.098 * s, head_z + 0.044 * s), 0.005 * s),
                ((ex, -0.103 * s, head_z + 0.049 * s), 0.0058 * s),
                ((ex + side * 0.018 * s, -0.094 * s, head_z + 0.043 * s), 0.0042 * s),
            ],
            f"{prefix}_Brow_{side}",
            brow_mat,
            parent=parent,
            segs=8,
            subdiv=0,
        )

    # Sculpted lips
    make_tube(
        [
            ((-0.021 * s, -0.092 * s, head_z - 0.044 * s), 0.005 * s),
            ((0.0, -0.102 * s, head_z - 0.042 * s), 0.007 * s),
            ((0.021 * s, -0.092 * s, head_z - 0.044 * s), 0.005 * s),
        ],
        f"{prefix}_Lips",
        lip_mat,
        parent=parent,
        segs=8,
    )


def add_boots_and_legs(prefix, stance_x, pant_mat, boot_mat, sole_mat, parent, height_scale=1.0):
    """Smooth contoured trousers & rounded lace-up winter boots with soles."""
    hs = height_scale
    for side in (-1, 1):
        lx = side * stance_x
        # Boot sole
        make_box(
            f"{prefix}_Sole_{side}",
            (0.112, 0.255, 0.032),
            (lx, -0.035, 0.016),
            sole_mat,
            parent=parent,
            bevel=0.009,
        )
        # Rounded boot upper & toe box
        make_sphere(
            f"{prefix}_Toe_{side}",
            0.058,
            (lx, -0.088, 0.062),
            boot_mat,
            parent=parent,
            scale=(0.94, 1.32, 0.68),
        )
        boot_rings = [
            (lx, -0.008, 0.032, 0.054, 0.072),
            (lx, 0.002, 0.095, 0.052, 0.064),
            (lx, 0.006, 0.165 * hs, 0.058, 0.066),
        ]
        loft_rings(boot_rings, f"{prefix}_Boot_{side}", boot_mat, parent=parent, segs=16, subdiv=1)

        # Anatomically tapered trousers leg (ankle -> calf -> knee -> thigh)
        leg_rings = [
            (lx, 0.006, 0.155 * hs, 0.062, 0.066),
            (lx, 0.008, 0.34 * hs, 0.072, 0.076),
            (lx, -0.004, 0.49 * hs, 0.068, 0.072),  # knee slightly forward
            (lx, 0.0, 0.66 * hs, 0.082, 0.088),
            (lx * 0.92, 0.0, 0.85 * hs, 0.094, 0.096),
        ]
        loft_rings(leg_rings, f"{prefix}_Leg_{side}", pant_mat, parent=parent, segs=16, subdiv=1)


def add_relaxed_arms(prefix, shoulder_x, shoulder_z, sleeve_mat, hand_mat, parent, cuff_mat=None):
    """Smooth naturally bent sleeves with cuffs & sculpted hands (palm + thumb)."""
    for side in (-1, 1):
        p_sh = (side * shoulder_x, 0.01, shoulder_z)
        p_el = (side * (shoulder_x + 0.045), 0.028, shoulder_z - 0.285)
        p_wr = (side * (shoulder_x + 0.055), -0.032, shoulder_z - 0.55)
        make_tube(
            [(p_sh, 0.068), (p_el, 0.057), (p_wr, 0.047)],
            f"{prefix}_Arm_{side}",
            sleeve_mat,
            parent=parent,
            segs=14,
            subdiv=1,
        )
        if cuff_mat is not None:
            p_cf = (side * (shoulder_x + 0.053), -0.022, shoulder_z - 0.515)
            make_tube(
                [(p_cf, 0.051), (p_wr, 0.05)],
                f"{prefix}_Cuff_{side}",
                cuff_mat,
                parent=parent,
                segs=14,
                subdiv=0,
            )
        # Sculpted palm & fingers silhouette + thumb
        hx, hy, hz = side * (shoulder_x + 0.055), -0.04, shoulder_z - 0.625
        make_sphere(
            f"{prefix}_Hand_{side}",
            0.042,
            (hx, hy, hz),
            hand_mat,
            parent=parent,
            scale=(0.62, 0.92, 1.48),
        )
        make_sphere(
            f"{prefix}_Thumb_{side}",
            0.018,
            (hx - side * 0.022, hy - 0.026, hz + 0.022),
            hand_mat,
            parent=parent,
            scale=(0.7, 0.95, 1.45),
        )


def add_glasses(prefix, head_z, frame_mat, lens_mat, parent, scale=1.0):
    """Thin steel-rimmed glasses with transparent lenses, nose bridge & temple arms."""
    s = scale
    gy = -0.114 * s
    gz = head_z + 0.023 * s
    for side in (-1, 1):
        cx = side * 0.034 * s
        # Hollow wireframe rim using 4 thin tubes
        r_pts = [
            (cx - 0.022 * s, gy, gz + 0.015 * s),
            (cx + 0.022 * s, gy, gz + 0.015 * s),
            (cx + 0.022 * s, gy, gz - 0.015 * s),
            (cx - 0.022 * s, gy, gz - 0.015 * s),
        ]
        for i in range(4):
            make_tube(
                [(r_pts[i], 0.0026 * s), (r_pts[(i + 1) % 4], 0.0026 * s)],
                f"{prefix}_Rim_{side}_{i}",
                frame_mat,
                parent=parent,
                segs=6,
                subdiv=0,
            )
        # Subtle tinted glass pane
        make_box(
            f"{prefix}_Lens_{side}",
            (0.042 * s, 0.003 * s, 0.028 * s),
            (cx, gy + 0.002 * s, gz),
            lens_mat,
            parent=parent,
            bevel=0.0,
        )
        # Temple arm back to ear
        make_tube(
            [
                ((cx + side * 0.022 * s, gy, gz + 0.006 * s), 0.0022 * s),
                ((side * 0.088 * s, 0.012 * s, gz + 0.004 * s), 0.0022 * s),
            ],
            f"{prefix}_Temple_{side}",
            frame_mat,
            parent=parent,
            segs=6,
            subdiv=0,
        )
    # Bridge across nose
    make_tube(
        [((-0.012 * s, gy - 0.002 * s, gz + 0.004 * s), 0.0024 * s), ((0.012 * s, gy - 0.002 * s, gz + 0.004 * s), 0.0024 * s)],
        f"{prefix}_Bridge",
        frame_mat,
        parent=parent,
        segs=6,
        subdiv=0,
    )


def export_character(root_obj, filename):
    bpy.ops.object.select_all(action="DESELECT")
    objs = [root_obj] + list(root_obj.children_recursive)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = root_obj
    out_path = MODELS_DIR / filename
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
    )
    print(f"Exported {out_path}")


def build_nadia():
    root = bpy.data.objects.new("NadiaNovak", None)
    bpy.context.scene.collection.objects.link(root)

    skin = make_mat("Nadia_Skin", (0.74, 0.58, 0.48), roughness=0.58)
    lips = make_mat("Nadia_Lips", (0.58, 0.34, 0.31), roughness=0.52)
    eyes = make_mat("Nadia_Eyes", (0.14, 0.16, 0.17), roughness=0.14)
    hair = make_mat("Nadia_Hair", (0.28, 0.27, 0.26), roughness=0.78)
    cardigan = make_mat("Nadia_Cardigan", (0.21, 0.29, 0.36), roughness=0.92, sheen=0.4)
    shirt = make_mat("Nadia_Shirt", (0.76, 0.72, 0.65), roughness=0.88)
    pants = make_mat("Nadia_Pants", (0.13, 0.13, 0.16), roughness=0.86)
    boots = make_mat("Nadia_Boots", (0.1, 0.075, 0.055), roughness=0.48)
    sole = make_mat("Nadia_Sole", (0.045, 0.045, 0.048), roughness=0.88)
    brass = make_mat("Nadia_Brass", (0.78, 0.59, 0.24), roughness=0.26, metallic=0.9)
    steel = make_mat("Nadia_Steel", (0.55, 0.58, 0.63), roughness=0.25, metallic=0.92)
    lens = make_mat("Nadia_Lens", (0.72, 0.82, 0.88), roughness=0.06, metallic=0.1, alpha=0.22)
    cord = make_mat("Nadia_LanyardCord", (0.48, 0.13, 0.13), roughness=0.84)

    add_boots_and_legs("Nadia", 0.095, pants, boots, sole, root, height_scale=0.98)

    # Flared wool cardigan torso (drapes over upper hips)
    torso_rings = [
        (0.0, 0.005, 0.72, 0.195, 0.125),  # flared cardigan hem
        (0.0, 0.008, 0.88, 0.182, 0.118),  # hips
        (0.0, 0.006, 1.04, 0.156, 0.104),  # waist
        (0.0, -0.006, 1.24, 0.182, 0.118), # bust/chest
        (0.0, 0.002, 1.38, 0.205, 0.108),  # shoulders
        (0.0, 0.01, 1.445, 0.105, 0.088),  # neckline
    ]
    loft_rings(torso_rings, "Nadia_Cardigan", cardigan, parent=root, segs=22, subdiv=1)

    # Cream turtleneck peeking cleanly at collar & open V front
    make_tube(
        [((0.0, 0.012, 1.36), 0.072), ((0.0, 0.012, 1.485), 0.066)],
        "Nadia_Turtleneck",
        shirt,
        parent=root,
        segs=16,
    )
    make_box("Nadia_ShirtFront", (0.09, 0.032, 0.25), (0.0, -0.108, 1.29), shirt, parent=root, bevel=0.008)

    # Brass buttons down cardigan
    for bz in (1.14, 1.04, 0.94, 0.84):
        make_sphere(f"Nadia_Button_{bz:.2f}", 0.011, (0.0, -0.122 if bz > 1.0 else -0.128, bz), brass, parent=root)

    # Draped burgundy lanyard with brass key ring & two master keys
    make_tube(
        [
            ((-0.075, 0.015, 1.445), 0.007),
            ((-0.065, -0.105, 1.32), 0.007),
            ((0.0, -0.132, 1.19), 0.007),
            ((0.065, -0.105, 1.32), 0.007),
            ((0.075, 0.015, 1.445), 0.007),
        ],
        "Nadia_Lanyard",
        cord,
        parent=root,
        segs=8,
    )
    make_sphere("Nadia_KeyRing", 0.018, (0.0, -0.136, 1.168), brass, parent=root, scale=(1.0, 0.35, 1.0))
    make_box("Nadia_Key1", (0.014, 0.006, 0.058), (-0.01, -0.139, 1.132), brass, parent=root, rot=(0, 0.14, 0))
    make_box("Nadia_Key2", (0.014, 0.006, 0.05), (0.012, -0.139, 1.136), brass, parent=root, rot=(0, -0.18, 0))

    add_relaxed_arms("Nadia", 0.215, 1.365, cardigan, skin, root, cuff_mat=shirt)
    add_sculpted_head_and_face("Nadia", 1.59, skin, hair, eyes, lips, hair, root, scale=0.98)
    add_glasses("Nadia", 1.59, steel, lens, root, scale=0.98)

    # Swept graying hair cap + multi-segment tapered braid draped down back
    hair_rings = [
        (0.0, 0.025, 1.58, 0.095, 0.105),
        (0.0, 0.012, 1.65, 0.104, 0.118),
        (0.0, 0.014, 1.705, 0.092, 0.108),
        (0.0, 0.018, 1.735, 0.056, 0.068),
    ]
    loft_rings(hair_rings, "Nadia_HairCap", hair, parent=root, segs=20, subdiv=1)
    # Soft side bangs sweeping around temples
    for side in (-1, 1):
        make_tube(
            [
                ((side * 0.02, -0.092, 1.692), 0.022),
                ((side * 0.08, -0.058, 1.655), 0.024),
                ((side * 0.096, 0.005, 1.585), 0.02),
            ],
            f"Nadia_HairSide_{side}",
            hair,
            parent=root,
            segs=10,
        )
    # Articulated plait braid down upper back
    braid_pts = [
        ((0.0, 0.112, 1.59), 0.036),
        ((0.0, 0.132, 1.51), 0.032),
        ((0.0, 0.138, 1.41), 0.029),
        ((0.0, 0.134, 1.31), 0.024),
        ((0.0, 0.128, 1.24), 0.016),
    ]
    make_tube(braid_pts, "Nadia_Braid", hair, parent=root, segs=10)
    make_sphere("Nadia_HairTie", 0.024, (0.0, 0.132, 1.27), cord, parent=root, scale=(1.0, 1.0, 0.55))

    export_character(root, "nadia.glb")


def build_lind():
    root = bpy.data.objects.new("HenrikLind", None)
    bpy.context.scene.collection.objects.link(root)

    skin = make_mat("Lind_Skin", (0.76, 0.6, 0.5), roughness=0.6)
    lips = make_mat("Lind_Lips", (0.52, 0.32, 0.3), roughness=0.58)
    eyes = make_mat("Lind_Eyes", (0.18, 0.24, 0.29), roughness=0.14)
    hair = make_mat("Lind_SilverHair", (0.69, 0.71, 0.74), roughness=0.8)
    parka = make_mat("Lind_Parka", (0.085, 0.145, 0.26), roughness=0.64)
    parka_trim = make_mat("Lind_ParkaTrim", (0.06, 0.095, 0.17), roughness=0.72)
    turtle = make_mat("Lind_Turtleneck", (0.12, 0.12, 0.13), roughness=0.9)
    pants = make_mat("Lind_Pants", (0.12, 0.125, 0.145), roughness=0.86)
    boots = make_mat("Lind_Boots", (0.12, 0.08, 0.055), roughness=0.5)
    sole = make_mat("Lind_Sole", (0.045, 0.045, 0.048), roughness=0.88)
    brass = make_mat("Lind_Brass", (0.74, 0.56, 0.24), roughness=0.3, metallic=0.86)

    add_boots_and_legs("Lind", 0.112, pants, boots, sole, root, height_scale=1.04)

    # Heavy quilted navy alpine parka with subtle horizontal baffle ridges
    torso_rings = [
        (0.0, 0.005, 0.74, 0.228, 0.152),
        (0.0, 0.008, 0.90, 0.214, 0.142),
        (0.0, 0.006, 0.96, 0.222, 0.15),
        (0.0, 0.004, 1.06, 0.208, 0.142),
        (0.0, -0.004, 1.15, 0.224, 0.152),
        (0.0, -0.006, 1.28, 0.236, 0.156),
        (0.0, 0.0, 1.43, 0.242, 0.136),
        (0.0, 0.008, 1.505, 0.12, 0.105),
    ]
    loft_rings(torso_rings, "Lind_Parka", parka, parent=root, segs=22, subdiv=1)
    # Center storm flap & brass snaps
    make_box("Lind_Placket", (0.042, 0.025, 0.72), (0.0, -0.152, 1.12), parka_trim, parent=root, bevel=0.006)
    for bz in (1.38, 1.22, 1.06, 0.9):
        make_sphere(f"Lind_Snap_{bz:.2f}", 0.009, (0.0, -0.166, bz), brass, parent=root)
    # High collar & dark charcoal turtleneck
    make_tube(
        [((0.0, 0.015, 1.44), 0.118), ((0.0, 0.015, 1.535), 0.112)],
        "Lind_StormCollar",
        parka_trim,
        parent=root,
        segs=18,
    )
    make_tube(
        [((0.0, 0.012, 1.46), 0.072), ((0.0, 0.012, 1.56), 0.068)],
        "Lind_Turtleneck",
        turtle,
        parent=root,
        segs=16,
    )

    add_relaxed_arms("Lind", 0.248, 1.42, parka, skin, root, cuff_mat=parka_trim)
    add_sculpted_head_and_face("Lind", 1.66, skin, hair, eyes, lips, hair, root, scale=1.04)

    # Full sculpted silver hair & trimmed beard hugging jawline
    hair_rings = [
        (0.0, 0.024, 1.66, 0.098, 0.11),
        (0.0, 0.012, 1.725, 0.106, 0.12),
        (0.0, 0.014, 1.778, 0.092, 0.108),
        (0.0, 0.018, 1.805, 0.056, 0.068),
    ]
    loft_rings(hair_rings, "Lind_HairCap", hair, parent=root, segs=20, subdiv=1)
    beard_rings = [
        (0.0, -0.024, 1.555, 0.056, 0.072),
        (0.0, -0.022, 1.588, 0.078, 0.088),
        (0.0, -0.014, 1.622, 0.084, 0.084),
    ]
    loft_rings(beard_rings, "Lind_Beard", hair, parent=root, segs=18, subdiv=1)
    make_tube(
        [((-0.032, -0.098, 1.628), 0.011), ((0.0, -0.11, 1.632), 0.013), ((0.032, -0.098, 1.628), 0.011)],
        "Lind_Mustache",
        hair,
        parent=root,
        segs=8,
    )

    export_character(root, "lind.glb")


def build_elena():
    root = bpy.data.objects.new("ElenaMorales", None)
    bpy.context.scene.collection.objects.link(root)

    skin = make_mat("Elena_Skin", (0.68, 0.5, 0.39), roughness=0.55)
    lips = make_mat("Elena_Lips", (0.54, 0.28, 0.26), roughness=0.45)
    eyes = make_mat("Elena_Eyes", (0.14, 0.1, 0.08), roughness=0.12)
    hair = make_mat("Elena_Hair", (0.08, 0.055, 0.045), roughness=0.72)
    trench = make_mat("Elena_Trench", (0.24, 0.27, 0.18), roughness=0.76, sheen=0.25)
    trench_belt = make_mat("Elena_Belt", (0.17, 0.19, 0.12), roughness=0.78)
    scarf = make_mat("Elena_Scarf", (0.44, 0.1, 0.11), roughness=0.92, sheen=0.45)
    strap = make_mat("Elena_Strap", (0.09, 0.07, 0.055), roughness=0.52)
    boots = make_mat("Elena_Boots", (0.14, 0.095, 0.065), roughness=0.48)
    sole = make_mat("Elena_Sole", (0.045, 0.045, 0.048), roughness=0.88)
    brass = make_mat("Elena_Brass", (0.76, 0.58, 0.25), roughness=0.28, metallic=0.88)
    pants = make_mat("Elena_Pants", (0.11, 0.11, 0.12), roughness=0.86)

    add_boots_and_legs("Elena", 0.092, pants, boots, sole, root, height_scale=0.98)

    # Tailored flared olive trench coat extending below hip line
    coat_rings = [
        (0.0, 0.004, 0.56, 0.235, 0.162),  # flared trench hem
        (0.0, 0.006, 0.74, 0.205, 0.142),
        (0.0, 0.006, 0.90, 0.184, 0.124),
        (0.0, 0.005, 1.05, 0.148, 0.104),  # cinched waist
        (0.0, -0.006, 1.24, 0.178, 0.118),
        (0.0, 0.0, 1.385, 0.202, 0.106),
        (0.0, 0.01, 1.445, 0.098, 0.084),
    ]
    loft_rings(coat_rings, "Elena_TrenchCoat", trench, parent=root, segs=22, subdiv=1)

    # Cinched waist belt + brass buckle
    make_tube(
        [
            ((0.0, 0.108, 1.055), 0.02),
            ((0.155, 0.0, 1.055), 0.02),
            ((0.0, -0.108, 1.055), 0.02),
            ((-0.155, 0.0, 1.055), 0.02),
            ((0.0, 0.108, 1.055), 0.02),
        ],
        "Elena_Belt",
        trench_belt,
        parent=root,
        segs=8,
        cap=False,
    )
    make_box("Elena_Buckle", (0.048, 0.018, 0.042), (0.0, -0.126, 1.055), brass, parent=root, bevel=0.005)

    # Trench coat lapels
    for side in (-1, 1):
        make_box(
            f"Elena_Lapel_{side}",
            (0.052, 0.016, 0.19),
            (side * 0.058, -0.118, 1.32),
            trench_belt,
            parent=root,
            rot=(0.08, 0, side * 0.28),
            bevel=0.004,
        )

    # Draped crimson knit scarf wrapped around neck with hanging front end
    make_tube(
        [
            ((-0.095, 0.0, 1.44), 0.044),
            ((0.0, -0.092, 1.43), 0.048),
            ((0.095, 0.0, 1.44), 0.044),
            ((0.0, 0.098, 1.45), 0.044),
            ((-0.095, 0.0, 1.44), 0.044),
        ],
        "Elena_ScarfWrap",
        scarf,
        parent=root,
        segs=12,
        cap=False,
    )
    make_tube(
        [
            ((-0.055, -0.105, 1.41), 0.032),
            ((-0.068, -0.132, 1.26), 0.03),
            ((-0.062, -0.138, 1.12), 0.025),
        ],
        "Elena_ScarfTail",
        scarf,
        parent=root,
        segs=10,
    )

    # Crossbody leather DSLR camera strap
    make_tube(
        [
            ((0.14, 0.02, 1.41), 0.013),
            ((0.06, -0.128, 1.25), 0.013),
            ((-0.11, -0.122, 1.07), 0.013),
            ((-0.18, 0.01, 0.98), 0.013),
            ((0.14, 0.02, 1.41), 0.013),
        ],
        "Elena_CameraStrap",
        strap,
        parent=root,
        segs=8,
        cap=False,
    )

    add_relaxed_arms("Elena", 0.212, 1.365, trench, skin, root, cuff_mat=trench_belt)
    add_sculpted_head_and_face("Elena", 1.585, skin, hair, eyes, lips, hair, root, scale=0.97)

    # Dark wavy shoulder-length hair framing face
    hair_rings = [
        (0.0, 0.032, 1.56, 0.102, 0.108),
        (0.0, 0.016, 1.64, 0.108, 0.118),
        (0.0, 0.014, 1.698, 0.095, 0.108),
        (0.0, 0.018, 1.728, 0.056, 0.068),
    ]
    loft_rings(hair_rings, "Elena_HairCap", hair, parent=root, segs=20, subdiv=1)
    for side in (-1, 1):
        make_tube(
            [
                ((side * 0.042, -0.072, 1.68), 0.028),
                ((side * 0.098, -0.022, 1.615), 0.034),
                ((side * 0.112, 0.028, 1.515), 0.036),
                ((side * 0.105, 0.055, 1.425), 0.032),
            ],
            f"Elena_HairWave_{side}",
            hair,
            parent=root,
            segs=10,
        )
    # Back hair drape resting above scarf
    make_tube(
        [((0.0, 0.1, 1.61), 0.088), ((0.0, 0.125, 1.5), 0.092), ((0.0, 0.12, 1.41), 0.072)],
        "Elena_HairBack",
        hair,
        parent=root,
        segs=14,
    )

    export_character(root, "elena.glb")


def build_soren():
    root = bpy.data.objects.new("SorenTakahashi", None)
    bpy.context.scene.collection.objects.link(root)

    skin = make_mat("Soren_Skin", (0.76, 0.61, 0.49), roughness=0.58)
    lips = make_mat("Soren_Lips", (0.56, 0.34, 0.31), roughness=0.52)
    eyes = make_mat("Soren_Eyes", (0.11, 0.09, 0.08), roughness=0.12)
    hair = make_mat("Soren_Hair", (0.09, 0.08, 0.075), roughness=0.76)
    scar = make_mat("Soren_Scar", (0.84, 0.72, 0.64), roughness=0.65)
    jacket = make_mat("Soren_HiVisOrange", (0.76, 0.28, 0.07), roughness=0.72)
    jacket_dark = make_mat("Soren_DarkTrim", (0.12, 0.13, 0.15), roughness=0.82)
    reflective = make_mat("Soren_Reflective", (0.82, 0.85, 0.88), roughness=0.22, metallic=0.72)
    beanie = make_mat("Soren_Beanie", (0.14, 0.16, 0.18), roughness=0.95, sheen=0.35)
    gloves = make_mat("Soren_OilGloves", (0.11, 0.1, 0.09), roughness=0.84)
    pants = make_mat("Soren_CargoPants", (0.14, 0.15, 0.17), roughness=0.88)
    boots = make_mat("Soren_WorkBoots", (0.15, 0.1, 0.06), roughness=0.62)
    sole = make_mat("Soren_Sole", (0.05, 0.05, 0.052), roughness=0.9)

    add_boots_and_legs("Soren", 0.108, pants, boots, sole, root, height_scale=1.01)

    # Faded orange hi-vis utility jacket
    torso_rings = [
        (0.0, 0.005, 0.80, 0.205, 0.132),
        (0.0, 0.006, 0.94, 0.195, 0.128),
        (0.0, 0.002, 1.12, 0.198, 0.134),
        (0.0, -0.006, 1.28, 0.214, 0.14),
        (0.0, 0.002, 1.405, 0.224, 0.124),
        (0.0, 0.01, 1.465, 0.11, 0.096),
    ]
    loft_rings(torso_rings, "Soren_Jacket", jacket, parent=root, segs=22, subdiv=1)

    # Dark utility shoulder yoke & front zip seam
    make_box("Soren_Zipper", (0.022, 0.018, 0.64), (0.0, -0.142, 1.14), jacket_dark, parent=root, bevel=0.003)

    # Two crisp silver reflective safety bands around torso
    for bz, rx, ry in ((1.02, 0.202, 0.138), (1.20, 0.214, 0.144)):
        make_tube(
            [
                ((0.0, ry, bz), 0.018),
                ((rx, 0.0, bz), 0.018),
                ((0.0, -ry, bz), 0.018),
                ((-rx, 0.0, bz), 0.018),
                ((0.0, ry, bz), 0.018),
            ],
            f"Soren_Refl_{bz:.2f}",
            reflective,
            parent=root,
            segs=8,
            cap=False,
        )

    # High work collar
    make_tube(
        [((0.0, 0.014, 1.41), 0.102), ((0.0, 0.014, 1.495), 0.095)],
        "Soren_Collar",
        jacket_dark,
        parent=root,
        segs=16,
    )

    add_relaxed_arms("Soren", 0.23, 1.39, jacket, gloves, root, cuff_mat=jacket_dark)
    # Reflective cuffs on forearms
    for side in (-1, 1):
        make_tube(
            [
                ((side * 0.278, 0.002, 1.02), 0.056),
                ((side * 0.281, -0.01, 0.96), 0.054),
            ],
            f"Soren_ArmRefl_{side}",
            reflective,
            parent=root,
            segs=12,
            subdiv=0,
        )

    add_sculpted_head_and_face("Soren", 1.62, skin, hair, eyes, lips, hair, root, scale=1.0)
    # Subtle pale diagonal brow scar
    make_box("Soren_BrowScar", (0.007, 0.004, 0.036), (-0.038, -0.106, 1.662), scar, parent=root, rot=(0, 0.38, 0), bevel=0.0)

    # Knit ribbed charcoal beanie perched naturally above brow
    beanie_rings = [
        (0.0, 0.008, 1.665, 0.102, 0.114),
        (0.0, 0.014, 1.695, 0.105, 0.118),  # rolled brim
        (0.0, 0.018, 1.712, 0.098, 0.11),
        (0.0, 0.022, 1.762, 0.088, 0.10),
        (0.0, 0.026, 1.792, 0.052, 0.062),
    ]
    loft_rings(beanie_rings, "Soren_Beanie", beanie, parent=root, segs=22, subdiv=1)

    export_character(root, "soren.glb")


def build_tobi():
    root = bpy.data.objects.new("OfficerTobi", None)
    bpy.context.scene.collection.objects.link(root)

    skin = make_mat("Tobi_Skin", (0.72, 0.55, 0.44), roughness=0.56)
    lips = make_mat("Tobi_Lips", (0.54, 0.32, 0.29), roughness=0.52)
    eyes = make_mat("Tobi_Eyes", (0.12, 0.14, 0.16), roughness=0.12)
    hair = make_mat("Tobi_Hair", (0.09, 0.075, 0.065), roughness=0.72)
    coat = make_mat("Tobi_Coat", (0.1, 0.14, 0.22), roughness=0.66, sheen=0.2)
    coat_dark = make_mat("Tobi_CoatTrim", (0.07, 0.095, 0.15), roughness=0.72)
    shirt = make_mat("Tobi_Shirt", (0.82, 0.84, 0.87), roughness=0.78)
    tie = make_mat("Tobi_Tie", (0.14, 0.18, 0.28), roughness=0.65)
    leather = make_mat("Tobi_Leather", (0.11, 0.075, 0.055), roughness=0.46)
    pants = make_mat("Tobi_Pants", (0.11, 0.12, 0.145), roughness=0.84)
    boots = make_mat("Tobi_Boots", (0.075, 0.065, 0.06), roughness=0.38)
    sole = make_mat("Tobi_Sole", (0.04, 0.04, 0.044), roughness=0.88)
    gold = make_mat("Tobi_BadgeGold", (0.88, 0.68, 0.22), roughness=0.2, metallic=0.95)
    pouch = make_mat("Tobi_RadioPouch", (0.08, 0.08, 0.09), roughness=0.58)

    add_boots_and_legs("Tobi", 0.106, pants, boots, sole, root, height_scale=1.03)

    # Structured navy investigator overcoat (mid-thigh length with clean waist taper)
    coat_rings = [
        (0.0, 0.005, 0.66, 0.225, 0.148),  # lower coat hem
        (0.0, 0.006, 0.84, 0.205, 0.136),
        (0.0, 0.006, 1.03, 0.186, 0.128),  # waist belt line
        (0.0, -0.004, 1.24, 0.214, 0.142), # chest
        (0.0, 0.002, 1.41, 0.232, 0.126),  # broad officer shoulders
        (0.0, 0.01, 1.485, 0.112, 0.098),  # collar neck
    ]
    loft_rings(coat_rings, "Tobi_Overcoat", coat, parent=root, segs=22, subdiv=1)

    # Crisp collared shirt V-front & slate detective tie
    make_box("Tobi_ShirtV", (0.095, 0.024, 0.23), (0.0, -0.126, 1.35), shirt, parent=root, bevel=0.005)
    make_box("Tobi_Tie", (0.032, 0.016, 0.21), (0.0, -0.138, 1.32), tie, parent=root, bevel=0.003)
    make_box("Tobi_TieKnot", (0.036, 0.022, 0.032), (0.0, -0.136, 1.42), tie, parent=root, bevel=0.004)

    # Tailored coat lapels & shoulder epaulets
    for side in (-1, 1):
        make_box(
            f"Tobi_Lapel_{side}",
            (0.056, 0.02, 0.22),
            (side * 0.068, -0.13, 1.34),
            coat_dark,
            parent=root,
            rot=(0.08, 0.0, side * 0.24),
            bevel=0.005,
        )
        make_box(
            f"Tobi_Epaulet_{side}",
            (0.11, 0.052, 0.016),
            (side * 0.165, 0.006, 1.44),
            coat_dark,
            parent=root,
            rot=(0.0, side * -0.16, 0.0),
            bevel=0.004,
        )
        make_sphere(f"Tobi_EpButton_{side}", 0.009, (side * 0.12, 0.006, 1.452), gold, parent=root)

    # Gold investigating-officer shield badge on left chest (front -Y, character's left = +X)
    make_box("Tobi_Badge", (0.044, 0.012, 0.056), (0.095, -0.146, 1.315), gold, parent=root, bevel=0.004)
    make_sphere("Tobi_BadgeStar", 0.014, (0.095, -0.153, 1.318), gold, parent=root, scale=(1.0, 0.4, 1.0))

    # Leather duty belt + brass buckle + side radio pouch & notebook case
    make_tube(
        [
            ((0.0, 0.132, 1.03), 0.022),
            ((0.194, 0.0, 1.03), 0.022),
            ((0.0, -0.132, 1.03), 0.022),
            ((-0.194, 0.0, 1.03), 0.022),
            ((0.0, 0.132, 1.03), 0.022),
        ],
        "Tobi_Belt",
        leather,
        parent=root,
        segs=8,
        cap=False,
    )
    make_box("Tobi_Buckle", (0.052, 0.02, 0.046), (0.0, -0.15, 1.03), gold, parent=root, bevel=0.005)
    make_box("Tobi_RadioPouch", (0.056, 0.072, 0.12), (-0.205, -0.02, 1.01), pouch, parent=root, bevel=0.008)
    make_box("Tobi_RadioAnt", (0.01, 0.01, 0.11), (-0.21, -0.02, 1.11), pouch, parent=root)
    make_box("Tobi_CasePouch", (0.058, 0.088, 0.11), (0.205, -0.01, 1.01), leather, parent=root, bevel=0.008)

    add_relaxed_arms("Tobi", 0.24, 1.405, coat, skin, root, cuff_mat=coat_dark)
    add_sculpted_head_and_face("Tobi", 1.645, skin, hair, eyes, lips, hair, root, scale=1.02)

    # Neatly swept dark investigator hair
    hair_rings = [
        (0.0, 0.026, 1.64, 0.095, 0.106),
        (0.0, 0.012, 1.71, 0.104, 0.118),
        (0.0, 0.012, 1.762, 0.092, 0.108),
        (0.0, 0.016, 1.792, 0.056, 0.068),
    ]
    loft_rings(hair_rings, "Tobi_HairCap", hair, parent=root, segs=20, subdiv=1)
    # Crisp slight front wave swoop
    make_tube(
        [((-0.06, -0.08, 1.745), 0.02), ((0.01, -0.096, 1.758), 0.025), ((0.072, -0.068, 1.74), 0.02)],
        "Tobi_HairFront",
        hair,
        parent=root,
        segs=8,
    )

    export_character(root, "tobi.glb")


def build_all():
    clear_scene()
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    BLEND_OUT.parent.mkdir(parents=True, exist_ok=True)
    build_nadia()
    build_lind()
    build_elena()
    build_soren()
    build_tobi()
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))
    print(f"Saved {BLEND_OUT}")


if __name__ == "__main__":
    build_all()
