"""
Blender 4.x headless/GUI script to generate the Grand Lobby blockout for
WHITEOUT: STATION 9 (Kestrel Ridge Station) and export it as a .glb for Godot 4.

Run headless on Windows or Linux:
    blender --background --python assets/blender/scripts/build_lobby.py
"""

from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[3]
BLEND_OUT = ROOT / "assets" / "blender" / "lobby.blend"
GLB_OUT = ROOT / "assets" / "models" / "lobby.glb"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name, color, roughness=0.75, metallic=0.0, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def add_box(name, size, loc, mat):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    return obj


def build_lobby():
    clear_scene()

    m_wood_dark = make_material("WoodDark", (0.14, 0.08, 0.05), roughness=0.62)
    m_wood_warm = make_material("WoodWarm", (0.28, 0.16, 0.09), roughness=0.55)
    m_plaster = make_material("PlasterWall", (0.23, 0.24, 0.26), roughness=0.88)
    m_rug = make_material("CrimsonRug", (0.28, 0.06, 0.07), roughness=0.95)
    m_brass = make_material("Brass", (0.72, 0.54, 0.22), roughness=0.28, metallic=0.85)
    m_bulb = make_material(
        "WarmBulb",
        (1.0, 0.82, 0.48),
        roughness=0.2,
        emission=(1.0, 0.72, 0.34),
        emission_strength=6.0,
    )
    m_clock_face = make_material("ClockFace", (0.86, 0.82, 0.74), roughness=0.5)

    # Room shell (12m wide x 10m deep x 4.4m tall)
    add_box("Floor", (12.0, 10.0, 0.2), (0, 0, -0.1), m_wood_dark)
    add_box("Ceiling", (12.0, 10.0, 0.2), (0, 0, 4.5), m_wood_dark)
    add_box("Wall_North", (12.0, 0.25, 4.6), (0, 5.0, 2.2), m_plaster)
    add_box("Wall_South", (12.0, 0.25, 4.6), (0, -5.0, 2.2), m_plaster)
    add_box("Wall_West", (0.25, 10.0, 4.6), (-6.0, 0, 2.2), m_plaster)
    add_box("Wall_East", (0.25, 10.0, 4.6), (6.0, 0, 2.2), m_plaster)

    # Wainscoting trim
    add_box("Wainscot_North", (11.8, 0.08, 1.25), (0, 4.86, 0.62), m_wood_warm)
    add_box("Wainscot_West", (0.08, 9.8, 1.25), (-5.86, 0, 0.62), m_wood_warm)
    add_box("Wainscot_East", (0.08, 9.8, 1.25), (5.86, 0, 0.62), m_wood_warm)

    # Center runner rug
    add_box("LobbyRug", (3.2, 7.2, 0.02), (0, 0.3, 0.01), m_rug)

    # Reception desk (North-West side)
    add_box("ReceptionDesk_Base", (3.4, 0.85, 1.05), (-2.2, 2.8, 0.525), m_wood_warm)
    add_box("ReceptionDesk_Top", (3.55, 1.0, 0.08), (-2.2, 2.8, 1.09), m_wood_dark)

    # Brass key rack behind reception desk
    add_box("KeyRack", (1.6, 0.08, 0.75), (-2.2, 4.82, 1.85), m_wood_dark)
    for i in range(5):
        x = -2.8 + i * 0.3
        add_box(f"KeyHook_{i}", (0.04, 0.08, 0.14), (x, 4.74, 1.85), m_brass)

    # Frozen Lobby Clock (22:18)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.45, depth=0.1, location=(0, 4.82, 2.85), rotation=(1.5708, 0, 0))
    clock_rim = bpy.context.active_object
    clock_rim.name = "LobbyClock_Rim"
    clock_rim.data.materials.append(m_brass)

    bpy.ops.mesh.primitive_cylinder_add(radius=0.39, depth=0.06, location=(0, 4.77, 2.85), rotation=(1.5708, 0, 0))
    clock_face = bpy.context.active_object
    clock_face.name = "LobbyClock_Face"
    clock_face.data.materials.append(m_clock_face)

    # Front storm doors (South) & Basement door (North-East)
    add_box("FrontDoors", (2.1, 0.16, 2.6), (0, -4.85, 1.3), m_wood_dark)
    add_box("BasementDoor", (1.15, 0.16, 2.3), (3.8, 4.85, 1.15), m_wood_dark)
    add_box("BasementHandle", (0.06, 0.1, 0.16), (3.38, 4.73, 1.1), m_brass)

    # Overhead brass chandelier
    bpy.ops.mesh.primitive_cylinder_add(radius=0.72, depth=0.12, location=(0, 0, 3.65))
    chan = bpy.context.active_object
    chan.name = "Chandelier_Ring"
    chan.data.materials.append(m_brass)

    add_box("Chandelier_Chain", (0.05, 0.05, 0.8), (0, 0, 4.05), m_brass)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.12, location=(0, 0, 3.5))
    bulb = bpy.context.active_object
    bulb.name = "Chandelier_Bulb"
    bulb.data.materials.append(m_bulb)

    # Ensure output folders exist and save
    BLEND_OUT.parent.mkdir(parents=True, exist_ok=True)
    GLB_OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))
    bpy.ops.export_scene.gltf(filepath=str(GLB_OUT), export_format="GLB")
    print(f"Saved {BLEND_OUT} and exported {GLB_OUT}")


if __name__ == "__main__":
    build_lobby()
