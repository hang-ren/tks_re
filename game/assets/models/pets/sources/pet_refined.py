"""Build high-detail presentation meshes from the pet species recipes.

The low-poly atlases remain the gameplay assets. This script creates sculptural
metaball versions of the same silhouettes for the approved beauty renders.
"""
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path("/Users/tianzuoxin/Desktop/sanguo/game/assets")
OUT = ROOT / "hd/pets/final"
TILE = (1500, 1500)


def material(name, color, roughness=0.56, metallic=0.0, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def metaball(name, elements, resolution=0.024):
    data = bpy.data.metaballs.new(name + " data")
    data.resolution = resolution
    data.render_resolution = resolution
    data.threshold = 0.62
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    for kind, center, radius, stiffness, scale in elements:
        elem = data.elements.new(type=kind)
        elem.co = center
        elem.radius = radius
        elem.stiffness = stiffness
        if kind == "ELLIPSOID":
            elem.size_x, elem.size_y, elem.size_z = scale
    return obj


def convert(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    result = bpy.context.object
    for polygon in result.data.polygons:
        polygon.use_smooth = True
    return result


def attach(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


def build_wolf():
    mat = material("Refined wolf fur", (0.34, 0.385, 0.39))
    dark = material("Refined wolf markings", (0.09, 0.115, 0.135), roughness=0.48)
    cream = material("Refined wolf ivory", (0.72, 0.66, 0.50), roughness=0.65)
    eye = material("Refined wolf jade eye", (0.22, 0.92, 0.70), roughness=0.22, emission=0.7)
    elements = [
        ("ELLIPSOID", (-0.10, 0, 1.00), 0.58, 2.0, (1.45, 0.74, 0.84)),
        ("ELLIPSOID", (-0.56, 0, 0.98), 0.40, 2.0, (1.05, 0.86, 1.02)),
        ("ELLIPSOID", (0.40, 0, 1.04), 0.36, 2.0, (1.12, 0.96, 1.18)),
        ("ELLIPSOID", (0.78, 0, 1.18), 0.25, 2.0, (1.28, 0.98, 1.05)),
        ("ELLIPSOID", (0.99, 0, 1.10), 0.16, 2.0, (1.55, 1.05, 0.75)),
        ("ELLIPSOID", (1.22, 0, 1.11), 0.085, 2.2, (1.0, 1.2, 0.9)),
        ("ELLIPSOID", (0.93, -0.22, 1.28), 0.045, 2.6, (1.1, 0.8, 0.8)),
        ("ELLIPSOID", (0.93, 0.22, 1.28), 0.045, 2.6, (1.1, 0.8, 0.8)),
        ("ELLIPSOID", (0.62, 0, 1.44), 0.16, 2.0, (0.65, 1.0, 1.45)),
    ]
    for x, side in ((0.44, -1), (0.46, 1), (-0.48, -1), (-0.50, 1)):
        for z, radius, scale in ((0.73, 0.14, (1.0, 1.0, 2.4)), (0.36, 0.11, (1.0, 0.95, 1.9)), (0.16, 0.16, (1.2, 1.0, 0.55))):
            elements.append(("ELLIPSOID", (x, side * 0.22, z), radius, 2.0, scale))
    for index in range(3):
        elements.append(("ELLIPSOID", (-0.74 - index * 0.20, 0, 1.06 + index * 0.16), 0.20 - index * 0.04, 1.9, (1.0, 0.7, 0.55)))
    body = convert(metaball("Refined wolf body", elements, 0.021))
    attach(body, mat)
    detail_elements = []
    for side in (-1, 1):
        detail_elements.append(("ELLIPSOID", (0.54, side * 0.22, 1.51), 0.115, 2.1, (0.65, 0.6, 1.5)))
        detail_elements.append(("ELLIPSOID", (1.02, side * 0.13, 1.08), 0.07, 2.5, (1.4, 0.85, 0.6)))
        detail_elements.append(("ELLIPSOID", (0.94, side * 0.24, 1.28), 0.048, 2.8, (1.0, 0.8, 0.8)))
    ears = convert(metaball("Refined wolf ears", detail_elements, 0.014))
    attach(ears, dark)
    eyes = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.056, location=(0.955, side * 0.235, 1.285))
        sphere = bpy.context.object
        sphere.name = "Refined wolf eye"
        sphere.data.materials.append(eye)
        eyes.append(sphere)
    muzzle = convert(metaball("Refined wolf muzzle", [
        ("ELLIPSOID", (1.13, 0, 1.105), 0.16, 2.2, (1.05, 0.72, 0.48)),
        ("ELLIPSOID", (1.34, 0, 1.095), 0.075, 2.4, (0.9, 0.95, 0.75)),
    ], 0.012))
    attach(muzzle, cream)
    for obj in [body, ears, muzzle] + eyes:
        obj["presentation_pass"] = True
    return body, ears, muzzle, eyes


def build_tiger():
    mat = material("Refined tiger coat", (0.83, 0.38, 0.13), roughness=0.5)
    belly = material("Refined tiger ivory", (0.96, 0.77, 0.46), roughness=0.62)
    stripe = material("Refined tiger ink", (0.07, 0.085, 0.095), roughness=0.42)
    eye = material("Refined tiger amber eye", (1.0, 0.73, 0.18), roughness=0.2, emission=0.8)
    elements = [
        ("ELLIPSOID", (-0.06, 0, 1.01), 0.56, 2.0, (1.5, 0.76, 0.86)),
        ("ELLIPSOID", (-0.56, 0, 0.98), 0.39, 2.0, (1.0, 0.84, 0.94)),
        ("ELLIPSOID", (0.47, 0, 1.04), 0.35, 2.0, (1.1, 1.0, 1.1)),
        ("ELLIPSOID", (0.84, 0, 1.17), 0.30, 2.0, (1.16, 1.05, 1.05)),
        ("ELLIPSOID", (1.06, 0, 1.11), 0.16, 2.2, (1.2, 1.2, 0.8)),
        ("ELLIPSOID", (1.26, 0, 1.07), 0.08, 2.3, (1.3, 1.15, 0.8)),
    ]
    for x, side in ((0.43, -1), (0.45, 1), (-0.48, -1), (-0.50, 1)):
        for z, radius, sx in ((0.73, 0.17, 1.2), (0.37, 0.13, 1.1), (0.16, 0.17, 1.25)):
            elements.append(("ELLIPSOID", (x, side * 0.25, z), radius, 2.0, (sx, 1.0, 1.8 if z > 0.3 else 0.55)))
    body = convert(metaball("Refined tiger body", elements, 0.021))
    attach(body, mat)
    stripes = []
    for index, x in enumerate((-0.58, -0.30, 0.0, 0.28, 0.54, 0.76)):
        for side in (-1, 1):
            sx = 0.045 if index % 2 else 0.068
            bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0, location=(x, side * 0.31, 1.14))
            stripe = bpy.context.object
            stripe.name = "Refined tiger stripe"
            stripe.scale = (sx, 0.026, 0.28 + 0.04 * (index % 3))
            stripe.rotation_euler.x = side * 0.13
            stripe.data.materials.append(stripe_mat := stripe_material())
            stripes.append(stripe)
    eyes = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.058, location=(1.085, side * 0.25, 1.27))
        eyes.append(bpy.context.object)
        eyes[-1].data.materials.append(eye)
    muzzle = convert(metaball("Refined tiger muzzle", [("ELLIPSOID", (1.16, 0, 1.08), 0.13, 2.2, (1.1, 0.85, 0.58))], 0.012))
    muzzle.data.materials.append(belly)
    return body, stripes, muzzle, eyes


