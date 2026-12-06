"""High-resolution delivery renders from the delivered pet source scenes.

Run with Blender after opening a pet .blend:
    blender --background pet.blend --python pet_final_look.py

The output is presentation art for review; the gameplay-facing RGBA atlases stay
in game/assets/hd/pets and game/assets/effects/pets.
"""
import json
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path("/Users/tianzuoxin/Desktop/sanguo/game/assets")
FINAL = ROOT / "hd/pets/final"
STAGING = Path(os.environ.get("PET_FINAL_DIR", "/tmp/sanguo_pet_final"))
TILE = (1200, 1000)
SPECIES_META = {
    "wolf": ("野狼", "灰狼 · 青玉眼", "高速连击", "普通"),
    "tiger": ("猛虎", "赤金虎 · 墨纹", "近战破甲", "普通"),
    "elephant": ("巨象", "岩灰巨象 · 象牙", "高生命防御", "普通"),
    "winged_serpent": ("翼蛇", "翠鳞翼蛇 · 风翼", "风毒机动", "普通"),
    "poison_spider": ("毒蜘蛛", "紫曜毒蛛 · 酸绿瞳", "中毒牵制", "普通"),
    "roc": ("大鹏金翅鸟", "朱羽金翅 · 钩喙", "高速远程", "稀有"),
    "great_kun": ("北溟巨鲲", "深海巨鲲 · 月尾", "水攻", "稀有"),
    "five_claw_dragon": ("五爪金龙", "金鳞五爪 · 鹿角", "龙威防御", "稀有"),
    "qilin": ("麒麟", "青玉麒麟 · 金鬃", "治疗守护", "稀有"),
}
CAMERA_ANGLE = 32
ACCENTS = {
    "wolf": (0.20, 0.92, 0.72),
    "tiger": (1.0, 0.58, 0.20),
    "elephant": (0.35, 0.72, 0.66),
    "winged_serpent": (0.26, 0.96, 0.78),
    "poison_spider": (0.64, 0.94, 0.25),
    "roc": (1.0, 0.67, 0.22),
    "great_kun": (0.22, 0.72, 1.0),
    "five_claw_dragon": (1.0, 0.80, 0.30),
    "qilin": (0.55, 0.95, 0.62),
}


def _clear(prefix):
    for obj in list(bpy.data.objects):
        if obj.name.startswith(prefix):
            bpy.data.objects.remove(obj, do_unlink=True)
    collection = bpy.data.collections.get(prefix)
    if collection:
        bpy.data.collections.remove(collection)
    return bpy.data.collections.new(prefix)


