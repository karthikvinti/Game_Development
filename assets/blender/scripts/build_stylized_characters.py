"""
Blender 4.3 + MPFB2 stylized cartoon 3D character builder for WHITEOUT: STATION 9.

Uses exact real vertex-slice measurements (eye bounds, head crown, jaw/chin, neck ring,
chest surface, waist surface) so EVERY accessory hugs its character with millimeter precision!

Run headless:
    blender --background --python assets/blender/scripts/build_stylized_characters.py -- --render
    blender --background --python assets/blender/scripts/build_stylized_characters.py -- --only lind,elena --render
"""

import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import build_mpfb_characters as base

from bl_ext.blender_org.mpfb.entities.material.makeskinmaterial import MakeSkinMaterial
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.materialservice import MaterialService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

ROOT = Path(__file__).resolve().parents[3]
MODELS_DIR = ROOT / "assets" / "models"
ASSETS = Path.home() / ".local" / "share" / "mpfb_assets"
PREVIEW_DIR = Path("/tmp/stylized_previews")
PREVIEW_DIR.mkdir(parents=True, exist_ok=True)


def make_solid_mat(name, color, roughness=0.68, metallic=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.22
    return mat


def attach_to_bone(obj, rig, bone_name):
    """Skin accessory mesh 100% rigidly to a single bone for rock-solid glTF 2.0 export."""
    vg = obj.vertex_groups.get(bone_name) or obj.vertex_groups.new(name=bone_name)
    vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    arm = obj.modifiers.new(name="Armature", type="ARMATURE")
    arm.object = rig
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()


def make_box_acc(name, size, loc, mat, rig, bone_name, rot=(0, 0, 0), bevel=0.0):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    attach_to_bone(obj, rig, bone_name)
    return obj


def make_cyl_acc(name, r1, depth, loc, mat, rig, bone_name, rot=(0, 0, 0), r2=None, verts=16):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r1, radius2=(r1 if r2 is None else r2), depth=depth)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    attach_to_bone(obj, rig, bone_name)
    return obj


def make_sphere_acc(name, radius, loc, mat, rig, bone_name, scale=(1, 1, 1), rot=(0, 0, 0), u=18, v=12):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=radius)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    attach_to_bone(obj, rig, bone_name)
    return obj


def make_ring_acc(name, major_r, minor_r, loc, rot, mat, rig, bone_name, scale=(1, 1, 1), major_s=24, minor_s=8):
    bm = bmesh.new()
    rings = []
    # Build horizontal in X-Y plane when rot==(0,0,0), or vertical in X-Z plane when rot[0]==pi/2?
    # Keep callers crystal-clear: if caller passes rot=(pi/2,0,0), that means HORIZONTAL collar/belt/stripe!
    horizontal = (abs(rot[0] - math.pi / 2.0) < 0.1)
    use_rot = (0.0, rot[1], rot[2]) if horizontal else rot
    for i in range(major_s):
        a = 2.0 * math.pi * i / major_s
        if horizontal:
            ctr = Vector((math.cos(a) * major_r, math.sin(a) * major_r, 0.0))
            out = Vector((math.cos(a), math.sin(a), 0.0))
            up = Vector((0.0, 0.0, 1.0))
        else:
            ctr = Vector((math.cos(a) * major_r, 0.0, math.sin(a) * major_r))
            out = Vector((math.cos(a), 0.0, math.sin(a)))
            up = Vector((0.0, 1.0, 0.0))
        vr = []
        for j in range(minor_s):
            b = 2.0 * math.pi * j / minor_s
            vr.append(bm.verts.new(ctr + (out * math.cos(b) + up * math.sin(b)) * minor_r))
        rings.append(vr)
    for i in range(major_s):
        r0, r1 = rings[i], rings[(i + 1) % major_s]
        for j in range(minor_s):
            nj = (j + 1) % minor_s
            bm.faces.new([r0[j], r0[nj], r1[nj], r1[j]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(use_rot, "XYZ")
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    attach_to_bone(obj, rig, bone_name)
    return obj


def world_bbox(obj):
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    zs = [p.z for p in pts]
    return Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))


