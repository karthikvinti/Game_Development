"""
Blender 4.3 + MPFB2 (MakeHuman Plugin for Blender 2 — 100% Free & CC0)
headless character builder for WHITEOUT: STATION 9.

Generates 5 fully anatomical, textured, smooth-shaded, rigged 3D characters
and exports optimized mobile-friendly .glb files directly into assets/models/:
    - tobi.glb   (Investigating Officer Tobi)
    - nadia.glb  (Nadia Novak — Hotel Caretaker)
    - lind.glb   (Dr. Henrik Lind — Alpine Hydrologist)
    - elena.glb  (Elena Morales — Investigative Photographer)
    - soren.glb  (Soren Takahashi — Cable-Car Technician)

Coordinate convention:
    MakeHuman / MPFB2 characters stand on Z=0 facing -Y  ==>  faces +Z in Godot!

Run headless:
    blender --background --python assets/blender/scripts/build_mpfb_characters.py
"""

import math
import os
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Euler, Vector

# Ensure MPFB2 extension is enabled in headless background mode
EXT_ROOT = Path.home() / ".config" / "blender" / "4.3" / "extensions"
if str(EXT_ROOT) not in sys.path:
    sys.path.insert(0, str(EXT_ROOT))

if "bl_ext.blender_org.mpfb" not in bpy.context.preferences.addons:
    try:
        bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")
    except Exception as e:
        print("Note enabling mpfb:", e)

from bl_ext.blender_org.mpfb.entities.material.makeskinmaterial import MakeSkinMaterial
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.materialservice import MaterialService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