def _material(name, color, metallic=0.0, roughness=0.45, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def _make_ground(collection):
    mesh = bpy.data.meshes.new("FINAL_ground")
    mesh.from_pydata([(-5, -5, 0), (5, -5, 0), (5, 5, 0), (-5, 5, 0)], [], [(0, 1, 2, 3)])
    obj = bpy.data.objects.new("FINAL_ground", mesh)
    collection.objects.link(obj)
    material = _material("FINAL ground", (0.022, 0.030, 0.040), roughness=0.9)
    mesh.materials.append(material)
    return obj


def _make_platform(collection, accent, z=0.012):
    segments = 96
    inner, outer = 0.28, 2.72
    verts = []
    for ring in (inner, outer):
        for index in range(segments):
            theta = math.tau * index / segments
            verts.append((math.cos(theta) * ring, math.sin(theta) * ring, z))
    faces = []
    for index in range(segments):
        nxt = (index + 1) % segments
        faces.append((index, nxt, segments + nxt, segments + index))
    mesh = bpy.data.meshes.new("FINAL_platform")
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("FINAL_platform", mesh)
    collection.objects.link(obj)
    material = _material("FINAL platform stone", (0.030, 0.043, 0.052), roughness=0.55, metallic=0.12)
    mesh.materials.append(material)
    rim_material = _material("FINAL platform accent", accent, roughness=0.26, emission=0.8)
    rim_curve = bpy.data.curves.new("FINAL_platform_rim", "CURVE")
    rim_curve.dimensions = "3D"
    rim_curve.bevel_depth = 0.010
    rim_curve.bevel_resolution = 3
    spline = rim_curve.splines.new("POLY")
    spline.points.add(segments)
    for index in range(segments + 1):
        theta = math.tau * (index % segments) / segments
        spline.points[index].co = (math.cos(theta) * 2.73, math.sin(theta) * 2.73, z + 0.016, 1)
    rim_obj = bpy.data.objects.new("FINAL_platform_rim", rim_curve)
    collection.objects.link(rim_obj)
    rim_curve.materials.append(rim_material)
    return obj


def _make_backdrop(collection):
    mesh = bpy.data.meshes.new("FINAL_backdrop")
    mesh.from_pydata([(-16, 5.8, -2), (16, 5.8, -2), (16, 5.8, 12), (-16, 5.8, 12)], [], [(0, 1, 2, 3)])
    obj = bpy.data.objects.new("FINAL_backdrop", mesh)
    collection.objects.link(obj)
    material = bpy.data.materials.new("FINAL backdrop gradient")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    texcoord = nodes.new("ShaderNodeTexCoord")
    gradient = nodes.new("ShaderNodeTexGradient")
    gradient.gradient_type = "SPHERICAL"
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.15
    ramp.color_ramp.elements[0].color = (0.008, 0.012, 0.02, 1)
    ramp.color_ramp.elements[1].position = 0.85
    ramp.color_ramp.elements[1].color = (0.06, 0.11, 0.15, 1)
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Location"].default_value = (0.5, 0.5, 0.0)
    mapping.inputs["Scale"].default_value = (0.22, 0.48, 0.36)
    emission = nodes.new("ShaderNodeEmission")
    emission.inputs["Strength"].default_value = 0.22
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(texcoord.outputs["Generated"], mapping.inputs["Vector"])
    links.new(mapping.outputs["Vector"], gradient.inputs["Vector"])
    links.new(gradient.outputs["Color"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], emission.inputs["Color"])
    links.new(emission.outputs["Emission"], output.inputs["Surface"])
    mesh.materials.append(material)
    return obj


def _make_shadow(collection):
    mesh = bpy.data.meshes.new("FINAL_contact_shadow")
    verts = [(0, 0, 0.021)]
    faces = []
    segments = 64
    for index in range(segments):
        theta = math.tau * index / segments
        verts.append((math.cos(theta) * 2.2, math.sin(theta) * 1.45, 0.021))
    for index in range(segments):
        faces.append((0, 1 + index, 1 + (index + 1) % segments))
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("FINAL_contact_shadow", mesh)
    collection.objects.link(obj)
    material = bpy.data.materials.new("FINAL contact shadow fade")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    coord = nodes.new("ShaderNodeTexCoord")
    length = nodes.new("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (0.45, 0.68, 1.0)
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 0.50)
    ramp.color_ramp.elements[1].position = 0.82
    ramp.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 0.0)
    transparent = nodes.new("ShaderNodeBsdfTransparent")
    emission = nodes.new("ShaderNodeEmission")
    emission.inputs["Color"].default_value = (0, 0, 0, 1)
    emission.inputs["Strength"].default_value = 0.0
    mix = nodes.new("ShaderNodeMixShader")
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(coord.outputs["Generated"], mapping.inputs["Vector"])
    links.new(mapping.outputs["Vector"], length.inputs[0])
    links.new(length.outputs["Value"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], mix.inputs[0])
    links.new(transparent.outputs["BSDF"], mix.inputs[1])
    links.new(emission.outputs["Emission"], mix.inputs[2])
    links.new(mix.outputs["Shader"], output.inputs["Surface"])
    material.blend_method = "BLEND"
    mesh.materials.append(material)
    return obj


def _light_rig(collection):
    for name, loc, energy, size, color in [
        ("FINAL_key", (3.0, -4.8, 5.6), 660, 2.4, (1.0, 0.82, 0.64)),
        ("FINAL_rim", (-3.4, 2.6, 4.6), 1150, 1.8, (0.35, 0.67, 1.0)),
        ("FINAL_fill", (4.3, 2.4, 2.5), 220, 3.4, (0.9, 0.58, 0.38)),
    ]:
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.shape = "DISK"
        data.size = size
        data.color = color
        obj = bpy.data.objects.new(name, data)
        collection.objects.link(obj)
        obj.location = loc
        obj.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def _camera(collection):
    data = bpy.data.cameras.new("FINAL_camera")
    obj = bpy.data.objects.new("FINAL_camera", data)
    collection.objects.link(obj)
    data.type = "ORTHO"
    data.ortho_scale = 3.25
    target = Vector((0, 0, 0.86))
    obj.location = (target.x, target.y - 8.5, target.z + 3.2)
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = obj
    return obj


def _world(scene):
    scene.world = bpy.data.worlds.new("FINAL_world") if scene.world is None else scene.world
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.003, 0.006, 0.01, 1)
    bg.inputs["Strength"].default_value = 0.10


def _scene_settings(scene):
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 96
    scene.render.film_transparent = False
    scene.render.resolution_x, scene.render.resolution_y = TILE
    scene.render.resolution_percentage = 100
    scene.render.fps = 50
    scene.render.fps_base = 3
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -0.35
    _world(scene)


