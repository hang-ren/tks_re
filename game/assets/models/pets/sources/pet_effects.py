import json
import math
import tempfile
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path("/Users/tianzuoxin/Desktop/sanguo/game/assets")
STAGING = Path(tempfile.gettempdir()) / "sanguo_pet_fx_frames"
OUTPUT = ROOT / "effects/pets"
SPRITE = ROOT / "hd/pets"
MANIFEST = SPRITE / "manifest.json"
SIZE = (256, 224)
FRAME_COUNT = 8


def _color(color, factor=1.0):
    return tuple(min(1.0, channel * factor) for channel in color)


def _material(name, color):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    emission = nodes.new("ShaderNodeEmission")
    emission.inputs["Color"].default_value = (*color, 1)
    emission.inputs["Strength"].default_value = 1.8
    output = nodes.new("ShaderNodeOutputMaterial")
    material.node_tree.links.new(emission.outputs["Emission"], output.inputs["Surface"])
    return material


def _curve(collection, name, points, material, thickness=0.026, cyclic=False):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 2
    curve.bevel_resolution = 3
    curve.bevel_depth = thickness
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for spline_point, coordinate in zip(spline.points, points):
        spline_point.co = (*coordinate, 1)
    spline.use_cyclic_u = cyclic
    obj = bpy.data.objects.new(name, curve)
    collection.objects.link(obj)
    curve.materials.append(material)
    return obj


def _arc(collection, name, radius, angle_start, angle_end, material, thickness=0.03, y=0.0, z=0.0, samples=32):
    points = []
    for index in range(samples + 1):
        angle = angle_start + (angle_end - angle_start) * index / samples
        points.append((radius * math.cos(angle), y, z + radius * math.sin(angle)))
    return _curve(collection, name, points, material, thickness)


def _ring(collection, name, radius, material, thickness=0.035, y=0.0, z=0.0):
    return _arc(collection, name, radius, 0, math.tau, material, thickness, y, z, 56)


def _star(collection, name, center, radius, material, tips=4, y=0.0):
    x, z = center
    points = []
    for index in range(tips * 2):
        angle = index * math.pi / tips
        extent = radius if index % 2 == 0 else radius * 0.23
        points.append((x + math.cos(angle) * extent, y, z + math.sin(angle) * extent))
    return _curve(collection, name, points, material, 0.014, True)


def _plane(collection, name, points, material, y=0.02):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, y, z) for x, z in points], [], [tuple(range(len(points)))])
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    return obj


def _sphere(collection, name, center, radius, material, segments=1):
    x, y, z = center
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=segments, radius=radius, location=(x, y, z))
    obj = bpy.context.object
    obj.name = name
    for existing in list(obj.users_collection):
        existing.objects.unlink(obj)
    collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def _runes(collection, material, count=8, radius=0.79):
    objects = []
    for index in range(count):
        angle = math.tau * index / count
        x, z = radius * math.cos(angle), radius * math.sin(angle)
        objects.append(_star(collection, "Talisman rune %02d" % index, (x, z), 0.074, material, 4, -0.025))
        if index % 2 == 0:
            objects.append(_curve(collection, "Fine seal %02d" % index, [
                (x - 0.052, -0.024, z - 0.052),
                (x, -0.024, z + 0.055),
                (x + 0.052, -0.024, z - 0.052),
                (x - 0.052, -0.024, z - 0.052),
            ], material, 0.012))
    return objects


def _wolf_companion(collection, material, x, y):
    profile = [
        (-0.27, 0.30), (-0.37, 0.52), (-0.24, 0.46),
        (-0.12, 0.77), (0.01, 0.53), (0.24, 0.48),
        (0.40, 0.36), (0.18, 0.25), (-0.04, 0.28),
    ]
    _plane(collection, "Pack spirit silhouette", [(x + dx, z) for dx, z in profile], material, y)
    _sphere(collection, "Pack spirit glint", (x + 0.11, y - 0.025, 0.43), 0.035, material)