def stripe_material():
    return material("Refined tiger stripe ink", (0.07, 0.085, 0.095), roughness=0.42)


def build_elephant():
    mat = material("Refined elephant hide", (0.34, 0.42, 0.46), roughness=0.68)
    pale = material("Refined elephant ivory", (0.78, 0.72, 0.55), roughness=0.55)
    eye = material("Refined elephant eye", (0.12, 0.12, 0.11), roughness=0.18, emission=0.2)
    elements = [
        ("ELLIPSOID", (-0.06, 0, 1.13), 0.70, 2.0, (1.35, 0.93, 1.18)),
        ("ELLIPSOID", (0.53, 0, 1.26), 0.53, 2.0, (0.94, 1.0, 1.15)),
        ("ELLIPSOID", (0.77, 0, 1.34), 0.30, 2.0, (1.0, 1.0, 1.0)),
        ("ELLIPSOID", (0.75, -0.48, 1.27), 0.32, 1.8, (0.16, 1.0, 1.0)),
        ("ELLIPSOID", (0.75, 0.48, 1.27), 0.32, 1.8, (0.16, 1.0, 1.0)),
        ("ELLIPSOID", (0.98, 0, 1.02), 0.15, 2.0, (0.9, 0.9, 1.8)),
        ("ELLIPSOID", (1.10, 0, 0.77), 0.115, 2.0, (0.85, 0.85, 1.2)),
        ("ELLIPSOID", (1.20, 0, 0.58), 0.09, 2.0, (0.9, 0.9, 0.8)),
    ]
    for x, side in ((-0.55, -0.36), (-0.55, 0.36), (0.44, -0.36), (0.44, 0.36)):
        for z, r, sz in ((0.34, 0.23, 1.3), (0.13, 0.20, 0.65)):
            elements.append(("ELLIPSOID", (x, side, z), r, 1.9, (1.0, 0.9, sz)))
    body = convert(metaball("Refined elephant body", elements, 0.024))
    attach(body, mat)
    tusk = convert(metaball("Refined elephant tusks", [
        ("ELLIPSOID", (0.98, -0.24, 1.12), 0.055, 2.1, (0.8, 0.7, 1.8)),
        ("ELLIPSOID", (0.98, 0.24, 1.12), 0.055, 2.1, (0.8, 0.7, 1.8)),
    ], 0.012))
    tusk.data.materials.append(pale)
    eyes = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.055, location=(0.93, side * 0.30, 1.42))
        eyes.append(bpy.context.object)
        eyes[-1].data.materials.append(eye)
    return body, tusk, eyes


