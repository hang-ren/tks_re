import json
import math
import os
from array import array
from pathlib import Path
import tempfile

import bpy
import bmesh
from mathutils import Matrix, Quaternion, Vector


ROOT = Path("/Users/tianzuoxin/Desktop/sanguo/game/assets")
SOURCE = ROOT / "models/pets/sources"
EXPORT = ROOT / "models/pets/export"
SPRITES = ROOT / "hd/pets"
EFFECTS = ROOT / "effects/pets"
FRAME_STAGING = Path(tempfile.gettempdir()) / "sanguo_pet_wolf_frames"
TILE = (256, 224)
FPS = 50 / 3
CAMERA_TARGET = Vector((0.0, 0.0, 0.78))
DIRECTIONS = [
    ("d1", 90), ("d2", 45), ("d3", 0), ("d4", -45),
    ("d5", -90), ("d6", -135), ("d7", 180), ("d8", 135),
]
ANIMATIONS = {
    "idle": 8,
    "move": 8,
    "attack": 10,
    "hit": 4,
    "death": 12,
}
SKILLS = [
    {"id": "claw_rend", "name": "裂爪", "kind": "universal", "mp_cost": 20, "effect": "单体 120% 攻击伤害", "color": [0.56, 0.92, 0.83], "fx": "three sweeping mint claw crescents"},
    {"id": "dread_roar", "name": "震慑咆哮", "kind": "universal", "mp_cost": 25, "effect": "攻击降低 20%／3 回合", "color": [0.47, 0.75, 0.96], "fx": "expanding cyan pressure rings"},
    {"id": "tough_hide", "name": "皮糙肉厚", "kind": "universal", "mp_cost": 0, "effect": "被动：最大生命 +10%、防御 +3", "color": [0.97, 0.72, 0.38], "fx": "warm protective amber shield"},
    {"id": "spirit_leap", "name": "灵性跃动", "kind": "universal", "mp_cost": 0, "effect": "被动：移动 +1、速度 +5", "color": [0.61, 0.94, 0.54], "fx": "emerald upward motion trails"},
    {"id": "pack_hunt", "name": "成群结队", "kind": "exclusive", "species_id": 140, "mp_cost": 60, "effect": "攻击后 15% 连击；连击伤害系数 70%，可连锁", "color": [0.53, 0.79, 1.0], "fx": "two spectral wolf companions"},
    {"id": "tiger_pounce", "name": "饿虎扑食", "kind": "exclusive", "species_id": 129, "mp_cost": 40, "effect": "单体攻击；本次攻击目标防御 -30%，必中碎甲 2 回合", "color": [1.0, 0.52, 0.19], "fx": "sweeping tiger-gold pounce arc"},
    {"id": "last_stand", "name": "殊死一战", "kind": "exclusive", "species_id": 135, "mp_cost": 60, "effect": "进入殊死战；伤害与防御 +20%，最多 5 轮", "color": [0.86, 0.53, 0.30], "fx": "heavy terracotta earth ring"},
    {"id": "gale_spiral", "name": "疾风回旋", "kind": "exclusive", "species_id": 136, "mp_cost": 35, "effect": "100% 单体伤害后立即再移动", "color": [0.48, 0.91, 0.91], "fx": "coiling turquoise wind ribbons"},
    {"id": "dew_blessing", "name": "天水朝露", "kind": "exclusive", "species_id": 138, "mp_cost": 120, "effect": "随机恢复 1–3 名友军 30% HP，并附加 3 回合回血（每回合 10%）", "color": [0.52, 0.81, 1.0], "fx": "falling blue water droplets and a healing halo"},
    {"id": "silken_web", "name": "天罗地网", "kind": "exclusive", "species_id": 137, "mp_cost": 50, "effect": "目标格半径 3 格；敌人受 80% 伤害及中毒、羁绊各 3 回合", "color": [0.78, 0.72, 0.92], "fx": "violet radial silk web"},
    {"id": "dragon_advance", "name": "横行天下", "kind": "exclusive", "species_id": 134, "mp_cost": 120, "effect": "全场敌人防御 -10%／3 回合；各有 10% 概率混乱 2 回合", "color": [1.0, 0.80, 0.31], "fx": "radiating golden dragon-emblem sigil"},
    {"id": "great_wings", "name": "大鹏展翅", "kind": "exclusive", "species_id": 132, "mp_cost": 120, "effect": "射程 10 格，两段 150% 单体伤害；各消耗 60 MP", "color": [1.0, 0.70, 0.30], "fx": "two broad gold wing-feather fans"},
    {"id": "tidal_fury", "name": "怒海狂澜", "kind": "exclusive", "species_id": 133, "mp_cost": 150, "effect": "全体敌人受一次普攻并损失 10% 当前 MP", "color": [0.29, 0.70, 1.0], "fx": "surging blue tidal curls"},
    {"id": "beast_affinity", "name": "万兽亲和", "kind": "capture", "mp_cost": 0, "effect": "单体命中后不伤害，按目标当前生命比例进行捕获判定；捕获成功视为击败", "color": [0.96, 0.84, 0.48], "fx": "restrained amber taming runes"},
]