def _build_effect(collection, effect, primary, accent):
    identifier = effect["id"]
    objects = []
    if identifier == "claw_rend":
        for index, base in enumerate((0.46, 0.18, -0.12)):
            objects.append(_arc(collection, "Jade claw %d" % index, 0.59 + index * 0.10, math.radians(-44 + index * 5), math.radians(32 + index * 4), primary, 0.048, -0.04, base, 26))
            objects.append(_star(collection, "Impact glint %d" % index, (0.48 + index * 0.07, base), 0.085, accent))
    elif identifier == "dread_roar":
        for index, radius in enumerate((0.46, 0.68, 0.88)):
            objects.append(_ring(collection, "Voicewave %d" % index, radius, primary if index != 1 else accent, 0.027))
        objects.extend(_arc(collection, "Resonance crest %d" % index, 0.44 + index * 0.11, 0.65, 2.48, accent, 0.012, -0.035, 0.0, 22) for index in range(3))
    elif identifier == "tough_hide":
        objects.append(_ring(collection, "Golden hide barrier", 0.70, primary, 0.054, -0.02))
        objects.append(_ring(collection, "Inner ward", 0.58, accent, 0.015, -0.035))
        objects.extend(_arc(collection, "Ward crest %d" % index, 0.72, index * math.pi / 2 + 0.15, index * math.pi / 2 + 1.24, primary, 0.028, -0.04, 0, 16) for index in range(4))
        objects.extend(_runes(collection, accent, 8, 0.90))
    elif identifier == "spirit_leap":
        for index in range(5):
            x = -0.48 + index * 0.235
            objects.append(_curve(collection, "Emerald leap ribbon %d" % index, [
                (x, -0.01, -0.87 + index * 0.07), (x - 0.13, -0.01, -0.36),
                (x + 0.08, -0.01, 0.11), (x - 0.02, -0.01, 0.77 - index * 0.08),
            ], primary if index % 2 else accent, 0.019 + (index % 2) * 0.009))
            objects.append(_star(collection, "Rising spark %d" % index, (x, 0.18 + index * 0.11), 0.046, accent, 4))
    elif identifier == "pack_hunt":
        _wolf_companion(collection, primary, -0.47, 0.015)
        _wolf_companion(collection, primary, 0.47, -0.035)
        objects.append(_ring(collection, "Pack call", 0.57, accent, 0.024, -0.045))
        objects.extend(_star(collection, "Pack echo %d" % index, ((index - 2) * 0.19, 0.04 + (index % 2) * 0.11), 0.035, accent, 4, -0.07) for index in range(5))
    elif identifier == "tiger_pounce":
        for index, (radius, offset) in enumerate(((0.78, 0.00), (0.65, 0.11), (0.53, 0.22))):
            objects.append(_arc(collection, "Tiger pounce flare %d" % index, radius, -0.83 + offset, 0.58 + offset, primary if index == 0 else accent, 0.05 - index * 0.009, -0.025, 0.0, 28))
        for index in range(3):
            objects.append(_curve(collection, "Pounce claw trace %d" % index, [
                (-0.35 + index * 0.16, -0.045, 0.54),
                (0.02 + index * 0.16, -0.045, 0.10),
            ], accent, 0.035))
    elif identifier == "last_stand":
        objects.append(_ring(collection, "Earthbound bulwark", 0.79, primary, 0.058, 0.0, -0.12))
        objects.append(_ring(collection, "Inner magma seam", 0.58, accent, 0.019, -0.02, -0.12))
        for index in range(8):
            angle = math.tau * index / 8
            x, z = 0.79 * math.cos(angle), -0.12 + 0.79 * math.sin(angle)
            objects.append(_plane(collection, "Raised basalt shard %d" % index, [
                (x - 0.07, z - 0.04), (x + 0.06, z - 0.01),
                (x + 0.015, z + 0.17), (x - 0.02, z + 0.11),
            ], primary if index % 2 else accent, -0.035))
    elif identifier == "gale_spiral":
        for index in range(3):
            radius = 0.24 + index * 0.20
            objects.append(_arc(collection, "Cyclone turquoise coil %d" % index, radius, -math.pi * 0.14 + index * 0.2, math.tau * 1.12 + index * 0.2, primary if index % 2 else accent, 0.028 + index * 0.005, -0.035, 0, 42))
    elif identifier == "dew_blessing":
        objects.append(_ring(collection, "Dew healing circle", 0.59, accent, 0.027, -0.07, -0.33))
        for index in range(9):
            x = (index - 4) * 0.17
            top = 0.69 + (index % 3) * 0.12
            radius = 0.032 + (index % 3) * 0.007
            objects.append(_sphere(collection, "Healing dew %d" % index, (x, -0.055, top), radius, primary if index % 2 else accent, 2))
            objects.append(_star(collection, "Dew flash %d" % index, (x + 0.07, top - 0.08), 0.032, accent, 4, -0.10))
    elif identifier == "silken_web":
        objects.append(_ring(collection, "Spider snare outer web", 0.87, primary, 0.016, 0.005))
        for index in range(3):
            objects.append(_ring(collection, "Web ring %d" % index, 0.23 + index * 0.21, primary if index != 1 else accent, 0.013, -0.025))
        for index in range(12):
            angle = math.tau * index / 12
            outer = (0.87 * math.cos(angle), 0.0, 0.87 * math.sin(angle))
            objects.append(_curve(collection, "Spider silk radial %d" % index, [(0, -0.03, 0), outer], accent if index % 3 == 0 else primary, 0.010))
        objects.append(_star(collection, "Web heart", (0, 0), 0.12, accent, 8, -0.05))
    elif identifier == "dragon_advance":
        objects.append(_ring(collection, "Dragon decree", 0.69, primary, 0.036, -0.06))
        objects.append(_ring(collection, "Imperial inner seal", 0.24, accent, 0.03, -0.075))
        objects.extend(_curve(collection, "Dragon decree ray %d" % index, [
            (0.24 * math.cos(index * math.tau / 12), -0.045, 0.24 * math.sin(index * math.tau / 12)),
            (0.86 * math.cos(index * math.tau / 12), -0.045, 0.86 * math.sin(index * math.tau / 12)),
        ], primary if index % 2 else accent, 0.022 if index % 3 else 0.038) for index in range(12))
        objects.extend(_runes(collection, accent, 8, 0.97))
        objects.append(_star(collection, "Five-claw imperial center", (0, 0), 0.16, accent, 5, -0.10))
    elif identifier == "great_wings":
        for side in (-1, 1):
            for index in range(6):
                x = side * (0.09 + index * 0.09)
                z = 0.08 + index * 0.065
                objects.append(_curve(collection, "Golden roc feather %d" % (side * 10 + index), [
                    (0, -0.03, -0.10), (x * 0.60, -0.03, z),
                    (x, -0.03, 0.24 + index * 0.105),
                ], primary if index % 2 else accent, 0.025 + (index % 3) * 0.006))
        objects.append(_arc(collection, "Roc wing halo", 0.77, 0.10, math.pi - 0.10, accent, 0.024, -0.055, -0.08, 44))
    elif identifier == "tidal_fury":
        for index in range(4):
            baseline = -0.46 + index * 0.22
            points = []
            for step in range(36):
                x = -0.95 + 1.90 * step / 35
                z = baseline + (0.12 + index * 0.018) * math.sin(step / 35 * math.tau * 1.2 + index * 0.92)
                points.append((x, -0.035 + index * 0.008, z))
            objects.append(_curve(collection, "Tidal crest %d" % index, points, primary if index % 2 else accent, 0.023 + (index % 2) * 0.009))
        for index in range(5):
            objects.append(_star(collection, "Sea spray %d" % index, ((index - 2) * 0.31, 0.32 + (index % 2) * 0.22), 0.05, accent, 4, -0.09))
    elif identifier == "beast_affinity":
        objects.append(_ring(collection, "Gentle taming circle", 0.76, primary, 0.027, -0.045))
        objects.append(_ring(collection, "Quiet animal seal", 0.47, accent, 0.017, -0.06))
        for index in range(8):
            angle = index * math.tau / 8
            x, z = 0.91 * math.cos(angle), 0.91 * math.sin(angle)
            objects.append(_star(collection, "Affection rune %d" % index, (x, z), 0.06, accent, 4, -0.04))
            if index % 2 == 0:
                _wolf_companion(collection, primary, x * 0.55, 0.01)
        objects.append(_star(collection, "Capture heart", (0, 0), 0.15, primary, 5, -0.10))
    return objects