def build_roc():
    mat = material("Refined roc feathers", (0.61, 0.22, 0.12), roughness=0.48)
    gold = material("Refined roc gold", (0.96, 0.61, 0.22), roughness=0.35, emission=0.15)
    pale = material("Refined roc crown", (0.96, 0.84, 0.47), roughness=0.4)
    beak = material("Refined roc beak", (0.30, 0.26, 0.22), roughness=0.3)
    eye = material("Refined roc eye", (0.96, 0.84, 0.20), roughness=0.16, emission=0.5)
    elements = [
        ("ELLIPSOID", (-0.12, 0, 0.96), 0.48, 2.0, (1.1, 0.75, 1.1)),
        ("ELLIPSOID", (0.34, 0, 1.24), 0.32, 2.0, (0.85, 0.8, 1.2)),
        ("ELLIPSOID", (0.62, 0, 1.52), 0.25, 2.0, (0.9, 0.8, 0.9)),
        ("ELLIPSOID", (0.84, 0, 1.47), 0.13, 2.2, (1.15, 0.85, 0.7)),
    ]
    for side in (-1, 1):
        elements += [
            ("ELLIPSOID", (-0.12, side * 0.45, 1.24), 0.18, 1.8, (1.6, 0.45, 0.7)),
            ("ELLIPSOID", (-0.55, side * 0.62, 1.30), 0.15, 1.8, (1.55, 0.32, 0.45)),
            ("ELLIPSOID", (-0.95, side * 0.42, 1.18), 0.14, 1.8, (1.7, 0.25, 0.4)),
            ("ELLIPSOID", (0.12, side * 0.18, 0.60), 0.10, 2.0, (0.8, 0.8, 1.6)),
        ]
    for index in range(4):
        elements.append(("ELLIPSOID", (-0.50 - index * 0.24, 0, 0.82 - index * 0.10), 0.16 - index * 0.02, 1.9, (1.4, 0.5, 0.5)))
    body = convert(metaball("Refined roc body", elements, 0.022))
    attach(body, mat)
    beak_obj = convert(metaball("Refined roc beak", [
        ("ELLIPSOID", (0.88, 0, 1.50), 0.12, 2.2, (1.7, 0.55, 0.45)),
        ("ELLIPSOID", (1.05, 0, 1.44), 0.05, 2.4, (0.8, 0.6, 1.4)),
    ], 0.010))
    beak_obj.data.materials.append(beak)
    crown = convert(metaball("Refined roc crown", [
        ("ELLIPSOID", (0.56, 0, 1.82), 0.10, 2.1, (0.65, 0.55, 1.7)),
        ("ELLIPSOID", (0.70, 0, 1.77), 0.075, 2.1, (0.65, 0.55, 1.2)),
    ], 0.010))
    crown.data.materials.append(pale)
    eyes = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.045, location=(0.71, side * 0.235, 1.61))
        eyes.append(bpy.context.object)
        eyes[-1].data.materials.append(eye)
    return body, beak_obj, crown, eyes