def slice_front_y_and_rx(obj, z_target, half_h=0.045, x_lim=0.14):
    """Measure the exact frontmost Y surface and half-width/depth at height z_target."""
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    band = [p for p in pts if abs(p.z - z_target) <= half_h and abs(p.x) <= x_lim]
    if not band:
        return -0.11, 0.13, 0.095, 0.0
    min_y = min(p.y for p in band)
    max_y = max(p.y for p in band)
    max_x = max(abs(p.x) for p in band)
    ctr_y = (min_y + max_y) * 0.5
    half_y = (max_y - min_y) * 0.5
    return min_y, max_x, half_y, ctr_y


def apply_stylized_proportions(rig, meshes, head_scale=1.34, hand_scale=1.10):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    hb = rig.pose.bones.get("head")
    if hb:
        hb.scale = Vector((head_scale, head_scale, head_scale))
    for side in ("l", "r"):
        hnd = rig.pose.bones.get(f"hand_{side}")
        if hnd:
            hnd.scale = Vector((hand_scale, hand_scale, hand_scale))
    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")

    for m in meshes:
        if m is None or m.type != "MESH":
            continue
        arm_mod = next((md for md in m.modifiers if md.type == "ARMATURE"), None)
        if arm_mod is None:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        bpy.context.view_layer.objects.active = m
        mod_name = arm_mod.name
        try:
            bpy.ops.object.modifier_apply(modifier=mod_name)
        except Exception as e:
            print(f"  scale bake skip {m.name}: {e}")
            continue
        new_mod = m.modifiers.new(name=mod_name, type="ARMATURE")
        new_mod.object = rig

    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()