def _ensure_dirs():
    for folder in (SOURCE, EXPORT, SPRITES, EFFECTS):
        folder.mkdir(parents=True, exist_ok=True)


def _clear_scene(scene):
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for collection in list(scene.collection.children):
        scene.collection.children.unlink(collection)


def _material(name, color, metallic=0.0, roughness=0.72, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    principled = mat.node_tree.nodes.get("Principled BSDF")
    principled.inputs["Base Color"].default_value = (*color, 1)
    principled.inputs["Metallic"].default_value = metallic
    principled.inputs["Roughness"].default_value = roughness
    if emission:
        principled.inputs["Emission Color"].default_value = (*color, 1)
        principled.inputs["Emission Strength"].default_value = emission
    return mat


def _fur_texture():
    width, height = 512, 512
    image = bpy.data.images.new("Hand-painted slate-and-stone wolf coat", width=width, height=height, alpha=True)
    pixels = array("f")
    for y in range(height):
        z = y / (height - 1) * 2.25
        for x in range(width):
            u = x / (width - 1)
            grain = (math.sin(x * 12.9898 + y * 78.233) * 43758.5453) % 1.0
            wash = math.sin(u * 23 + z * 11) * 0.024 + math.sin(u * 57 - z * 27) * 0.012 + (grain - 0.5) * 0.035
            back = max(0.0, min(1.0, (z - 0.93) * 2.6)) * max(0.0, min(1.0, (0.94 - u) * 16, (u - 0.03) * 16))
            cream = max(0.0, min(1.0, (0.65 - u) * 9)) * max(0.0, min(1.0, (1.08 - z) * 2.5))
            r = 0.39 + wash - back * 0.20 + cream * 0.13
            g = 0.43 + wash - back * 0.19 + cream * 0.11
            b = 0.44 + wash - back * 0.16 + cream * 0.075
            pixels.extend((max(0, r), max(0, g), max(0, b), 1.0))
    image.pixels.foreach_set(pixels)
    path = SOURCE / "wolf_fur.png"
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    tex = bpy.data.textures.new("Wolf coat painterly variation", type="IMAGE")
    tex.image = image
    mat = _material("01 · Smoked basalt / hand-painted wolf coat", (0.42, 0.45, 0.46))
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    tex_node = nodes.new("ShaderNodeTexImage")
    tex_node.image = image
    tex_node.interpolation = "Linear"
    uv = nodes.new("ShaderNodeTexCoord")
    links.new(uv.outputs["UV"], tex_node.inputs["Vector"])
    links.new(tex_node.outputs["Color"], nodes.get("Principled BSDF").inputs["Base Color"])
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 31
    noise.inputs["Detail"].default_value = 2
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.105
    bump.inputs["Distance"].default_value = 0.035
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], nodes.get("Principled BSDF").inputs["Normal"])
    return mat


def _ellipsoid(center, scale, bone, material, segments=2, rotation=None):
    mesh = bpy.data.meshes.new("wolf_part")
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=segments, radius=1.0)
    transform = Matrix.Diagonal(Vector((*scale, 1.0)))
    if rotation is not None:
        if isinstance(rotation, Quaternion):
            orient = rotation.to_matrix().to_4x4()
        else:
            orient = Matrix.Rotation(rotation, 4, "Y")
        transform = orient @ transform
    transform.translation = Vector(center)
    bm.transform(transform)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material)
    return {"mesh": mesh, "bone": bone, "name": "fur_part"}