def build_spider():
    mat = material("Refined spider chitin", (0.13, 0.12, 0.20), roughness=0.35, metallic=0.25)
    violet = material("Refined spider violet", (0.28, 0.22, 0.36), roughness=0.45, metallic=0.12)
    acid = material("Refined spider acid", (0.62, 0.92, 0.27), roughness=0.25, emission=0.9)
    elements = [
        ("ELLIPSOID", (-0.35, 0, 0.75), 0.46, 2.0, (1.1, 0.98, 0.9)),
        ("ELLIPSOID", (0.25, 0, 0.65), 0.30, 2.0, (1.0, 1.0, 0.85)),
        ("ELLIPSOID", (0.53, 0, 0.72), 0.23, 2.0, (0.95, 1.0, 0.9)),
    ]
    for row in range(3):
        for side in (-1, 1):
            elements.append(("ELLIPSOID", (0.56 - row * 0.12, side * 0.24, 0.82 + row * 0.025), 0.026, 2.8, (1.0, 1.0, 1.0)))
    body = convert(metaball("Refined spider body", elements, 0.018))
    attach(body, mat)
    legs = []
    for index in range(8):
        side = -1 if index % 2 == 0 else 1
        row = index // 2
        x = 0.12 - row * 0.28
        for step, (scale, radius) in enumerate(((0.40, 0.065), (0.34, 0.042), (0.25, 0.026))):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=1.0, location=(x + (0.13 if step < 2 else 0.20) * side * 0.4, side * (0.42 + step * 0.11), 0.62 - step * 0.14))
            leg = bpy.context.object
            leg.scale = (scale, radius, radius)
            leg.rotation_euler.z = side * (0.45 + step * 0.3)
            leg.data.materials.append(violet if step == 1 else mat)
            legs.append(leg)
    eyes = []
    for row in range(3):
        for side in (-1, 1):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=0.025, location=(0.60 - row * 0.11, side * (0.17 + row * 0.03), 0.86 + row * 0.02))
            eyes.append(bpy.context.object)
            eyes[-1].data.materials.append(acid)
    fangs = convert(metaball("Refined spider fangs", [
        ("ELLIPSOID", (0.72, -0.12, 0.62), 0.04, 2.2, (0.7, 0.7, 1.7)),
        ("ELLIPSOID", (0.72, 0.12, 0.62), 0.04, 2.2, (0.7, 0.7, 1.7)),
    ], 0.010))
    fangs.data.materials.append(violet)
    return body, legs, fangs, eyes


def build_serpent():
    mat = material("Refined serpent scales", (0.16, 0.36, 0.29), roughness=0.4, metallic=0.15)
    bright = material("Refined serpent wing", (0.20, 0.72, 0.61), roughness=0.36, emission=0.2)
    gold = material("Refined serpent horn", (0.88, 0.68, 0.28), roughness=0.28, metallic=0.4)
    eye = material("Refined serpent eye", (0.95, 0.83, 0.25), roughness=0.16, emission=0.6)
    elements = []
    for index in range(12):
        x = -1.15 + index * 0.23
        z = 0.67 + 0.14 * math.sin(index / 11 * math.pi * 1.8)
        radius = 0.23 - min(index, 11 - index) * 0.008
        elements.append(("ELLIPSOID", (x, 0, z), radius, 2.1, (1.25, 0.92, 0.85)))
    elements.append(("ELLIPSOID", (1.24, 0, 0.92), 0.27, 2.0, (1.1, 0.95, 0.9)))
    elements.append(("ELLIPSOID", (1.50, 0, 0.88), 0.15, 2.1, (1.3, 0.8, 0.75)))
    body = convert(metaball("Refined serpent body", elements, 0.018))
    attach(body, mat)
    wings = []
    for side in (-1, 1):
        for index in range(3):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0, location=(0.20, side * (0.30 + index * 0.18), 1.18 + index * 0.18))
            wing = bpy.context.object
            wing.scale = (0.55 - index * 0.08, 0.04, 0.30)
            wing.rotation_euler.x = side * (0.35 + index * 0.12)
            wing.rotation_euler.z = side * 0.18
            wing.data.materials.append(bright)
            wings.append(wing)
    horns = convert(metaball("Refined serpent horns", [
        ("ELLIPSOID", (1.35, -0.12, 1.10), 0.035, 2.2, (0.7, 0.7, 1.8)),
        ("ELLIPSOID", (1.35, 0.12, 1.10), 0.035, 2.2, (0.7, 0.7, 1.8)),
    ], 0.009))
    horns.data.materials.append(gold)
    eyes = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.035, location=(1.32, side * 0.15, 0.97))
        eyes.append(bpy.context.object)
        eyes[-1].data.materials.append(eye)
    return body, wings, horns, eyes


