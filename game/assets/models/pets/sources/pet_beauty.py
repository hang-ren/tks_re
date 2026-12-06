"""High-detail beauty render from a delivered pet source scene.

The original low-poly rig stays the game source. This script builds a temporary
presentation mesh: posed, subdivided, surface-continued, then rendered with the
studio look. It never overwrites the gameplay model or manifest.
"""
import math
import os
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path("/Users/tianzuoxin/Desktop/sanguo/game/assets")
OUT = ROOT / "hd/pets/final"
SIZE = (1500, 1500)


def setup(scene):
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 96
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = SIZE
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -0.12
    world = scene.world or bpy.data.worlds.new("Pet beauty world")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.06, 0.09, 0.12, 1)
    bg.inputs["Strength"].default_value = 0.28


def camera(scene):
    cam = scene.camera
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.15
    target = Vector((0, 0, 0.90))
    cam.location = target + Vector((2.35, -7.6, 2.75))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()


def lights(scene):
    for obj in [o for o in scene.objects if o.type == "LIGHT"]:
        obj.data.energy *= 1.22
        obj.data.size = max(obj.data.size, 2.1)


def bake_pose(source, rig, scene):
    obj = source.copy()
    obj.data = source.data.copy()
    obj.name = "BEAUTY_posed"
    scene.collection.objects.link(obj)
    obj.matrix_world = source.matrix_world.copy()
    for modifier in obj.modifiers:
        if modifier.type == "ARMATURE":
            modifier.object = rig
    scene.frame_set(1)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    for modifier in list(obj.modifiers):
        if modifier.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=modifier.name)
    obj.parent = None
    return obj


def polish_materials(obj):
    for mat in obj.data.materials:
        if not mat or not mat.use_nodes:
            continue
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            roughness = bsdf.inputs["Roughness"].default_value
            bsdf.inputs["Roughness"].default_value = max(0.34, min(0.78, roughness))


def build_beauty(scene, source, rig, slug):
    base = bake_pose(source, rig, scene)
    for obj in scene.objects:
        obj.select_set(obj is base)
    bpy.context.view_layer.objects.active = base
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.material_slot_remove_unused()
    bpy.ops.mesh.separate(type="MATERIAL")
    parts = [o for o in scene.objects if o.name.startswith("BEAUTY_posed")]
    body = []
    for part in parts:
        part.name = "BEAUTY_part"
        mat_name = part.data.materials[0].name.lower() if part.data.materials else ""
        hard = any(token in mat_name for token in ("eye", "claw", "teeth", "fang", "horn", "metal", "enamel"))
        if not hard:
            remesh = part.modifiers.new("BEAUTY surface continuation", "REMESH")
            remesh.mode = "VOXEL"
            remesh.voxel_size = 0.017
            remesh.use_smooth_shade = True
            remesh.use_remove_disconnected = False
            bpy.context.view_layer.objects.active = part
            part.select_set(True)
            bpy.ops.object.modifier_apply(modifier=remesh.name)
            smooth = part.modifiers.new("BEAUTY organic smoothing", "SMOOTH")
            smooth.factor = 0.5
            smooth.iterations = 4
            bpy.ops.object.modifier_apply(modifier=smooth.name)
        for polygon in part.data.polygons:
            polygon.use_smooth = True
        body.append(part)
    for obj in body:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = body[0]
    bpy.ops.object.join()
    beauty = bpy.context.object
    beauty.name = "BEAUTY_mesh"
    beauty.data.name = "BEAUTY_mesh_data"
    polish_materials(beauty)
    bpy.ops.object.shade_smooth()
    return beauty


def main():
    slug = os.environ.get("PET_SLUG", "wolf")
    scene = bpy.context.scene
    rig = next(o for o in scene.objects if o.type == "ARMATURE")
    source = next(o for o in scene.objects if o.type == "MESH")
    if rig.animation_data:
        rig.animation_data.action = bpy.data.actions.get(slug + "_idle")
    rig.rotation_euler.z = 0.42
    scene.frame_set(1)
    setup(scene)
    camera(scene)
    lights(scene)
    beauty = build_beauty(scene, source, rig, slug)
    source.hide_render = True
    source.hide_set(True)
    for obj in scene.objects:
        if obj.type == "MESH" and obj is not beauty:
            obj.hide_render = True
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / (slug + "_beauty.png")
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    print("PET_BEAUTY", slug, path, "faces", len(beauty.data.polygons))


if __name__ == "__main__":
    main()
