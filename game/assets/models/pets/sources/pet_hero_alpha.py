"""Render transparent, high-resolution pet hero stills from the 3D rigs."""
import os
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path("/Users/tianzuoxin/Desktop/sanguo/game/assets")
OUT = ROOT / "hd/pets/final/alpha"
ANGLE = 28


def setup(scene):
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 96
    scene.render.film_transparent = True
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 1600
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -0.20
    world = scene.world or bpy.data.worlds.new("Hero alpha world")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.05, 0.08, 0.12, 1)
    bg.inputs["Strength"].default_value = 0.22
    for obj in [o for o in scene.objects if o.type == "LIGHT"]:
        data = obj.data
        data.energy *= 1.35
        data.size = max(data.size, 2.4)
    cam = scene.camera
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.45
    target = Vector((0, 0, 0.86))
    cam.location = (2.6, -8.0, 3.55)
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()


def main():
    slug = os.environ.get("PET_SLUG", "wolf")
    scene = bpy.context.scene
    rig = next(o for o in scene.objects if o.type == "ARMATURE")
    if rig.animation_data:
        rig.animation_data.action = bpy.data.actions.get(slug + "_idle")
    rig.rotation_euler.z = 0.48
    scene.frame_set(1)
    setup(scene)
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / (slug + "_hero_alpha.png")
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    print("PET_HERO_ALPHA", slug, path)


if __name__ == "__main__":
    main()