def build_dragon():
    mat = material("Refined dragon gold", (0.72, 0.43, 0.16), roughness=0.32, metallic=0.55)
    pale = material("Refined dragon crest", (0.94, 0.79, 0.43), roughness=0.34, metallic=0.25)
    eye = material("Refined dragon eye", (1.0, 0.74, 0.18), roughness=0.15, emission=0.8)
    elements = []
    for index in range(14):
        x = -1.20 + index * 0.185
        z = 0.85 + 0.14 * math.sin(index * 0.62)
        radius = 0.20 - min(index, 13 - index) * 0.005
        elements.append(("ELLIPSOID", (x, 0, z), radius, 2.1, (1.3, 0.88, 0.85)))
    elements += [
        ("ELLIPSOID", (1.22, 0, 0.97), 0.30, 2.0, (1.2, 0.85, 0.9)),
        ("ELLIPSOID", (1.48, 0, 0.90), 0.17, 2.0, (1.3, 0.85, 0.7)),
    ]
    for side in (-1, 1):
        for leg, (x, z) in enumerate(((0.60, 0.40), (-0.62, 0.40))):
            elements.append(("ELLIPSOID", (x, side * 0.24, z), 0.10, 2.0, (0.9, 0.9, 1.9)))
    body = convert(metaball("Refined dragon body", elements, 0.018))
    attach(body, mat)
    crest = []
    for index in range(12):
        x = -1.03 + index * 0.19
        z = 1.09 + 0.12 * math.sin(index * 0.62)
        bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.06, radius2=0.0, depth=0.22, location=(x, 0, z + 0.20))
        spike = bpy.context.object
        spike.rotation_euler.y = -0.25
        spike.data.materials.append(pale)
        crest.append(spike)
    horns = convert(metaball("Refined dragon antlers", [
        ("ELLIPSOID", (1.18, -0.18, 1.33), 0.035, 2.2, (0.7, 0.6, 2.0)),
        ("ELLIPSOID", (1.18, 0.18, 1.33), 0.035, 2.2, (0.7, 0.6, 2.0)),
        ("ELLIPSOID", (1.08, -0.24, 1.53), 0.028, 2.2, (0.7, 0.6, 1.2)),
        ("ELLIPSOID", (1.08, 0.24, 1.53), 0.028, 2.2, (0.7, 0.6, 1.2)),
    ], 0.009))
    horns.data.materials.append(pale)
    eyes = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.045, location=(1.36, side * 0.20, 1.04))
        eyes.append(bpy.context.object)
        eyes[-1].data.materials.append(eye)
    return body, crest, horns, eyes


def build_kun():
    mat = material("Refined kun hide", (0.15, 0.33, 0.47), roughness=0.55)
    pale = material("Refined kun belly", (0.59, 0.77, 0.75), roughness=0.6)
    fin = material("Refined kun fins", (0.19, 0.60, 0.73), roughness=0.4, emission=0.12)
    eye = material("Refined kun eye", (0.94, 0.83, 0.53), roughness=0.18, emission=0.5)
    elements = [
        ("ELLIPSOID", (-0.15, 0, 0.83), 0.70, 2.1, (1.7, 0.66, 0.85)),
        ("ELLIPSOID", (0.85, 0, 0.86), 0.44, 2.0, (1.1, 0.82, 0.77)),
        ("ELLIPSOID", (1.28, 0, 0.83), 0.30, 2.1, (1.3, 0.75, 0.58)),
    ]
    for side in (-1, 1):
        elements += [
            ("ELLIPSOID", (-0.15, side * 0.38, 0.64), 0.28, 1.8, (1.5, 0.30, 0.58)),
            ("ELLIPSOID", (0.10, side * 0.48, 1.03), 0.26, 1.8, (1.65, 0.25, 0.42)),
        ]
    body = convert(metaball("Refined kun body", elements, 0.022))
    attach(body, mat)
    tail = convert(metaball("Refined kun tail", [
        ("ELLIPSOID", (-1.13, 0, 0.88), 0.20, 2.0, (0.8, 0.75, 0.9)),
        ("ELLIPSOID", (-1.55, -0.20, 1.07), 0.09, 2.0, (0.9, 0.5, 1.5)),
        ("ELLIPSOID", (-1.55, 0.20, 1.07), 0.09, 2.0, (0.9, 0.5, 1.5)),
    ], 0.014))
    tail.data.materials.append(fin)
    eyes = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.042, location=(1.24, side * 0.23, 0.96))
        eyes.append(bpy.context.object)
        eyes[-1].data.materials.append(eye)
    return body, tail, eyes