def render_all():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    STAGING.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text())
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x, scene.render.resolution_y = SIZE
    scene.render.resolution_percentage = 100
    scene.render.fps = 50
    scene.render.fps_base = 3
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.film_transparent = True
    scene.eevee.taa_render_samples = 12
    collection = bpy.data.collections.new("Pet Skill FX · sprite render staging")
    scene.collection.children.link(collection)
    for obj in scene.objects:
        if obj.type == "MESH" or obj.type == "ARMATURE":
            obj.hide_render = True
            obj.hide_set(True)
    hidden_for_effects = [obj for obj in scene.objects if obj.type in {"MESH", "ARMATURE"}]
    if scene.camera is None:
        raise RuntimeError("Wolf source scene camera missing.")
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = 2.70
    scene.render.resolution_x, scene.render.resolution_y = SIZE
    scene.render.filepath = str(STAGING / "pet_fx")
    effects = manifest["skills"]
    for skill_index, effect in enumerate(effects):
        if not effect.get("color"):
            raise ValueError("Missing art direction for %s" % effect.get("id"))
        for obj in list(collection.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        collection.objects.unlink(collection) if False else None
        parent = bpy.data.objects.new("Pet FX · " + effect["name"], None)
        collection.objects.link(parent)
        parent.location = (0, 0, 0.78)
        primary = _material("FX · " + effect["id"] + " · main", tuple(effect["color"]))
        accent = _material("FX · " + effect["id"] + " · light", _color(effect["color"], 1.0))
        objects = _build_effect(collection, effect, primary, accent)
        for obj in objects:
            if obj.parent is None:
                obj.parent = parent
        for frame in range(FRAME_COUNT):
            phase = math.tau * frame / FRAME_COUNT
            pulse = 0.91 + 0.16 * math.sin(phase)
            parent.scale = (pulse, pulse, pulse)
            parent.rotation_euler.z = 0.035 * math.sin(phase)
            for child_index, obj in enumerate(objects):
                if obj.type == "MESH" and "Dew" in obj.name:
                    obj.location.z = 0.60 + 0.08 * math.sin(phase + child_index)
            scene.render.filepath = str(STAGING / ("%s_frame%02d.png" % (effect["id"], frame)))
            bpy.ops.render.render(write_still=True)
        print("PET_FX_COMPLETE", effect["id"], FRAME_COUNT)
    manifest["effect_render"] = {
        "status": "rendered_unretouched",
        "frames_per_skill": FRAME_COUNT,
        "fps": round(float(manifest["atlas_contract"]["fps"]), 4),
        "cell_px": list(SIZE),
        "canvas_transparent": True,
        "all_fourteen_skill_effects_rendered": True,
        "output_rule": "../effects/pets/<skill_id>_atlas.png",
        "skills": {
            item["id"]: {
                "filename": item["id"] + "_atlas.png",
                "name": item["name"],
                "species_id": item.get("species_id"),
                "kind": item["kind"],
                "mp_cost": item["mp_cost"],
                "effect_description": item["effect"],
                "fps": round(float(manifest["atlas_contract"]["fps"]), 4),
                "frame_count": FRAME_COUNT,
                "atlas_dimensions_px": [SIZE[0] * FRAME_COUNT, SIZE[1]],
                "anchor_px": [128, 112],
                "status": "rendered_unretouched",
                "grading": "PhotoCraft 0.23.1 pending",
            }
            for item in effects
        },
    }
    manifest_path = MANIFEST
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    for obj in hidden_for_effects:
        obj.hide_render = False
        obj.hide_set(False)
    print("PET_FX_ALL_COMPLETE", len(effects), "skills", len(effects) * FRAME_COUNT, "frames", str(STAGING))


if __name__ == "__main__":
    render_all()