def _make_render_copy(scene, mesh, collection):
    obj = mesh.copy()
    obj.data = mesh.data.copy()
    obj.name = "FINAL_render_mesh"
    obj.data.name = "FINAL_render_mesh_data"
    collection.objects.link(obj)
    obj.parent = mesh.parent
    obj.matrix_world = mesh.matrix_world.copy()
    obj.hide_render = False
    obj.hide_set(False)
    for modifier in list(obj.modifiers):
        if modifier.type == "ARMATURE":
            modifier.object = mesh.parent
    subdivision = obj.modifiers.new("FINAL presentation smoothing", "SUBSURF")
    subdivision.levels = 1
    subdivision.render_levels = 2
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    mesh.hide_render = True
    return obj


def _add_fur(obj, collection):
    group = obj.vertex_groups.new(name="FINAL_fur_density")
    fur_material_indices = {0}
    for polygon in obj.data.polygons:
        if polygon.material_index in fur_material_indices:
            group.add(list(polygon.vertices), 1.0, "ADD")
    obj.modifiers.new("FINAL fur hair", "PARTICLE_SYSTEM")
    system = obj.particle_systems[-1]
    settings = system.settings
    settings.type = "HAIR"
    settings.count = 2400
    settings.hair_length = 0.045
    settings.use_advanced_hair = True
    settings.hair_step = 3
    settings.display_step = 2
    settings.render_step = 3
    settings.child_type = "INTERPOLATED"
    settings.child_percent = 2
    settings.rendered_child_count = 3
    settings.child_radius = 0.02
    settings.root_radius = 1.0
    settings.tip_radius = 0.08
    settings.radius_scale = 0.00155
    settings.use_close_tip = True
    system.vertex_group_density = group.name
    system.seed = 19
    return system


def _add_aura(collection, accent):
    material = _material("FINAL aura", accent, roughness=0.20, emission=2.0)
    for index in range(9):
        theta = index * math.tau / 9 + 0.3
        radius = 1.35 + 0.22 * (index % 3)
        z = 0.42 + 0.15 * (index % 4)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.010 + 0.004 * (index % 3), location=(math.cos(theta) * radius, math.sin(theta) * radius * 0.55, z))
        orb = bpy.context.object
        orb.name = "FINAL_aura_mote_%02d" % index
        for old in list(orb.users_collection):
            old.objects.unlink(orb)
        collection.objects.link(orb)
        orb.data.materials.append(material)
    for index in range(3):
        curve = bpy.data.curves.new("FINAL_aura_arc_%02d" % index, "CURVE")
        curve.dimensions = "3D"
        curve.bevel_depth = 0.0028
        spline = curve.splines.new("POLY")
        count = 28
        spline.points.add(count - 1)
        for step in range(count):
            theta = -1.0 + 2.2 * step / (count - 1)
            x = math.cos(theta) * (1.35 + index * 0.13)
            y = 0.55 - 0.22 * index
            z = 0.55 + math.sin(theta * 1.4) * 0.65
            spline.points[step].co = (x, y, z, 1)
        obj = bpy.data.objects.new("FINAL_aura_arc_%02d" % index, curve)
        collection.objects.link(obj)
        curve.materials.append(material)


def _settle_pose(scene, rig):
    scene.frame_set(1)
    if rig.animation_data:
        rig.animation_data.action = bpy.data.actions.get(rig.name.split("_RIG")[0] + "_idle")
    bpy.context.view_layer.update()


def _render(scene, output):
    scene.render.filepath = str(output)
    bpy.ops.render.render(write_still=True)


def build():
    slug = os.environ.get("PET_SLUG")
    if not slug:
        raise RuntimeError("PET_SLUG is required")
    FINAL.mkdir(parents=True, exist_ok=True)
    STAGING.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    rig = next((obj for obj in scene.objects if obj.type == "ARMATURE"), None)
    mesh = next((obj for obj in scene.objects if obj.type == "MESH"), None)
    if rig is None or mesh is None:
        raise RuntimeError("pet rig or mesh missing")
    _scene_settings(scene)
    collection = _clear("FINAL_")
    scene.collection.children.link(collection)
    accent = ACCENTS[slug]
    _make_ground(collection)
    _make_platform(collection, accent)
    _make_backdrop(collection)
    _make_shadow(collection)
    _light_rig(collection)
    _camera(collection)
    _add_aura(collection, accent)
    render_mesh = _make_render_copy(scene, mesh, collection)
    if slug in {"wolf", "tiger", "qilin"}:
        _add_fur(render_mesh, collection)
    rig.rotation_euler.z = math.radians(CAMERA_ANGLE)
    _settle_pose(scene, rig)
    name, subtitle, role, rarity = SPECIES_META.get(slug, (slug, "", "", ""))
    output = FINAL / f"{slug}_hero.png"
    _render(scene, output)
    print("PET_FINAL_HERO", slug, output)


if __name__ == "__main__":
    build()