def build_qilin():
    mat = material("Refined qilin coat", (0.34, 0.50, 0.40), roughness=0.55)
    pale = material("Refined qilin gold", (0.86, 0.75, 0.48), roughness=0.35, metallic=0.2)
    horn = material("Refined qilin antler", (0.94, 0.84, 0.61), roughness=0.25, metallic=0.3)
    eye = material("Refined qilin eye", (0.86, 0.94, 0.58), roughness=0.16, emission=0.5)
    elements = [
        ("ELLIPSOID", (-0.04, 0, 1.04), 0.58, 2.0, (1.5, 0.8, 0.86)),
        ("ELLIPSOID", (-0.55, 0, 1.04), 0.40, 2.0, (0.92, 0.82, 0.9)),
        ("ELLIPSOID", (0.42, 0, 1.10), 0.34, 2.0, (1.0, 1.0, 1.1)),
        ("ELLIPSOID", (0.83, 0, 1.25), 0.27, 2.0, (1.0, 0.95, 1.0)),
        ("ELLIPSOID", (1.04, 0, 1.16), 0.16, 2.2, (1.15, 1.0, 0.8)),
    ]
    for x, side in ((0.48, -1), (0.50, 1), (-0.54, -1), (-0.56, 1)):
        for z, r in ((0.78, 0.16), (0.37, 0.12), (0.15, 0.16)):
            elements.append(("ELLIPSOID", (x, side * 0.27, z), r, 2.0, (1.0, 0.9, 1.8 if z > 0.3 else 0.55)))
    body = convert(metaball("Refined qilin body", elements, 0.021))
    attach(body, mat)
    mane = []
    for index in range(7):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0, location=(0.40 - index * 0.10, 0, 1.57 + index * 0.045))
        tuft = bpy.context.object
        tuft.scale = (0.12, 0.20, 0.15)
        tuft.rotation_euler.y = -0.35
        tuft.data.materials.append(pale)
        mane.append(tuft)
    horns = convert(metaball("Refined qilin antlers", [
        ("ELLIPSOID", (0.90, -0.12, 1.54), 0.04, 2.2, (0.7, 0.6, 2.1)),
        ("ELLIPSOID", (0.90, 0.12, 1.54), 0.04, 2.2, (0.7, 0.6, 2.1)),
        ("ELLIPSOID", (1.02, -0.18, 1.77), 0.03, 2.2, (0.7, 0.6, 1.15)),
        ("ELLIPSOID", (1.02, 0.18, 1.77), 0.03, 2.2, (0.7, 0.6, 1.15)),
    ], 0.009))
    horns.data.materials.append(horn)
    eyes = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.042, location=(0.98, side * 0.23, 1.30))
        eyes.append(bpy.context.object)
        eyes[-1].data.materials.append(eye)
    return body, mane, horns, eyes


PIPELINE = {
    "wolf": build_wolf,
    "tiger": build_tiger,
    "elephant": build_elephant,
    "roc": build_roc,
    "poison_spider": build_spider,
    "winged_serpent": build_serpent,
    "five_claw_dragon": build_dragon,
    "great_kun": build_kun,
    "qilin": build_qilin,
}


def scene_setup(scene):
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 128
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = TILE
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -0.15
    world = scene.world or bpy.data.worlds.new("Refined world")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.04, 0.065, 0.09, 1)
    bg.inputs["Strength"].default_value = 0.3


def camera(scene):
    cam = scene.camera
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.6
    target = Vector((0.0, 0.0, 0.92))
    cam.location = target + Vector((2.5, -8.2, 3.0))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()


def lights(scene):
    for obj in [o for o in scene.objects if o.type == "LIGHT"]:
        data = obj.data
        data.energy *= 1.2
        data.size = max(data.size, 2.2)


def main():
    slug = os.environ.get("PET_SLUG", "wolf")
    if slug not in PIPELINE:
        raise RuntimeError("No refined recipe for " + slug)
    scene = bpy.context.scene
    for obj in list(scene.objects):
        if obj.type in {"MESH", "ARMATURE"}:
            obj.hide_render = True
            obj.hide_set(True)
    parts = PIPELINE[slug]()
    scene_setup(scene)
    camera(scene)
    lights(scene)
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / (slug + "_final.png")
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    print("PET_REFINED", slug, path, "parts", len(parts))


if __name__ == "__main__":
    main()