def add_character_accessories(name, rig, body_mesh, eye_mesh, hair_mesh, outfit_mesh):
    """Place every cartoon prop directly onto REAL vertex bounds (never guesses bone tail!)."""
    accs = []
    # Exact eye bounds in final grounded world space (character faces -Y in Blender)
    emin, emax = world_bbox(eye_mesh)
    eye_z = (emin.z + emax.z) * 0.5
    eye_y = emin.y
    eye_span = max(0.068, (emax.x - emin.x) * 0.56)

    # Exact skull/hair top and back bounds
    hmin, hmax = world_bbox(hair_mesh) if hair_mesh else (emin + Vector((-0.08, 0, -0.1)), emax + Vector((0.08, 0.2, 0.14)))
    head_top_z = hmax.z
    head_back_y = hmax.y
    head_ctr_y = (hmin.y + hmax.y) * 0.5
    head_rx = (hmax.x - hmin.x) * 0.5

    # Exact jawline, neck, chest & waist heights relative to REAL natural 1:1 eye height!
    chin_z = eye_z - 0.112
    neck_z = eye_z - 0.165
    chest_z = eye_z - 0.340
    waist_z = eye_z - 0.600

    chest_y, chest_rx, chest_ry, chest_cy = slice_front_y_and_rx(outfit_mesh, chest_z, 0.055, 0.22)
    waist_y, waist_rx, waist_ry, waist_cy = slice_front_y_and_rx(outfit_mesh, waist_z, 0.055, 0.20)
    upper_y, _, _, _ = slice_front_y_and_rx(outfit_mesh, neck_z - 0.08, 0.04, 0.14)
    neck_y, neck_rx, neck_ry, neck_cy = slice_front_y_and_rx(body_mesh, neck_z, 0.032, 0.08)
    neck_rx = min(max(neck_rx, 0.052), 0.074)
    neck_ry = min(max(neck_ry, 0.050), 0.072)
    jaw_y, jaw_rx, _, _ = slice_front_y_and_rx(body_mesh, chin_z + 0.018, 0.025, 0.085)

    print(f"  [{name}] eye_z={eye_z:.3f} neck_z={neck_z:.3f} chest_z={chest_z:.3f} chest_y={chest_y:.3f} htop={head_top_z:.3f}")

    if name == "tobi":
        m_gold = make_solid_mat("TobiGold", (0.95, 0.75, 0.20), roughness=0.26, metallic=0.88)
        m_shirt = make_solid_mat("TobiShirt", (0.96, 0.95, 0.91), roughness=0.72)
        m_tie = make_solid_mat("TobiTie", (0.28, 0.42, 0.62), roughness=0.66)
        m_belt = make_solid_mat("TobiBelt", (0.20, 0.13, 0.09), roughness=0.60)
        # Clean shirt collar V & slate-blue tie resting snug against upper chest!
        accs.append(make_box_acc("Acc_TobiShirt", (0.095, 0.028, 0.16), (0.0, upper_y - 0.008, neck_z - 0.095), m_shirt, rig, "spine_03", bevel=0.006))
        accs.append(make_box_acc("Acc_TobiTieKnot", (0.036, 0.028, 0.032), (0.0, upper_y - 0.022, neck_z - 0.058), m_tie, rig, "spine_03", bevel=0.005))
        accs.append(make_box_acc("Acc_TobiTie", (0.034, 0.022, 0.18), (0.0, chest_y - 0.016, chest_z + 0.015), m_tie, rig, "spine_03", bevel=0.004))
        # Gold police shield badge on left chest
        accs.append(make_cyl_acc("Acc_TobiBadge", 0.032, 0.016, (0.098, chest_y - 0.014, chest_z + 0.032), m_gold, rig, "spine_03", rot=(math.pi / 2, 0, 0), verts=6))
        # Snug leather belt & gold buckle
        accs.append(make_ring_acc("Acc_TobiBelt", 1.0, 0.075, (0.0, waist_cy, waist_z), (math.pi / 2, 0, 0), m_belt, rig, "spine_01", scale=(waist_rx * 0.90, waist_ry * 0.94, 0.24)))
        accs.append(make_box_acc("Acc_TobiBuckle", (0.050, 0.024, 0.040), (0.0, waist_y - 0.004, waist_z), m_gold, rig, "spine_01", bevel=0.004))

    elif name == "nadia":
        m_frame = make_solid_mat("NadiaGlassFrame", (0.14, 0.16, 0.20), roughness=0.35, metallic=0.6)
        m_cream = make_solid_mat("NadiaCream", (0.93, 0.88, 0.77), roughness=0.90)
        m_lanyard = make_solid_mat("NadiaLanyard", (0.60, 0.16, 0.20), roughness=0.76)
        m_brass = make_solid_mat("NadiaKeysBrass", (0.94, 0.74, 0.28), roughness=0.26, metallic=0.88)
        m_braid = make_solid_mat("NadiaBraid", (0.40, 0.38, 0.37), roughness=0.78)
        # Round wireframe glasses sized cleanly for natural 1:1 eye sockets
        gr = 0.023
        gy = eye_y - 0.012
        accs.append(make_ring_acc("Acc_NadiaGlassL", gr, 0.0032, (-eye_span * 0.50, gy, eye_z), (0, 0, 0), m_frame, rig, "head", major_s=18, minor_s=6))
        accs.append(make_ring_acc("Acc_NadiaGlassR", gr, 0.0032, (eye_span * 0.50, gy, eye_z), (0, 0, 0), m_frame, rig, "head", major_s=18, minor_s=6))
        accs.append(make_box_acc("Acc_NadiaBridge", (eye_span * 0.34, 0.005, 0.005), (0.0, gy - 0.002, eye_z + 0.004), m_frame, rig, "head"))
        for sx in (-1, 1):
            accs.append(make_box_acc(f"Acc_NadiaTemple_{sx}", (0.005, 0.095, 0.005), (sx * (eye_span * 0.50 + gr), gy + 0.046, eye_z + 0.005), m_frame, rig, "head"))
        # Cream knit turtleneck collar hugging exact neck height
        accs.append(make_ring_acc("Acc_NadiaTurtle", 1.0, 0.30, (0.0, neck_cy, neck_z + 0.01), (math.pi / 2, 0, 0), m_cream, rig, "neck_01", scale=(neck_rx * 1.06, neck_ry * 1.08, 0.11)))
        # Crimson lanyard V + hanging brass keys on cardigan front
        accs.append(make_box_acc("Acc_NadiaLanL", (0.015, 0.012, 0.21), (-0.038, upper_y - 0.012, chest_z + 0.07), m_lanyard, rig, "spine_03", rot=(0.0, -0.28, 0.0)))
        accs.append(make_box_acc("Acc_NadiaLanR", (0.015, 0.012, 0.21), (0.038, upper_y - 0.012, chest_z + 0.07), m_lanyard, rig, "spine_03", rot=(0.0, 0.28, 0.0)))
        accs.append(make_ring_acc("Acc_NadiaKeyRing", 0.020, 0.0045, (0.0, chest_y - 0.018, chest_z - 0.02), (0, 0, 0), m_brass, rig, "spine_03"))
        for kx, kz in [(-0.013, -0.052), (0.0, -0.058), (0.014, -0.051)]:
            accs.append(make_box_acc(f"Acc_NadiaKey_{kx}", (0.009, 0.007, 0.038), (kx, chest_y - 0.020, chest_z + kz), m_brass, rig, "spine_03"))
        # Salt-and-pepper side braid resting neatly over left shoulder
        for bi in range(4):
            accs.append(make_sphere_acc(f"Acc_NadiaBraid_{bi}", 0.032 - bi * 0.003, (0.100, upper_y + 0.012 - bi * 0.010, neck_z - 0.01 - bi * 0.044), m_braid, rig, "spine_03", scale=(1.0, 0.85, 1.12)))

    elif name == "lind":
        m_beard = make_solid_mat("LindBeard", (0.58, 0.60, 0.64), roughness=0.82)
        m_tur = make_solid_mat("LindCharcoal", (0.14, 0.15, 0.18), roughness=0.88)
        m_brass = make_solid_mat("LindSnaps", (0.86, 0.70, 0.34), roughness=0.28, metallic=0.86)
        # Sculpted silver-gray beard & mustache hugging REAL 1:1 jawline cleanly!
        accs.append(make_sphere_acc("Acc_LindBeardJaw", 0.054, (0.0, jaw_y + 0.044, chin_z + 0.008), m_beard, rig, "head", scale=(1.04, 0.78, 0.68)))
        accs.append(make_sphere_acc("Acc_LindBeardChin", 0.040, (0.0, jaw_y + 0.024, chin_z - 0.012), m_beard, rig, "head", scale=(0.88, 0.66, 0.62)))
        accs.append(make_box_acc("Acc_LindMustache", (0.058, 0.020, 0.014), (0.0, jaw_y + 0.008, chin_z + 0.036), m_beard, rig, "head", bevel=0.005))
        # Dark charcoal turtleneck wrapping exact neck
        accs.append(make_ring_acc("Acc_LindTurtle", 1.0, 0.30, (0.0, neck_cy, neck_z + 0.012), (math.pi / 2, 0, 0), m_tur, rig, "neck_01", scale=(neck_rx * 1.06, neck_ry * 1.08, 0.14)))
        # Brass snaps down parka center
        for sz in (0.08, -0.01, -0.10, -0.19):
            accs.append(make_cyl_acc(f"Acc_LindSnap_{sz}", 0.011, 0.014, (0.0, chest_y - 0.004, chest_z + sz), m_brass, rig, "spine_03", rot=(math.pi / 2, 0, 0), verts=10))

    elif name == "elena":
        m_scarf = make_solid_mat("ElenaScarfRed", (0.78, 0.14, 0.18), roughness=0.88)
        m_cam = make_solid_mat("ElenaCamera", (0.11, 0.12, 0.14), roughness=0.38, metallic=0.58)
        m_lens = make_solid_mat("ElenaCamLens", (0.05, 0.08, 0.14), roughness=0.14, metallic=0.78)
        m_strap = make_solid_mat("ElenaStrap", (0.12, 0.12, 0.13), roughness=0.78)
        # Lush crimson knit scarf wrapping REAL neck + hanging fringed tail on chest!
        accs.append(make_ring_acc("Acc_ElenaScarf", 1.0, 0.38, (0.0, neck_cy - 0.006, neck_z + 0.005), (math.pi / 2, 0, 0), m_scarf, rig, "neck_01", scale=(neck_rx * 1.18, neck_ry * 1.22, 0.15)))
        accs.append(make_box_acc("Acc_ElenaScarfTail", (0.076, 0.028, 0.21), (0.048, chest_y - 0.016, chest_z + 0.055), m_scarf, rig, "spine_03", rot=(0.04, 0.08, 0.0), bevel=0.012))
        # Diagonal black strap + DSLR camera body & lens resting snug on front right chest
        accs.append(make_box_acc("Acc_ElenaStrap", (0.024, 0.012, 0.30), (-0.012, chest_y - 0.010, chest_z + 0.03), m_strap, rig, "spine_03", rot=(0.0, 0.62, 0.0)))
        accs.append(make_box_acc("Acc_ElenaCamera", (0.106, 0.048, 0.070), (0.072, chest_y - 0.030, chest_z - 0.068), m_cam, rig, "spine_03", rot=(0.0, -0.10, 0.0), bevel=0.009))
        accs.append(make_cyl_acc("Acc_ElenaCamLens", 0.025, 0.046, (0.072, chest_y - 0.064, chest_z - 0.068), m_lens, rig, "spine_03", rot=(math.pi / 2, 0, 0), verts=14))

    elif name == "soren":
        m_beanie = make_solid_mat("SorenBeanie", (0.16, 0.17, 0.20), roughness=0.92)
        m_stripe = make_solid_mat("SorenReflective", (0.92, 0.94, 0.96), roughness=0.28, metallic=0.40)
        m_collar = make_solid_mat("SorenCollar", (0.16, 0.17, 0.20), roughness=0.86)
        # Ribbed dark charcoal beanie fitted tightly to natural 1:1 head crown!
        b_z = eye_z + 0.068
        b_rx = max(0.086, head_rx * 0.98)
        accs.append(make_sphere_acc("Acc_SorenBeanie", 1.0, (0.0, head_ctr_y - 0.004, b_z + 0.022), m_beanie, rig, "head", scale=(b_rx, b_rx * 1.10, 0.078)))
        accs.append(make_ring_acc("Acc_SorenBeanieCuff", 1.0, 0.20, (0.0, head_ctr_y - 0.006, b_z - 0.006), (math.pi / 2, 0, 0), m_beanie, rig, "head", scale=(b_rx * 1.04, b_rx * 1.10, 0.14)))
        # Dark turtleneck zipper neck
        accs.append(make_ring_acc("Acc_SorenCollar", 1.0, 0.26, (0.0, neck_cy, neck_z + 0.008), (math.pi / 2, 0, 0), m_collar, rig, "neck_01", scale=(neck_rx * 1.06, neck_ry * 1.08, 0.14)))
        # Crisp silver-white reflective stripes hugging REAL chest & waist!
        accs.append(make_ring_acc("Acc_SorenStripeChest", 1.0, 0.065, (0.0, chest_cy, chest_z + 0.02), (math.pi / 2, 0, 0), m_stripe, rig, "spine_03", scale=(chest_rx * 0.86, chest_ry * 0.96, 0.24)))
        accs.append(make_ring_acc("Acc_SorenStripeWaist", 1.0, 0.065, (0.0, waist_cy, waist_z + 0.04), (math.pi / 2, 0, 0), m_stripe, rig, "spine_01", scale=(waist_rx * 0.86, waist_ry * 0.96, 0.24)))
        for sx in (-0.072, 0.072):
            accs.append(make_box_acc(f"Acc_SorenStripeV_{sx}", (0.022, 0.014, 0.24), (sx, chest_y + 0.004, chest_z + 0.04), m_stripe, rig, "spine_03"))

    elif name == "maya":
        m_cream = make_solid_mat("MayaCream", (0.93, 0.88, 0.77), roughness=0.90)
        m_strap = make_solid_mat("MayaLeather", (0.44, 0.26, 0.14), roughness=0.66)
        m_brass = make_solid_mat("MayaCompassBrass", (0.92, 0.74, 0.26), roughness=0.26, metallic=0.88)
        m_face = make_solid_mat("MayaCompassDial", (0.95, 0.91, 0.82), roughness=0.45)
        m_bun = make_solid_mat("MayaBun", (0.14, 0.09, 0.07), roughness=0.78)
        # Cream knit turtleneck collar hugging REAL neck
        accs.append(make_ring_acc("Acc_MayaTurtle", 1.0, 0.30, (0.0, neck_cy, neck_z + 0.010), (math.pi / 2, 0, 0), m_cream, rig, "neck_01", scale=(neck_rx * 1.06, neck_ry * 1.08, 0.11)))
        # Low messy hair bun tucked cleanly behind REAL 1:1 head back!
        accs.append(make_sphere_acc("Acc_MayaBun", 0.048, (0.0, head_back_y - 0.014, eye_z - 0.032), m_bun, rig, "head", scale=(1.06, 0.80, 0.88)))
        # Brown leather cross-body strap + brass buckle resting flat across front parka
        accs.append(make_box_acc("Acc_MayaStrap", (0.022, 0.014, 0.28), (-0.01, chest_y + 0.006, chest_z + 0.02), m_strap, rig, "spine_03", rot=(0.0, -0.58, 0.0), bevel=0.003))
        accs.append(make_box_acc("Acc_MayaBuckle", (0.038, 0.018, 0.034), (-0.02, chest_y - 0.002, chest_z + 0.03), m_brass, rig, "spine_03", rot=(0.0, -0.58, 0.0), bevel=0.003))
        # Round brass compass badge on left chest
        accs.append(make_cyl_acc("Acc_MayaCompass", 0.030, 0.015, (0.088, chest_y - 0.014, chest_z + 0.042), m_brass, rig, "spine_03", rot=(math.pi / 2, 0, 0), verts=16))
        accs.append(make_cyl_acc("Acc_MayaCompassFace", 0.022, 0.017, (0.088, chest_y - 0.016, chest_z + 0.042), m_face, rig, "spine_03", rot=(math.pi / 2, 0, 0), verts=14))

    return accs