def _triangle_prism(center, width, height, depth, bone, material, tip_direction=1):
    x, y, z = center
    outline = [
        (x - width * 0.5, z - height * 0.5),
        (x + width * 0.5, z - height * 0.5),
        (x + tip_direction * width * 0.15, z + height * 0.5),
    ]
    verts = [(px, y + dy, pz) for dy in (-depth * 0.5, depth * 0.5) for px, pz in outline]
    faces = [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    mesh = bpy.data.meshes.new("wolf_ear")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(material)
    mesh.update()
    return {"mesh": mesh, "bone": bone, "name": "pointed_ear"}


def _make_armature(collection, extra_bones=()):
    arm_data = bpy.data.armatures.new("Lupus · low-poly skeletal rig")
    armature = bpy.data.objects.new("Wolf_RIG · export", arm_data)
    collection.objects.link(armature)
    bpy.context.view_layer.objects.active = armature
    armature.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    specs = {
        "root": ((0, 0, 0.05), (0, 0, 0.34), None),
        "torso": ((-0.58, 0, 0.96), (0.56, 0, 1.02), "root"),
        "neck": ((0.39, 0, 1.02), (0.72, 0, 1.09), "torso"),
        "head": ((0.70, 0, 1.08), (0.98, 0, 1.10), "neck"),
        "tail_1": ((-0.57, 0, 1.00), (-0.87, 0, 1.12), "torso"),
        "tail_2": ((-0.87, 0, 1.12), (-1.11, 0, 1.32), "tail_1"),
        "tail_3": ((-1.11, 0, 1.32), (-1.28, 0, 1.53), "tail_2"),
        "front_near": ((0.42, -0.22, 0.91), (0.47, -0.22, 0.28), "torso"),
        "front_far": ((0.42, 0.22, 0.91), (0.46, 0.22, 0.28), "torso"),
        "rear_near": ((-0.48, -0.22, 0.87), (-0.54, -0.22, 0.28), "torso"),
        "rear_far": ((-0.48, 0.22, 0.87), (-0.51, 0.22, 0.28), "torso"),
        "wing_near": ((0.18, -0.18, 1.16), (0.18, -0.58, 1.48), "torso"),
        "wing_far": ((0.18, 0.18, 1.16), (0.18, 0.58, 1.48), "torso"),
    }
    for index in range(8):
        side = -1 if index % 2 == 0 else 1
        row = index // 2
        x = -0.4 + row * 0.27
        specs["limb_%d" % index] = (
            (x, side * 0.18, 0.80),
            (x + (-0.30 if side < 0 else 0.30), side * 0.52, 0.40),
            "torso",
        )
    specs.update(extra_bones)
    bones = {}
    for name, (head, tail, parent) in specs.items():
        bone = arm_data.edit_bones.new(name)
        bone.head = head
        bone.tail = tail
        bone.use_deform = name != "root"
        if parent:
            bone.parent = bones[parent]
            bone.use_connect = False
        bones[name] = bone
    bpy.ops.object.mode_set(mode="OBJECT")
    return armature


def _mesh_from_parts(parts, armature, collection, painted_mat):
    vertices, faces, uvs, groups, material_indices, materials = [], [], [], [], [], []
    for part in parts:
        start = len(vertices)
        mesh = part["mesh"]
        material = mesh.materials[0]
        if material not in materials:
            materials.append(material)
        material_index = materials.index(material)
        for vertex in mesh.vertices:
            x, y, z = vertex.co
            vertices.append((x, y, z))
            uvs.append((max(0.005, min(0.995, (x + 1.6) / 3.2)), max(0.005, min(0.995, z / 2.25))))
            groups.append(part["bone"])
        for poly in mesh.polygons:
            faces.append(tuple(start + i for i in poly.vertices))
            material_indices.append(material_index)
        bpy.data.meshes.remove(mesh)
    mesh = bpy.data.meshes.new("Wolf · triangulated low-poly mesh")
    mesh.from_pydata(vertices, [], faces)
    for material in materials:
        mesh.materials.append(material)
    for index, polygon in enumerate(mesh.polygons):
        polygon.material_index = material_indices[index]
        polygon.use_smooth = False
    uv_layer = mesh.uv_layers.new(name="Fur atlas · world-projected")
    for polygon in mesh.polygons:
        for loop_index in polygon.loop_indices:
            uv_layer.data[loop_index].uv = uvs[mesh.loops[loop_index].vertex_index]
    obj = bpy.data.objects.new("Wolf · skinned low-poly animal", mesh)
    collection.objects.link(obj)
    for bone in armature.data.bones:
        obj.vertex_groups.new(name=bone.name)
    for index, bone in enumerate(groups):
        obj.vertex_groups[bone].add([index], 1.0, "REPLACE")
    mod = obj.modifiers.new("Lupus skeletal deformation", "ARMATURE")
    mod.object = armature
    obj.parent = armature
    obj.matrix_parent_inverse = armature.matrix_world.inverted()
    return obj


def _pose_animation(armature, species_slug="wolf"):
    animation_data = armature.animation_data_create()
    poses = {
        "idle": {"torso": (0, 0.035, 0.0), "neck": (0, 0, 0.025), "tail_1": (0.0, -0.035, 0), "tail_2": (0.0, 0.035, 0), "tail_3": (0.0, 0.03, 0)},
        "move": {"torso": (0, 0.07, 0.0), "neck": (0, -0.025, 0.0), "tail_1": (0, -0.16, 0), "tail_2": (0, 0.12, 0), "tail_3": (0, -0.11, 0),
                "front_near": (0, -0.22, 0), "front_far": (0, 0.22, 0), "rear_near": (0, 0.19, 0), "rear_far": (0, -0.19, 0)},
        "attack": {"torso": (0, 0.055, 0.11), "neck": (0, -0.14, 0), "head": (0, -0.20, 0), "tail_1": (0, 0.10, 0), "tail_2": (0, 0.05, 0), "tail_3": (0, -0.12, 0)},
        "hit": {"torso": (0, 0.015, -0.12), "neck": (0, 0.14, 0), "head": (0, 0.14, 0), "tail_1": (0, -0.10, 0), "tail_2": (0, -0.08, 0), "tail_3": (0, 0.04, 0)},
        "death": {"torso": (0, 0, -0.43), "neck": (0, 0.18, 0), "head": (0, 0.28, 0), "tail_1": (0, 0.17, 0), "tail_2": (0, 0.12, 0), "tail_3": (0, 0.10, 0)},
    }
    names = [bone.name for bone in armature.data.bones]
    for limb_index in range(8):
        sign = -1 if limb_index % 2 == 0 else 1
        poses["move"]["limb_%d" % limb_index] = (0.0, 0.24 * sign, 0.0)
        poses["attack"]["limb_%d" % limb_index] = (0.03, -0.12 * sign, 0.0)
    poses["move"]["wing_near"] = (0, 0.14, 0)
    poses["move"]["wing_far"] = (0, -0.14, 0)
    poses["attack"]["wing_near"] = (0, 0.30, 0)
    poses["attack"]["wing_far"] = (0, -0.30, 0)
    for action_name, count in ANIMATIONS.items():
        action = bpy.data.actions.new(f"{species_slug}_{action_name}")
        animation_data.action = action
        for frame in range(count):
            phase = frame / count * 2 * math.pi
            ease = math.sin(phase)
            for name in names:
                bone = armature.pose.bones[name]
                bone.rotation_mode = "XYZ"
                values = poses[action_name].get(name, (0.0, 0.0, 0.0))
                for axis in range(3):
                    amplitude = values[axis]
                    bone.rotation_euler[axis] = amplitude * ease
                    bone.keyframe_insert(data_path="rotation_euler", index=axis, frame=frame + 1, group=name)
                bob = 0.045 * (0.5 + 0.5 * math.sin(phase * 2)) if action_name == "move" and name == "root" else 0.0
                if name == "root":
                    bone.location = (0, 0, bob)
                    bone.keyframe_insert(data_path="location", frame=frame + 1, group=name)
            if action_name == "death":
                t = frame / max(count - 1, 1)
                armature.pose.bones["root"].location.z = -0.48 * t
                armature.pose.bones["root"].keyframe_insert(data_path="location", frame=frame + 1, group="root")
        action.use_fake_user = True
        animation_data.action = None
    animation_data.action = bpy.data.actions.get(species_slug + "_idle")
    armature.data.display_type = "STICK"


def _camera(scene):
    camera_data = bpy.data.cameras.new("Orthographic sprite camera")
    camera = bpy.data.objects.new("Orthographic sprite camera", camera_data)
    scene.collection.objects.link(camera)
    _aim_camera(camera, 0.0)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 2.7
    camera.data.lens = 55
    scene.camera = camera
    return camera


def _aim_camera(camera, offset_x):
    target = CAMERA_TARGET + Vector((offset_x, 0, 0))
    camera.location = (offset_x, -9, 4.95)
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()


def _lighting(scene):
    world = bpy.data.worlds.new("Clear alpha · studio") if not scene.world else scene.world
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes.get("Background").inputs["Color"].default_value = (0.22, 0.28, 0.34, 1)
    world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.34
    for name, location, energy, size, color in [
        ("Warm key", (1.4, -4.0, 7.0), 850, 4.0, (1.0, 0.82, 0.65)),
        ("Cool rim", (-3.0, 1.8, 4.2), 1050, 3.3, (0.40, 0.70, 1.0)),
        ("Soft fill", (4.3, -1.5, 2.6), 460, 4.0, (1.0, 0.70, 0.40)),
    ]:
        light_data = bpy.data.lights.new(name, "AREA")
        light_data.energy = energy
        light_data.shape = "DISK"
        light_data.size = size
        light_data.color = color
        light = bpy.data.objects.new(name, light_data)
        scene.collection.objects.link(light)
        light.location = location
        light.rotation_euler = (-Vector(location)).to_track_quat("-Z", "Y").to_euler()


def _render_settings(scene, size, samples):
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = samples
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.render.fps = 50
    scene.render.fps_base = 3
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "AgX"
    scene.render.resolution_percentage = 100
    scene.render.image_settings.color_depth = "8"


def _cam_yaw(armature, yaw):
    armature.rotation_euler.z = math.radians(yaw)


def _render_wolf(scene, armature, preview):
    _render_settings(scene, TILE, 12)
    scene.render.film_transparent = True
    if scene.camera is None:
        _camera(scene)
    _aim_camera(scene.camera, 0.0)
    if not any(obj.type == "LIGHT" for obj in scene.objects):
        _lighting(scene)
    original_yaw = armature.rotation_euler.z
    scene.frame_set(1)
    scene.camera.data.ortho_scale = 2.95
    scene.render.resolution_x = 720
    scene.render.resolution_y = 600
    scene.render.filepath = str(preview)
    _cam_yaw(armature, 24)
    bpy.ops.render.render(write_still=True)
    _cam_yaw(armature, original_yaw)
    scene.camera.data.ortho_scale = 3.5
    FRAME_STAGING.mkdir(parents=True, exist_ok=True)
    for animation, count in ANIMATIONS.items():
        armature.animation_data.action = bpy.data.actions.get(f"wolf_{animation}")
        for direction, yaw in DIRECTIONS:
            _cam_yaw(armature, yaw)
            armature.location.x = 0.0
            for frame in range(count):
                scene.frame_set(frame + 1)
                scene.render.filepath = str(FRAME_STAGING / f"wolf_{animation}_{direction}_frame{frame:02d}.png")
                scene.render.resolution_x, scene.render.resolution_y = TILE
                bpy.ops.render.render(write_still=True)
    armature.location.x = 0.0
    armature.rotation_euler.z = original_yaw
    armature.animation_data.action = bpy.data.actions.get("wolf_idle")
    bpy.context.view_layer.update()
    scene.frame_set(1)
    scene.render.resolution_x, scene.render.resolution_y = 720, 600
    scene.camera.data.ortho_scale = 2.95
    _aim_camera(scene.camera, 0.0)
    scene.render.filepath = str(preview)
    bpy.ops.render.render(write_still=True)
    _cam_yaw(armature, original_yaw)
    scene.frame_set(1)
def build_wolf():
    _ensure_dirs()
    scene = bpy.context.scene
    scene.name = "Pet Wolf · orthographic sprite pipeline"
    _clear_scene(scene)
    collection = bpy.data.collections.new("WOLF · game-ready source")
    scene.collection.children.link(collection)
    painted_mat = _fur_texture()
    dark = _material("02 · Obsidian paws, ears and claws", (0.105, 0.13, 0.145), roughness=0.48)
    cream = _material("03 · Warm ivory muzzle and markings", (0.70, 0.65, 0.52), roughness=0.78)
    eye = _material("04 · Bright glacial-jade eyes", (0.19, 0.88, 0.71), metallic=0.18, roughness=0.30, emission=0.45)
    mouth = _material("05 · Nose and mouth", (0.09, 0.075, 0.08), roughness=0.45)
    parts = []
    for center, scale, bone, material, lod in [
        ((-0.08, 0, 0.99), (0.80, 0.34, 0.42), "torso", None, 2),
        ((-0.46, 0, 0.98), (0.43, 0.35, 0.43), "torso", None, 2),
        ((0.39, 0, 1.06), (0.43, 0.37, 0.48), "neck", None, 2),
        ((0.72, 0, 1.17), (0.38, 0.285, 0.33), "head", None, 2),
        ((0.98, 0, 1.07), (0.35, 0.20, 0.15), "head", cream, 1),
        ((1.25, 0, 1.12), (0.105, 0.145, 0.09), "head", mouth, 1),
        ((0.91, -0.278, 1.26), (0.095, 0.07, 0.065), "head", eye, 1),
        ((0.91, 0.278, 1.26), (0.095, 0.07, 0.065), "head", eye, 1),
        ((0.42, -0.19, 0.83), (0.29, 0.22, 0.35), "neck", None, 1),
        ((0.42, 0.19, 0.83), (0.29, 0.22, 0.35), "neck", None, 1),
        ((-0.57, -0.19, 0.78), (0.32, 0.21, 0.32), "torso", None, 1),
        ((-0.57, 0.19, 0.78), (0.32, 0.21, 0.32), "torso", None, 1),
        ((0.33, -0.23, 0.66), (0.115, 0.115, 0.40), "front_near", None, 1),
        ((0.36, 0.23, 0.66), (0.115, 0.115, 0.40), "front_far", None, 1),
        ((-0.55, -0.22, 0.65), (0.15, 0.125, 0.38), "rear_near", None, 1),
        ((-0.57, 0.22, 0.65), (0.15, 0.125, 0.38), "rear_far", None, 1),
        ((0.43, -0.23, 0.245), (0.19, 0.17, 0.105), "front_near", dark, 1),
        ((0.43, 0.23, 0.245), (0.19, 0.17, 0.105), "front_far", dark, 1),
        ((-0.45, -0.22, 0.245), (0.19, 0.16, 0.105), "rear_near", dark, 1),
        ((-0.45, 0.22, 0.245), (0.19, 0.16, 0.105), "rear_far", dark, 1),
        ((-0.45, 0, 0.59), (0.31, 0.21, 0.18), "torso", cream, 1),
        ((-0.77, 0, 1.09), (0.34, 0.27, 0.18), "torso", None, 1),
        ((0.91, 0, 1.39), (0.155, 0.125, 0.18), "head", None, 1),
        ((0.25, 0, 1.41), (0.25, 0.28, 0.22), "neck", None, 1),
    ]:
        parts.append(_ellipsoid(center, scale, bone, material or painted_mat, lod))
    parts.append(_triangle_prism((0.55, -0.19, 1.46), 0.30, 0.40, 0.16, "head", dark))
    parts.append(_triangle_prism((0.55, 0.19, 1.46), 0.30, 0.40, 0.16, "head", dark))
    parts.append(_triangle_prism((0.57, -0.281, 1.45), 0.14, 0.23, 0.015, "head", mouth))
    for index in range(3):
        parts.append(_ellipsoid((-0.67 - index * 0.21, 0, 1.17 + index * 0.17), (0.30 - index * 0.055, 0.245 - index * 0.035, 0.13 - index * 0.014), "tail_%d" % min(index + 1, 3), painted_mat, 1, rotation=-0.55))
    for near, sign in (("front_near", -1), ("front_far", 1), ("rear_near", -1), ("rear_far", 1)):
        x = 0.43 if "front" in near else -0.46
        y = 0.23 * sign
        parts.append(_ellipsoid((x + 0.07, y, 0.20), (0.055, 0.045, 0.095), near, cream, 1, rotation=0.14))
    armature = _make_armature(collection)
    wolf = _mesh_from_parts(parts, armature, collection, painted_mat)
    wolf["species_id"] = 140
    wolf["display_name"] = "野狼"
    wolf["forward_axis"] = "+X"
    wolf["game_anchor"] = "root bone at z=0 ground level"
    armature["species_id"] = 140
    armature["game_fps"] = FPS
    _pose_animation(armature)
    _render_settings(scene, TILE, 24)
    _camera(scene)
    _lighting(scene)
    scene.camera.data.ortho_scale = 2.68
    scene.render.filepath = str(SPRITES / "wolf_preview_raw.png")
    scene.render.resolution_x, scene.render.resolution_y = 720, 600
    scene.frame_set(1)
    _cam_yaw(armature, 24)
    bpy.context.view_layer.objects.active = armature
    armature.select_set(True)
    wolf.select_set(True)
    for obj in scene.objects:
        if obj not in (wolf, armature):
            obj.select_set(False)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "wolf.blend"))
    bpy.ops.export_scene.gltf(
        filepath=str(EXPORT / "wolf.glb"),
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_current_frame=False,
        export_yup=True,
        export_skins=True,
        export_def_bones=True,
        export_leaf_bone=False,
        export_force_sampling=True,
        export_image_format="AUTO",
    )
    manifest = {
        "schema_version": "1.0",
        "generated": "Blender 4.5.17 LTS",
        "pipeline_stage": "wolf_vertical_slice",
        "game_contract": {"engine": "Godot 4.7.2 · 2D", "rendering": "transparent orthographic RGBA sprite atlases, never direct 3D runtime", "game_logic_modified": False},
        "coordinate_system": {"up": "+Z", "wolf_forward": "+X", "local_ground_anchor": [0, 0, 0], "game_projection": "legacy 56×28 isometric diamonds", "facing_labels": "d1 north clockwise through d8 northwest", "facing_yaw_degrees": {name: yaw for name, yaw in DIRECTIONS}},
        "atlas_contract": {"cell_px": list(TILE), "fps": FPS, "alpha": "straight RGBA PNG", "filtering": "linear; 256 px logical frame; render-downsampled by PhotoCraft", "game_ticks": "60ms = 16.6667fps", "sprite_anchor_px": [128, 195], "sprite_offset_px": [0, -195], "atlas_origin": "top-left; direction columns d1-d8, frame rows ascending"},
        "reference_audit": {"jvg_anim_tick_seconds": 0.06, "player_map_block_px": [41, 110], "battle_wolf_idle_max_px": [134, 90], "battle_wolf_walk_max_px": [135, 89], "pet_attack_direction_mode": 4, "map_player_directions": 8, "resolution_recommendation": "256×224 HD cells at 2× native game grid sprite scale; preserve 8 directions for map, select d1/d3/d5/d7 for 4-direction battle; require imported scale calibration"},
        "species": [{"id": ident, "name": name, "rarity": rarity, "role": role, "enemy_id": ident - 35, "status": "wolf_sample_exported" if ident == 140 else "pending_asset_batch"} for ident, name, rarity, role in [
            (140, "野狼", "common", "high-speed combo"), (129, "猛虎", "common", "armor break"),
            (135, "巨象", "common", "high HP defense"), (136, "翼蛇", "common", "agility and poison"),
            (137, "毒蜘蛛", "common", "poison and control"), (132, "大鹏金翅鸟", "rare", "fast ranged"),
            (133, "北溟巨鲲", "rare", "high HP water"), (134, "五爪金龙", "rare", "dragon defense"),
            (138, "麒麟", "rare", "healing and guard")]],
        "wolf": {"warpc_id": 140, "enemy_id": 105, "low_poly": True, "materials": ["wolf_fur.png", "obsidian paws and ears", "ivory muzzle", "emissive jade eyes"], "skeletal_rig": "Wolf_RIG with root, torso, neck, head, 3-bone tail and 4 independently weighted legs", "source_blend": "../models/pets/sources/wolf.blend", "source_script": "../models/pets/sources/pet_pipeline.py", "glb": "../models/pets/export/wolf.glb", "preview": "wolf_preview.png", "atlas_outputs": ["wolf_idle_atlas.png", "wolf_move_atlas.png", "wolf_attack_atlas.png", "wolf_hit_atlas.png", "wolf_death_atlas.png"], "animation_frames": ANIMATIONS, "animation_fps": FPS, "directions": 8, "capture_species": True},
        "skills": SKILLS,
        "effect_pipeline": {"source": "Blender orthographic render", "output": "RGBA sprite atlases under ../effects/pets/", "shared_template": ["layered additive/emissive rings", "radial particles", "skill palette", "ground-anchor registration"], "wolf_status": "dedicated 《裂爪》《震慑咆哮》《皮糙肉厚》《灵性跃动》《成群结队》《万兽亲和》 remain in planned effect pass"}
    }
    (SPRITES / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    print("PET_PIPELINE_COMPLETE", json.dumps({"blend": str(SOURCE / "wolf.blend"), "glb": str(EXPORT / "wolf.glb"), "preview": str(SPRITES / "wolf_preview.png"), "frame_count": sum(ANIMATIONS.values()), "directions": len(DIRECTIONS), "face": len(wolf.data.polygons), "materials": len(wolf.material_slots), "frame_names": list(ANIMATIONS)}, ensure_ascii=False))


def render_wolf():
    from bpy_extras.object_utils import world_to_camera_view

    scene = bpy.context.scene
    armature = bpy.data.objects.get("Wolf_RIG · export")
    wolf = bpy.data.objects.get("Wolf · skinned low-poly animal")
    if armature is None or wolf is None:
        raise RuntimeError("Open the wolf Blender source before rendering.")
    image = bpy.data.images.get("Hand-painted slate-and-stone wolf coat")
    if image is not None:
        image.reload()
    anchor = [128, 195]
    _render_wolf(scene, armature, str(SPRITES / "wolf_preview_raw.png"))
    scene.render.resolution_x, scene.render.resolution_y = TILE
    projected = world_to_camera_view(scene, scene.camera, armature.matrix_world @ Vector((0, 0, 0)))
    anchor = [round(projected.x * TILE[0]), round((1.0 - projected.y) * TILE[1])]
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "wolf.blend"))
    bpy.ops.export_scene.gltf(
        filepath=str(EXPORT / "wolf.glb"),
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_current_frame=False,
        export_yup=True,
        export_skins=True,
        export_def_bones=True,
        export_leaf_bone=False,
        export_force_sampling=True,
        export_image_format="AUTO",
    )
    manifest_path = SPRITES / "manifest.json"
    manifest = json.loads(manifest_path.read_text())
    manifest["atlas_contract"]["sprite_anchor_px"] = anchor
    manifest["atlas_contract"]["sprite_offset_px"] = [-anchor[0], -anchor[1]]
    manifest["render_validation"] = {"anchor_px": anchor, "frames": sum(ANIMATIONS.values()) * len(DIRECTIONS), "alpha": "pending atlas pass"}
    manifest["wolf"]["status"] = "rendered_unretouched"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    print("WOLF_RENDER_COMPLETE", str(SOURCE / "wolf.blend"), str(EXPORT / "wolf.glb"), str(SPRITES / "wolf_preview_raw.png"), str(FRAME_STAGING), "anchor_px", anchor)


def clean_rig_actions(rig, slug):
    for action in list(bpy.data.actions):
        if action.name.startswith(slug + "_"):
            bpy.data.actions.remove(action)
    data = rig.animation_data_create()
    data.action = None
    for track in list(data.nla_tracks):
        data.nla_tracks.remove(track)


if __name__ == "__main__":
    if os.environ.get("PET_PIPELINE_ACTION") == "render":
        render_wolf()
    else:
        build_wolf()