ROOT = Path(__file__).resolve().parents[3]
MODELS_DIR = ROOT / "assets" / "models"
ASSETS = Path.home() / ".local" / "share" / "mpfb_assets"
TEX_CACHE = Path("/tmp/mpfb_tint_cache")
TEX_CACHE.mkdir(parents=True, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def downscale_and_tint_image(img, max_dim=512, tint_rgb=None, tag=""):
    """Resize large textures via native Blender+NumPy for fast mobile APK performance & optional color tint."""
    if img is None:
        return img
    src_path = bpy.path.abspath(img.filepath)
    if not src_path or not os.path.exists(src_path):
        if img.size[0] == 0 or img.size[1] == 0:
            return img
        work = img.copy()
        colorspace = img.colorspace_settings.name
    else:
        work = bpy.data.images.load(src_path, check_existing=False)
        colorspace = img.colorspace_settings.name

    w, h = work.size[0], work.size[1]
    if w == 0 or h == 0:
        return img

    if max(w, h) > max_dim:
        scale = float(max_dim) / float(max(w, h))
        new_w = max(4, int(round(w * scale)))
        new_h = max(4, int(round(h * scale)))
        work.scale(new_w, new_h)
        w, h = new_w, new_h

    if tint_rgb is not None:
        px = np.empty(w * h * 4, dtype=np.float32)
        work.pixels.foreach_get(px)
        px = px.reshape((h, w, 4))
        lum = 0.299 * px[..., 0] + 0.587 * px[..., 1] + 0.114 * px[..., 2]
        # Keep authentic texture shadows & saturation (zero pastel washout!)
        # For bright silver/gray hair on dark base textures, lift luminance so gray actually reads silver.
        if "hair" in tag and max(tint_rgb) >= 0.5:
            lum_norm = np.clip(lum * 0.8 + 0.55, 0.0, 1.0)
        else:
            lum_norm = np.clip(np.power(np.maximum(lum, 0.0), 1.12) * 1.18, 0.0, 1.0)
        for c in range(3):
            px[..., c] = np.clip(lum_norm * tint_rgb[c], 0.0, 1.0)
        work.pixels.foreach_set(px.ravel())
        work.update()

    stem = Path(src_path).stem if src_path else (img.name.replace(".", "_"))
    out_file = TEX_CACHE / f"{tag}_{stem}.png"
    work.filepath_raw = str(out_file)
    work.file_format = "PNG"
    work.save()

    new_img = bpy.data.images.load(str(out_file), check_existing=False)
    try:
        new_img.colorspace_settings.name = colorspace
    except Exception:
        pass
    new_img.pack()

    if work != img and work.users == 0:
        bpy.data.images.remove(work)
    return new_img


def _make_tint_safe_principled(mat, max_dim=512, tint_rgb=None, tag=""):
    """Simplify MPFB2 MAKESKIN node trees cleanly to glTF-ready Principled BSDF + packed resized textures."""
    if not mat or not mat.use_nodes:
        return
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return

    # Find diffuse/color image node feeding Base Color (directly or via Mix/Color node)
    color_tex_node = None
    bc_in = bsdf.inputs.get("Base Color")
    if bc_in and bc_in.is_linked:
        cur = bc_in.links[0].from_node
        if cur.type == "TEX_IMAGE":
            color_tex_node = cur
        else:
            # Walk up one or two hops to find an image texture feeding Base Color
            stack = [cur]
            seen = set()
            while stack:
                nd = stack.pop()
                if nd in seen:
                    continue
                seen.add(nd)
                if nd.type == "TEX_IMAGE" and nd.image:
                    color_tex_node = nd
                    break
                for inp in nd.inputs:
                    if inp.is_linked:
                        stack.append(inp.links[0].from_node)

    if color_tex_node and color_tex_node.image:
        new_img = downscale_and_tint_image(
            color_tex_node.image, max_dim=max_dim, tint_rgb=tint_rgb, tag=tag
        )
        if new_img:
            color_tex_node.image = new_img
            # Connect directly so glTF exporter always picks up the tinted baseColorTexture
            if bc_in:
                for lnk in list(bc_in.links):
                    nt.links.remove(lnk)
                nt.links.new(color_tex_node.outputs["Color"], bc_in)
    elif tint_rgb is not None and bc_in:
        bc_in.default_value = (*tint_rgb, 1.0)

    # Ensure hair/eyebrows preserve alpha cutout cleanly; keep body/eyes/clothes strictly OPAQUE!
    alpha_in = bsdf.inputs.get("Alpha")
    if "hair" in tag or "brow" in tag:
        if alpha_in and not alpha_in.is_linked and color_tex_node:
            nt.links.new(color_tex_node.outputs["Alpha"], alpha_in)
        if hasattr(mat, "blend_method"):
            mat.blend_method = "CLIP"
        if hasattr(mat, "alpha_threshold"):
            mat.alpha_threshold = 0.45
    else:
        if alpha_in:
            for lnk in list(alpha_in.links):
                nt.links.remove(lnk)
            alpha_in.default_value = 1.0
        if hasattr(mat, "blend_method"):
            mat.blend_method = "OPAQUE"

    # Disable harsh specular glare so skin & fabrics look grounded inside Godot
    if "Roughness" in bsdf.inputs and not bsdf.inputs["Roughness"].is_linked:
        if "eye" in tag:
            bsdf.inputs["Roughness"].default_value = 0.16
        elif "skin" in tag:
            bsdf.inputs["Roughness"].default_value = 0.68
        elif "hair" in tag or "brow" in tag:
            bsdf.inputs["Roughness"].default_value = 0.72
        else:
            bsdf.inputs["Roughness"].default_value = 0.78
    if "Specular IOR Level" in bsdf.inputs and "eye" not in tag:
        bsdf.inputs["Specular IOR Level"].default_value = 0.25

    # Remove secondary/bump texture nodes for lean, fast mobile APK assets
    for n in list(nt.nodes):
        if n.type == "TEX_IMAGE" and n != color_tex_node:
            nt.nodes.remove(n)
    nrm_in = bsdf.inputs.get("Normal")
    if nrm_in:
        for lnk in list(nrm_in.links):
            nt.links.remove(lnk)


def optimize_and_tint_object(obj, max_dim=512, tint_rgb=None, tag=""):
    """Optimize Principled BSDF textures & optional garment/hair recolor for clean glTF export."""
    if obj is None or obj.type != "MESH":
        return
    for slot in obj.material_slots:
        _make_tint_safe_principled(slot.material, max_dim=max_dim, tint_rgb=tint_rgb, tag=tag)


def bake_relaxed_rest_pose(rig, meshes):
    """Lower arms gently from T-pose into a natural standing stance & bake as clean rest pose."""
    if rig is None or rig.type != "ARMATURE":
        return
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")

    # Compute rotation deltas using world-space arm direction so L/R always drop DOWN (-Z)
    for side in ("L", "R"):
        pb = rig.pose.bones.get(f"upperarm01.{side}")
        if pb:
            b_vec = (rig.matrix_world.to_3x3() @ (pb.tail - pb.head)).normalized()
            # Target: arm angled down ~68 deg from horizontal, slightly forward
            target_dir = Vector((0.36 if side == "L" else -0.36, -0.06, -0.93)).normalized()
            quat_delta = b_vec.rotation_difference(target_dir)
            pb.rotation_mode = "QUATERNION"
            mat3 = pb.bone.matrix_local.to_3x3()
            local_m = mat3.inverted() @ (quat_delta.to_matrix() @ mat3)
            pb.rotation_quaternion = local_m.to_quaternion()
            bpy.context.view_layer.update()

        lb = rig.pose.bones.get(f"lowerarm01.{side}")
        if lb:
            # Slight natural elbow bend forward (-Y in Blender)
            lb.rotation_mode = "XYZ"
            lb.rotation_euler = Euler((0.18, 0.0, 0.0), "XYZ")

    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")

    # Bake posed mesh deformation into mesh data & apply pose as new rest pose
    # so Godot receives a clean relaxed standing mesh AND matching Skeleton3D!
    for m in meshes:
        if m is None or m.type != "MESH":
            continue
        arm_mod = next((md for md in m.modifiers if md.type == "ARMATURE"), None)
        if arm_mod is None:
            continue
        # Skip meshes with shape keys (safe fallback)
        if m.data.shape_keys:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        bpy.context.view_layer.objects.active = m
        mod_name = arm_mod.name
        arm_obj = arm_mod.object
        try:
            bpy.ops.object.modifier_apply(modifier=mod_name)
        except Exception as e:
            print(f"Modifier apply skip {m.name}: {e}")
            continue
        new_mod = m.modifiers.new(name=mod_name, type="ARMATURE")
        new_mod.object = arm_obj

    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def ground_rig_and_meshes(rig, meshes):
    """Ensure the lowest foot vertex sits exactly at world Z=0."""
    min_z = 999.0
    for m in meshes:
        if m is None or m.type != "MESH":
            continue
        for v in m.bound_box:
            wz = (m.matrix_world @ Vector(v)).z
            if wz < min_z:
                min_z = wz
    if min_z < 900.0 and abs(min_z) > 0.002:
        if rig:
            rig.location.z -= min_z
        else:
            for m in meshes:
                m.location.z -= min_z
        bpy.context.view_layer.update()


def render_preview(name, out_path):
    """Render a quick 3/4 preview image to visually verify character proportions, clothes & textures."""
    scene = bpy.context.scene
    engine_items = [e.identifier for e in scene.render.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engine_items else "BLENDER_EEVEE"
    scene.render.resolution_x = 480
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(out_path)
    scene.world = bpy.data.worlds.new("PrevWorld")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.14, 0.17, 0.22, 1.0)
        bg.inputs[1].default_value = 1.2

    cam_data = bpy.data.cameras.new("PrevCam")
    cam_data.lens = 45
    cam = bpy.data.objects.new("PrevCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = Vector((0.85, -3.15, 1.08))
    direction = Vector((0.0, 0.0, 0.90)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    for lpos, energy in [((2.2, -2.8, 2.5), 140.0), ((-2.0, -1.8, 1.6), 70.0), ((0.0, 2.4, 2.2), 90.0)]:
        ld = bpy.data.lights.new("PrevLight", "AREA")
        ld.energy = energy
        ld.size = 1.8
        lo = bpy.data.objects.new("PrevLight", ld)
        scene.collection.objects.link(lo)
        lo.location = Vector(lpos)
        lo.rotation_euler = (Vector((0.0, 0.0, 1.0)) - lo.location).to_track_quat("-Z", "Y").to_euler()

    bpy.ops.render.render(write_still=True)
    # Remove preview objects before exporting GLB
    for o in list(scene.objects):
        if o.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(o, do_unlink=True)


def build_character(cfg, do_render=False):
    clear_scene()
    name = cfg["name"]
    print(f"=== Building MPFB2 character: {name} ===")

    macro = TargetService.get_default_macro_info_dict()
    for k, v in cfg["macro"].items():
        if k == "race" and isinstance(v, dict):
            macro["race"] = v
        else:
            macro[k] = v

    # CRITICAL: feet_on_ground=False keeps mesh vertices aligned with MPFB2's builtin rig bones!
    # (MPFB2 20261010 shifts mesh up +0.85m without shifting rig when feet_on_ground=True.)
    # We shift rig.location.z to Z=0 at the end via ground_rig_and_meshes so bones + meshes move together!
    basemesh = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=False,
        extra_vertex_groups=True,
        feet_on_ground=False,
        scale=0.1,
        macro_detail_dict=macro,
    )
    basemesh.name = f"{name}_Body"

    # Add clean 53-bone game_engine skeleton FIRST so clothes/hair/eyes auto-rig cleanly
    rig = HumanService.add_builtin_rig(basemesh, "game_engine", import_weights=True)
    rig.name = f"{name}_Rig"

    # Skin (MAKESKIN exports clean Principled BSDF + UV texture to glTF 2.0!)
    skin_path = str(ASSETS / "skins" / cfg["skin"] / f"{cfg['skin']}.mhmat")
    HumanService.set_character_skin(skin_path, basemesh, skin_type="MAKESKIN")
    optimize_and_tint_object(basemesh, max_dim=512, tint_rgb=None, tag=f"{name}_skin")

    meshes = [basemesh]

    # Eyes
    eye_obj = HumanService.add_mhclo_asset(
        str(ASSETS / "eyes" / "low-poly" / "low-poly.mhclo"),
        basemesh,
        asset_type="Eyes",
        subdiv_levels=0,
        material_type="MAKESKIN",
        set_up_rigging=True,
        interpolate_weights=True,
        import_subrig=False,
    )
    if eye_obj:
        eye_obj.name = f"{name}_Eyes"
        if cfg.get("eye_mat"):
            em_path = str(ASSETS / "eyes" / "materials" / f"{cfg['eye_mat']}.mhmat")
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
        optimize_and_tint_object(eye_obj, max_dim=256, tint_rgb=None, tag=f"{name}_eye")
        meshes.append(eye_obj)

    # Eyebrows
    if cfg.get("eyebrow"):
        eb = cfg["eyebrow"]
        eb_obj = HumanService.add_mhclo_asset(
            str(ASSETS / "eyebrows" / eb / f"{eb}.mhclo"),
            basemesh,
            asset_type="Eyebrows",
            subdiv_levels=0,
            material_type="MAKESKIN",
            set_up_rigging=True,
            interpolate_weights=True,
            import_subrig=False,
        )
        if eb_obj:
            eb_obj.name = f"{name}_Brows"
            optimize_and_tint_object(eb_obj, max_dim=256, tint_rgb=cfg.get("hair_tint"), tag=f"{name}_brow")
            meshes.append(eb_obj)

    # Hair
    if cfg.get("hair"):
        hr = cfg["hair"]
        hr_obj = HumanService.add_mhclo_asset(
            str(ASSETS / "hair" / hr / f"{hr}.mhclo"),
            basemesh,
            asset_type="Hair",
            subdiv_levels=0,
            material_type="MAKESKIN",
            set_up_rigging=True,
            interpolate_weights=True,
            import_subrig=False,
        )
        if hr_obj:
            hr_obj.name = f"{name}_Hair"
            optimize_and_tint_object(hr_obj, max_dim=512, tint_rgb=cfg.get("hair_tint"), tag=f"{name}_hair")
            meshes.append(hr_obj)

    # Outfit
    if cfg.get("outfit"):
        of = cfg["outfit"]
        of_obj = HumanService.add_mhclo_asset(
            str(ASSETS / "clothes" / of / f"{of}.mhclo"),
            basemesh,
            asset_type="Clothes",
            subdiv_levels=0,
            material_type="MAKESKIN",
            set_up_rigging=True,
            interpolate_weights=True,
            import_subrig=False,
        )
        if of_obj:
            of_obj.name = f"{name}_Outfit"
            optimize_and_tint_object(of_obj, max_dim=512, tint_rgb=cfg.get("outfit_tint"), tag=f"{name}_outfit")
            meshes.append(of_obj)

    # Shoes / Boots
    if cfg.get("shoes"):
        sh = cfg["shoes"]
        sh_obj = HumanService.add_mhclo_asset(
            str(ASSETS / "clothes" / sh / f"{sh}.mhclo"),
            basemesh,
            asset_type="Clothes",
            subdiv_levels=0,
            material_type="MAKESKIN",
            set_up_rigging=True,
            interpolate_weights=True,
            import_subrig=False,
        )
        if sh_obj:
            sh_obj.name = f"{name}_Shoes"
            optimize_and_tint_object(sh_obj, max_dim=256, tint_rgb=cfg.get("shoes_tint"), tag=f"{name}_shoes")
            meshes.append(sh_obj)

    # Physically bake shape keys & apply MASK modifiers (helpers + body hidden under clothes)
    # so mobile glTF drops thousands of invisible vertices while keeping the Armature modifier intact!
    bpy.ops.object.select_all(action="DESELECT")
    basemesh.select_set(True)
    bpy.context.view_layer.objects.active = basemesh
    if basemesh.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    mask_names = [md.name for md in basemesh.modifiers if md.type == "MASK"]
    for mn in mask_names:
        try:
            bpy.ops.object.modifier_move_to_index(modifier=mn, index=0)
            bpy.ops.object.modifier_apply(modifier=mn)
        except Exception as e:
            print(f"Mask apply skip {mn}: {e}")
    # Remove unused material slots left empty after deleting hidden body/torso/legs
    used_mats = {p.material_index for p in basemesh.data.polygons}
    for idx in range(len(basemesh.data.materials) - 1, -1, -1):
        if idx not in used_mats:
            basemesh.active_material_index = idx
            try:
                bpy.ops.object.material_slot_remove()
            except Exception:
                pass

    ground_rig_and_meshes(rig, meshes)

    # Also log mesh/bone summary for debugging
    for m in meshes:
        print(f"  mesh {m.name}: {len(m.data.vertices)} verts, mods={[md.type for md in m.modifiers]}")

    if do_render:
        prev_file = TEX_CACHE / f"preview_{name}.png"
        render_preview(name, prev_file)
        print(f"Preview rendered: {prev_file}")

    # Export clean GLB with Skeleton3D, skin weights, normals, UVs, and packed textures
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
    print(f"Exported {out_glb} ({out_glb.stat().st_size // 1024} KB, {total_verts} verts)")


CHARACTERS = [
    {
        "name": "tobi",
        "macro": {"gender": 1.0, "age": 0.44, "muscle": 0.62, "weight": 0.48, "height": 0.62, "proportions": 0.55, "race": {"asian": 0.1, "caucasian": 0.85, "african": 0.05}},
        "skin": "young_caucasian_male2",
        "eye_mat": "brown",
        "eyebrow": "eyebrow002",
        "hair": "short02",
        "hair_tint": (0.14, 0.10, 0.08),
        "outfit": "male_elegantsuit01",
        "outfit_tint": (0.28, 0.42, 0.68),  # Investigating Officer navy
        "shoes": "shoes04",
        "shoes_tint": (0.22, 0.18, 0.16),
    },
    {
        "name": "nadia",
        "macro": {"gender": 0.0, "age": 0.66, "muscle": 0.44, "weight": 0.52, "height": 0.48, "proportions": 0.5, "race": {"asian": 0.05, "caucasian": 0.9, "african": 0.05}},
        "skin": "middleage_caucasian_female",
        "eye_mat": "grey",
        "eyebrow": "eyebrow004",
        "hair": "ponytail01",
        "hair_tint": (0.28, 0.27, 0.26),  # Salt-and-pepper tied back
        "outfit": "female_elegantsuit01",
        "outfit_tint": (0.24, 0.34, 0.48),  # Deep slate-blue caretaker blazer & slacks
        "shoes": "shoes03",
        "shoes_tint": (0.22, 0.15, 0.11),
    },
    {
        "name": "lind",
        "macro": {"gender": 1.0, "age": 0.78, "muscle": 0.52, "weight": 0.56, "height": 0.68, "proportions": 0.5, "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0}},
        "skin": "old_caucasian_male",
        "eye_mat": "lightblue",
        "eyebrow": "eyebrow007",
        "hair": "short02",
        "hair_tint": (0.62, 0.64, 0.68),  # Silver-gray neatly parted hair
        "outfit": "male_casualsuit05",
        "outfit_tint": (0.14, 0.22, 0.38),  # Deep navy alpine field jacket
        "shoes": "shoes03",
        "shoes_tint": (0.22, 0.14, 0.10),
    },
    {
        "name": "elena",
        "macro": {"gender": 0.0, "age": 0.52, "muscle": 0.5, "weight": 0.46, "height": 0.5, "proportions": 0.52, "race": {"asian": 0.85, "caucasian": 0.15, "african": 0.0}},
        "skin": "young_asian_female",
        "eye_mat": "brown",
        "eyebrow": "eyebrow003",
        "hair": "bob02",
        "hair_tint": (0.10, 0.07, 0.06),  # Dark wavy bob
        "outfit": "male_casualsuit05",
        "outfit_tint": (0.22, 0.30, 0.15),  # Rich olive expedition field jacket & trousers
        "shoes": "shoes03",
        "shoes_tint": (0.22, 0.14, 0.10),
    },
    {
        "name": "soren",
        "macro": {"gender": 1.0, "age": 0.46, "muscle": 0.66, "weight": 0.5, "height": 0.56, "proportions": 0.5, "race": {"asian": 0.85, "caucasian": 0.15, "african": 0.0}},
        "skin": "young_asian_male",
        "eye_mat": "brown",
        "eyebrow": "eyebrow001",
        "hair": "short01",
        "hair_tint": (0.09, 0.08, 0.08),
        "outfit": "male_worksuit01",
        "outfit_tint": (0.86, 0.26, 0.04),  # Bold hi-vis orange utility worksuit!
        "shoes": "shoes06",
        "shoes_tint": (0.20, 0.14, 0.10),
    },
    {
        "name": "maya",
        "macro": {"gender": 0.0, "age": 0.46, "muscle": 0.52, "weight": 0.46, "height": 0.50, "proportions": 0.52, "race": {"asian": 0.65, "caucasian": 0.25, "african": 0.10}},
        "skin": "young_asian_female",
        "eye_mat": "brown",
        "eyebrow": "eyebrow004",
        "hair": "braid01",
        "hair_tint": (0.11, 0.075, 0.06),  # Dark wavy braid
        "outfit": "male_casualsuit05",
        "outfit_tint": (0.11, 0.28, 0.34),  # Deep teal-slate winter expedition parka
        "shoes": "shoes03",
        "shoes_tint": (0.20, 0.13, 0.09),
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
    for cfg in CHARACTERS:
        if only and cfg["name"] not in only:
            continue
        build_character(cfg, do_render=do_render)
    print("MPFB2 CHARACTER EXPORT COMPLETE!")


if __name__ == "__main__":
    main()