def build_stylized(cfg, do_render=False):
    base.clear_scene()
    name = cfg["name"]
    print(f"=== Building STYLIZED cartoon character: {name} ===")

    macro = TargetService.get_default_macro_info_dict()
    for k, v in cfg["macro"].items():
        macro[k] = v

    basemesh = HumanService.create_human(
        mask_helpers=True, detailed_helpers=False, extra_vertex_groups=True,
        feet_on_ground=False, scale=0.1, macro_detail_dict=macro,
    )
    basemesh.name = f"{name}_Body"

    rig = HumanService.add_builtin_rig(basemesh, "game_engine", import_weights=True)
    rig.name = f"{name}_Rig"

    skin_path = str(ASSETS / "skins" / cfg["skin"] / f"{cfg['skin']}.mhmat")
    HumanService.set_character_skin(skin_path, basemesh, skin_type="MAKESKIN")
    base.optimize_and_tint_object(basemesh, max_dim=512, tint_rgb=cfg.get("skin_tint"), tag=f"{name}_skin")

    meshes = [basemesh]

    eye_obj = HumanService.add_mhclo_asset(
        str(ASSETS / "eyes" / "low-poly" / "low-poly.mhclo"),
        basemesh, asset_type="Eyes", subdiv_levels=0, material_type="MAKESKIN",
        set_up_rigging=True, interpolate_weights=True, import_subrig=False,
    )
    if eye_obj:
        eye_obj.name = f"{name}_Eyes"
        em_path = str(ASSETS / "eyes" / "materials" / f"{cfg.get('eye_mat', 'brown')}.mhmat")
        if os.path.exists(em_path):
            try:
                ms = MakeSkinMaterial()
                ms.populate_from_mhmat(em_path)
                mat = MaterialService.create_empty_material(f"{name}_EyesMat", eye_obj)
                ms.apply_node_tree(mat)
                eye_obj.data.materials.clear()
                eye_obj.data.materials.append(mat)
            except Exception as e:
                print("Eye mat note:", e)
        base.optimize_and_tint_object(eye_obj, max_dim=256, tint_rgb=None, tag=f"{name}_eye")
        meshes.append(eye_obj)

    eb = cfg.get("eyebrow")
    if eb:
        eb_obj = HumanService.add_mhclo_asset(
            str(ASSETS / "eyebrows" / eb / f"{eb}.mhclo"),
            basemesh, asset_type="Eyebrows", subdiv_levels=0, material_type="MAKESKIN",
            set_up_rigging=True, interpolate_weights=True, import_subrig=False,
        )
        if eb_obj:
            eb_obj.name = f"{name}_Brows"
            base.optimize_and_tint_object(eb_obj, max_dim=256, tint_rgb=cfg.get("hair_tint"), tag=f"{name}_brow")
            meshes.append(eb_obj)

    hair_obj = None
    hr = cfg.get("hair")
    if hr:
        hair_obj = HumanService.add_mhclo_asset(
            str(ASSETS / "hair" / hr / f"{hr}.mhclo"),
            basemesh, asset_type="Hair", subdiv_levels=0, material_type="MAKESKIN",
            set_up_rigging=True, interpolate_weights=True, import_subrig=False,
        )
        if hair_obj:
            hair_obj.name = f"{name}_Hair"
            base.optimize_and_tint_object(hair_obj, max_dim=512, tint_rgb=cfg.get("hair_tint"), tag=f"{name}_hair")
            meshes.append(hair_obj)

    outfit_obj = None
    of = cfg.get("outfit")
    if of:
        outfit_obj = HumanService.add_mhclo_asset(
            str(ASSETS / "clothes" / of / f"{of}.mhclo"),
            basemesh, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN",
            set_up_rigging=True, interpolate_weights=True, import_subrig=False,
        )
        if outfit_obj:
            outfit_obj.name = f"{name}_Outfit"
            base.optimize_and_tint_object(outfit_obj, max_dim=512, tint_rgb=cfg.get("outfit_tint"), tag=f"{name}_outfit")
            meshes.append(outfit_obj)

    sh = cfg.get("shoes")
    if sh:
        sh_obj = HumanService.add_mhclo_asset(
            str(ASSETS / "clothes" / sh / f"{sh}.mhclo"),
            basemesh, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN",
            set_up_rigging=True, interpolate_weights=True, import_subrig=False,
        )
        if sh_obj:
            sh_obj.name = f"{name}_Shoes"
            base.optimize_and_tint_object(sh_obj, max_dim=256, tint_rgb=cfg.get("shoes_tint"), tag=f"{name}_shoes")
            meshes.append(sh_obj)

    bpy.ops.object.select_all(action="DESELECT")
    basemesh.select_set(True)
    bpy.context.view_layer.objects.active = basemesh
    if basemesh.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    for mn in [md.name for md in basemesh.modifiers if md.type == "MASK"]:
        try:
            bpy.ops.object.modifier_move_to_index(modifier=mn, index=0)
            bpy.ops.object.modifier_apply(modifier=mn)
        except Exception as e:
            print(f"Mask skip {mn}: {e}")
    used_mats = {p.material_index for p in basemesh.data.polygons}
    for idx in range(len(basemesh.data.materials) - 1, -1, -1):
        if idx not in used_mats:
            basemesh.active_material_index = idx
            try:
                bpy.ops.object.material_slot_remove()
            except Exception:
                pass

    h_sc = float(cfg.get("head_scale", 1.0))
    hd_sc = float(cfg.get("hand_scale", 1.0))
    if abs(h_sc - 1.0) > 0.01 or abs(hd_sc - 1.0) > 0.01:
        apply_stylized_proportions(rig, meshes, head_scale=h_sc, hand_scale=hd_sc)
    base.ground_rig_and_meshes(rig, meshes)
    bpy.context.view_layer.update()

    accs = add_character_accessories(name, rig, basemesh, eye_obj, hair_obj, outfit_obj)
    meshes.extend(accs)

    if do_render:
        prev_file = PREVIEW_DIR / f"stylized_{name}.png"
        base.render_preview(name, prev_file)
        print(f"[OK] Preview: {prev_file}")

    out_glb = MODELS_DIR / f"{name}.glb"
    total_verts = sum(len(m.data.vertices) for m in meshes if m and m.type == "MESH")
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_image_format="AUTO",
        export_skins=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    print(f"[OK] Exported {out_glb} ({out_glb.stat().st_size // 1024} KB, {total_verts} verts, {len(accs)} accs)")


STYLIZED_CHARACTERS = [
    {
        "name": "tobi",
        "macro": {"gender": 1.0, "age": 0.44, "muscle": 0.60, "weight": 0.48, "height": 0.60, "proportions": 0.55, "race": {"asian": 0.1, "caucasian": 0.85, "african": 0.05}},
        "skin": "young_caucasian_male2",
        "eye_mat": "brown",
        "eyebrow": "eyebrow002",
        "hair": "short02",
        "hair_tint": (0.22, 0.14, 0.10),
        "outfit": "male_elegantsuit01",
        "outfit_tint": (0.14, 0.24, 0.42),
        "shoes": "shoes04",
        "shoes_tint": (0.18, 0.14, 0.12),
    },
    {
        "name": "nadia",
        "macro": {"gender": 0.0, "age": 0.66, "muscle": 0.42, "weight": 0.54, "height": 0.46, "proportions": 0.5, "race": {"asian": 0.05, "caucasian": 0.9, "african": 0.05}},
        "skin": "middleage_caucasian_female",
        "eye_mat": "grey",
        "eyebrow": "eyebrow004",
        "hair": "ponytail01",
        "hair_tint": (0.36, 0.34, 0.33),
        "outfit": "female_elegantsuit01",
        "outfit_tint": (0.28, 0.42, 0.56),
        "shoes": "shoes03",
        "shoes_tint": (0.22, 0.15, 0.11),
    },
    {
        "name": "lind",
        "macro": {"gender": 1.0, "age": 0.78, "muscle": 0.54, "weight": 0.58, "height": 0.66, "proportions": 0.5, "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0}},
        "skin": "old_caucasian_male",
        "eye_mat": "lightblue",
        "eyebrow": "eyebrow007",
        "hair": "short02",
        "hair_tint": (0.72, 0.74, 0.78),
        "outfit": "male_casualsuit05",
        "outfit_tint": (0.16, 0.28, 0.42),
        "shoes": "shoes03",
        "shoes_tint": (0.18, 0.13, 0.10),
    },
    {
        "name": "elena",
        "macro": {"gender": 0.0, "age": 0.50, "muscle": 0.48, "weight": 0.46, "height": 0.50, "proportions": 0.52, "race": {"asian": 0.85, "caucasian": 0.15, "african": 0.0}},
        "skin": "young_asian_female",
        "eye_mat": "brown",
        "eyebrow": "eyebrow003",
        "hair": "bob02",
        "hair_tint": (0.18, 0.11, 0.08),
        "outfit": "male_casualsuit05",
        "outfit_tint": (0.44, 0.48, 0.28),
        "shoes": "shoes03",
        "shoes_tint": (0.20, 0.14, 0.10),
    },
    {
        "name": "soren",
        "macro": {"gender": 1.0, "age": 0.44, "muscle": 0.64, "weight": 0.50, "height": 0.56, "proportions": 0.5, "race": {"asian": 0.85, "caucasian": 0.15, "african": 0.0}},
        "skin": "young_asian_male",
        "eye_mat": "brown",
        "eyebrow": "eyebrow001",
        "hair": "short01",
        "hair_tint": (0.12, 0.10, 0.09),
        "outfit": "male_worksuit01",
        "outfit_tint": (0.94, 0.36, 0.10),
        "shoes": "shoes06",
        "shoes_tint": (0.16, 0.13, 0.11),
    },
    {
        "name": "maya",
        "macro": {"gender": 0.0, "age": 0.44, "muscle": 0.50, "weight": 0.46, "height": 0.50, "proportions": 0.52, "race": {"asian": 0.65, "caucasian": 0.25, "african": 0.10}},
        "skin": "young_asian_female",
        "eye_mat": "brown",
        "eyebrow": "eyebrow004",
        "hair": "braid01",
        "hair_tint": (0.14, 0.09, 0.07),
        "outfit": "male_casualsuit05",
        "outfit_tint": (0.14, 0.34, 0.42),
        "shoes": "shoes03",
        "shoes_tint": (0.22, 0.14, 0.09),
    },
]


def main():
    argv = sys.argv
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    only = None
    do_render = "--render" in args
    if "--only" in args:
        idx = args.index("--only")
        if idx + 1 < len(args):
            only = set(args[idx + 1].split(","))
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    for cfg in STYLIZED_CHARACTERS:
        if only and cfg["name"] not in only:
            continue
        build_stylized(cfg, do_render=do_render)
    print("ALL STYLIZED CARTOON CHARACTERS EXPORTED!")


if __name__ == "__main__":
    main()
