import json
import math
import random
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Quaternion, Vector, noise


ASSETS = Path("/Users/tianzuoxin/Desktop/sanguo/game/assets")
SOURCES = ASSETS / "models/pets/sources"
OUTPUT = ASSETS / "hd/pets/wolf"
RANDOM = random.Random(140)
BONES = {}
EXACT_WEIGHTS = {}
CLIPS = {
    "idle": (32, True),
    "move": (12, True),
    "attack": (16, False),
    "hit": (8, False),
    "death": (24, False),
    "cast": (24, False),
}


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def smoothstep(value):
    value = max(0.0, min(1.0, value))
    return value * value * (3.0 - 2.0 * value)


def mesh_object(name, vertices, faces, collection):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    for face in mesh.polygons:
        face.use_smooth = True
    return obj


def ellipsoid(name, center, radii, collection, direction=None):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=16, ring_count=10, radius=1, location=center
    )
    obj = bpy.context.object
    obj.name = name
    obj.scale = radii
    if direction:
        obj.rotation_euler = Vector(direction).to_track_quat("Z", "Y").to_euler()
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    collection.objects.link(obj)
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj


def capsule(name, start, end, radius_start, radius_end, collection):
    start, end = Vector(start), Vector(end)
    axis = (end - start).normalized()
    across = axis.cross(Vector((0, 1, 0))).normalized()
    side = axis.cross(across).normalized()
    vertices = []
    rings = 8
    sides = 14
    for ring in range(rings):
        fraction = ring / (rings - 1)
        center = start.lerp(end, fraction)
        radius = radius_start * (1 - fraction) + radius_end * fraction
        for segment in range(sides):
            angle = math.tau * segment / sides
            vertices.append(
                center + radius * (across * math.cos(angle) + side * math.sin(angle))
            )
    faces = []
    for ring in range(rings - 1):
        for segment in range(sides):
            following = (segment + 1) % sides
            faces.append(
                (
                    ring * sides + segment,
                    ring * sides + following,
                    (ring + 1) * sides + following,
                    (ring + 1) * sides + segment,
                )
            )
    faces.extend([tuple(reversed(range(sides))), tuple(range((rings - 1) * sides, rings * sides))])
    return mesh_object(name, vertices, faces, collection)


def join_objects(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def coat_color(position):
    x, y, z = position
    grain = noise.noise_vector(Vector((x * 19, y * 36, z * 45)))[0] * 0.035
    saddle = smoothstep((z - 1.20) / 0.32)
    if x > 0.8:
        saddle *= smoothstep((z - 1.72) / 0.20)
    underside = smoothstep((1.10 - z) / 0.34)
    if x > 0.55:
        underside = max(underside, 1 - smoothstep((z - 1.54) / 0.22))
    if x > 1.15:
        underside = max(underside, 0.86)
    if x < -1.35:
        saddle = smoothstep((z - 0.76) / 0.18) * 0.65
        underside *= 0.45
    dark = Vector((0.105, 0.13, 0.16))
    middle = Vector((0.32, 0.36, 0.40))
    ivory = Vector((0.72, 0.70, 0.64))
    color = middle.lerp(dark, saddle * 0.82).lerp(ivory, underside * 0.84)
    if z < 0.22:
        color = color.lerp(Vector((0.46, 0.46, 0.43)), 0.40)
    return tuple(max(0.01, min(0.95, channel + grain)) for channel in color)


def add_vertex_colors(obj, constant=None):
    attribute = obj.data.color_attributes.new(
        name="Coat", type="FLOAT_COLOR", domain="CORNER"
    )
    for polygon in obj.data.polygons:
        for loop_index in polygon.loop_indices:
            vertex_index = obj.data.loops[loop_index].vertex_index
            position = obj.matrix_world @ obj.data.vertices[vertex_index].co
            color = constant if constant else coat_color(position)
            linear = tuple(
                channel / 12.92 if channel <= 0.04045
                else ((channel + 0.055) / 1.055) ** 2.4
                for channel in color
            )
            attribute.data[loop_index].color = (*linear, 0 if constant else 0.78)


def build_body(collection):
    forms = [
        ("ribcage", (-0.05, 0, 1.19), (0.79, 0.315, 0.39)),
        ("loin", (-0.57, 0, 1.18), (0.48, 0.255, 0.31)),
        ("pelvis", (-0.83, 0, 1.17), (0.33, 0.30, 0.35)),
        ("brisket", (0.48, 0, 1.12), (0.32, 0.33, 0.47)),
        ("neck", (0.65, 0, 1.46), (0.285, 0.285, 0.43)),
        ("skull", (1.00, 0, 1.70), (0.31, 0.25, 0.255)),
        ("forehead", (1.12, 0, 1.76), (0.22, 0.19, 0.15)),
        ("upper_muzzle", (1.31, 0, 1.61), (0.30, 0.135, 0.098)),
    ]
    parts = [ellipsoid(name, center, radii, collection) for name, center, radii in forms]
    parts.append(capsule("neck_bridge", (0.5, 0, 1.22), (0.94, 0, 1.68), 0.31, 0.215, collection))
    for side in (-1, 1):
        front = [
            (0.47, side * 0.255, 1.28),
            (0.34, side * 0.29, 0.85),
            (0.51, side * 0.29, 0.20),
        ]
        rear = [
            (-0.80, side * 0.255, 1.21),
            (-0.48, side * 0.30, 0.73),
            (-0.86, side * 0.31, 0.32),
            (-0.79, side * 0.31, 0.14),
        ]
        parts.append(ellipsoid("scapula", (0.44, side * 0.255, 1.24), (0.24, 0.18, 0.33), collection))
        parts.append(ellipsoid("haunch", (-0.78, side * 0.25, 1.00), (0.26, 0.195, 0.36), collection))
        for index, radii in enumerate(((0.125, 0.093), (0.097, 0.061))):
            parts.append(capsule("foreleg", front[index], front[index + 1], *radii, collection))
        for index, radii in enumerate(((0.176, 0.119), (0.115, 0.069), (0.073, 0.061))):
            parts.append(capsule("hindleg", rear[index], rear[index + 1], *radii, collection))
        for prefix, points in (("front", front), ("rear", rear)):
            for index, point in enumerate(points[1:]):
                radius = 0.09 if prefix == "front" else (0.12 if index == 0 else 0.075)
                parts.append(ellipsoid("joint", point, (radius, radius, radius), collection))
        for paw_x, paw_y in ((0.60, front[-1][1]), (-0.70, rear[-1][1])):
            parts.append(ellipsoid("paw", (paw_x, paw_y, 0.105), (0.175, 0.112, 0.090), collection))
            for toe in (-1, 0, 1):
                parts.append(ellipsoid("toe", (paw_x + 0.10, paw_y + toe * 0.055, 0.085), (0.078, 0.040, 0.061), collection))
    tail = [
        (-1.02, 0, 1.28, 0.14),
        (-1.30, 0, 1.07, 0.19),
        (-1.56, 0.02, 0.78, 0.205),
        (-1.78, 0.04, 0.61, 0.16),
        (-1.94, 0.05, 0.59, 0.035),
    ]
    for index in range(len(tail) - 1):
        parts.append(capsule("tail_volume", tail[index][:3], tail[index + 1][:3], tail[index][3], tail[index + 1][3], collection))
        radius = tail[index + 1][3]
        parts.append(ellipsoid("tail_joint", tail[index + 1][:3], (radius, radius, radius), collection))
    body = join_objects(parts, "SM_Wolf_Coat")
    activate(body)
    body.data.remesh_voxel_size = 0.028
    body.data.use_remesh_preserve_volume = True
    bpy.ops.object.voxel_remesh()
    smoothing = body.modifiers.new("Anatomical surface relax", "SMOOTH")
    smoothing.factor = 0.72
    smoothing.iterations = 5
    bpy.ops.object.modifier_apply(modifier=smoothing.name)
    reduction = body.modifiers.new("Sprite mesh budget", "DECIMATE")
    reduction.ratio = min(1, 11200 / max(1, len(body.data.polygons) * 2))
    bpy.ops.object.modifier_apply(modifier=reduction.name)
    for face in body.data.polygons:
        face.use_smooth = True
    return body, tail


def pointed_ear(side, collection, inner=False):
    y = side * 0.174
    if inner:
        vertices = [
            (1.052, y - 0.060, 1.888),
            (1.052, y + 0.060, 1.888),
            (0.988, y + side * 0.012, 2.025),
            (1.061, y, 1.933),
        ]
        faces = [(0, 1, 3), (1, 2, 3), (2, 0, 3), (2, 1, 0)]
    else:
        vertices = [
            (1.065, y - 0.095, 1.835),
            (1.065, y + 0.095, 1.835),
            (0.977, y + side * 0.021, 2.038),
            (0.885, y, 1.875),
            (1.084, y, 1.955),
        ]
        faces = [(0, 1, 4), (1, 2, 4), (2, 0, 4), (3, 1, 0), (3, 2, 1), (3, 0, 2)]
    obj = mesh_object("SM_Wolf_InnerEar" if inner else "SM_Wolf_Ear", vertices, faces, collection)
    EXACT_WEIGHTS[obj.name] = f"ear_{'L' if side < 0 else 'R'}"
    return obj


def almond(name, side, collection, length, height, offset, material_color):
    center = Vector((1.165, side * 0.19, 1.755))
    normal = Vector((0.38, side, 0.17)).normalized()
    horizontal = Vector((1, -side * 0.38, -0.15)).normalized()
    vertical = normal.cross(horizontal).normalized()
    if vertical.z < 0:
        vertical = -vertical
    center += normal * offset
    vertices = [center + normal * 0.008]
    samples = 16
    for index in range(samples):
        angle = math.tau * index / samples
        vertices.append(center + horizontal * math.cos(angle) * length + vertical * math.sin(angle) * height)
    faces = [(0, 1 + index, 1 + (index + 1) % samples) for index in range(samples)]
    vertices.append(center - normal * 0.006)
    faces.extend((samples + 1, 1 + (index + 1) % samples, 1 + index) for index in range(samples))
    obj = mesh_object(name, vertices, faces, collection)
    add_vertex_colors(obj, material_color)
    EXACT_WEIGHTS[obj.name] = "head"
    return obj


def details(collection):
    objects = []
    for side in (-1, 1):
        outer = pointed_ear(side, collection)
        add_vertex_colors(outer, (0.23, 0.25, 0.27))
        inner = pointed_ear(side, collection, True)
        add_vertex_colors(inner, (0.38, 0.30, 0.29))
        objects += [outer, inner]
        for name, length, height, offset, color in [
            ("SM_Wolf_Eyelid", 0.075, 0.030, 0.010, (0.032, 0.038, 0.045)),
            ("SM_Wolf_Iris", 0.039, 0.018, 0.019, (0.17, 0.48, 0.34)),
            ("SM_Wolf_Pupil", 0.008, 0.017, 0.028, (0.008, 0.017, 0.016)),
        ]:
            objects.append(almond(name, side, collection, length, height, offset, color))
        glint = ellipsoid("SM_Wolf_EyeCatchlight", (1.18, side * 0.226, 1.785), (0.012, 0.008, 0.010), collection)
        add_vertex_colors(glint, (0.95, 0.98, 0.88))
        EXACT_WEIGHTS[glint.name] = "head"
        objects.append(glint)
    nose = ellipsoid("SM_Wolf_Nose", (1.587, 0, 1.621), (0.048, 0.071, 0.039), collection)
    add_vertex_colors(nose, (0.026, 0.031, 0.035))
    EXACT_WEIGHTS[nose.name] = "head"
    objects.append(nose)
    for side in (-1, 1):
        for prefix, paw_x, paw_y in (("front", 0.60, side * 0.29), ("rear", -0.70, side * 0.31)):
            for toe in (-1, 0, 1):
                claw = ellipsoid("SM_Wolf_Claw", (paw_x + 0.17, paw_y + toe * 0.054, 0.070), (0.042, 0.015, 0.021), collection)
                add_vertex_colors(claw, (0.085, 0.082, 0.076))
                EXACT_WEIGHTS[claw.name] = f"{prefix}_paw_{'L' if side < 0 else 'R'}"
                objects.append(claw)
    return objects


def build_rig(collection, tail):
    armature = bpy.data.armatures.new("ARM_Wolf_Deform")
    rig = bpy.data.objects.new("wolf_RIG", armature)
    collection.objects.link(rig)
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(name, head, end, parent=None, radius=0.15, deform=True):
        item = armature.edit_bones.new(name)
        item.head, item.tail = head, end
        item.use_deform = deform
        if parent:
            item.parent = armature.edit_bones[parent]
        BONES[name] = (Vector(head), Vector(end), radius)

    bone("root", (0, 0, 0), (0, 0, 0.24), deform=False)
    bone("pelvis", (-0.80, 0, 1.18), (-0.39, 0, 1.20), "root", 0.30)
    bone("spine_01", (-0.39, 0, 1.20), (0.08, 0, 1.24), "pelvis", 0.31)
    bone("chest", (0.08, 0, 1.24), (0.51, 0, 1.33), "spine_01", 0.34)
    bone("neck", (0.51, 0, 1.33), (0.93, 0, 1.66), "chest", 0.29)
    bone("head", (0.93, 0, 1.66), (1.58, 0, 1.61), "neck", 0.24)
    bone("jaw", (1.13, 0, 1.50), (1.55, 0, 1.49), "head", 0.07)
    for side, label in ((-1, "L"), (1, "R")):
        bone(f"ear_{label}", (0.98, side * 0.174, 1.86), (0.985, side * 0.195, 2.20), "head", 0.10)
        front = [(0.47, side * 0.255, 1.28), (0.34, side * 0.29, 0.85), (0.51, side * 0.29, 0.20), (0.76, side * 0.29, 0.09)]
        rear = [(-0.80, side * 0.255, 1.21), (-0.48, side * 0.30, 0.73), (-0.86, side * 0.31, 0.32), (-0.79, side * 0.31, 0.14), (-0.54, side * 0.31, 0.09)]
        for prefix, chain, names, parent in [
            ("front", front, ("upper", "lower", "paw"), "chest"),
            ("rear", rear, ("upper", "lower", "hock", "paw"), "pelvis"),
        ]:
            for index, region in enumerate(names):
                name = f"{prefix}_{region}_{label}"
                bone(name, chain[index], chain[index + 1], parent, 0.17 if index == 0 else 0.08)
                parent = name
    for index in range(len(tail) - 1):
        bone(f"tail_{index + 1}", tail[index][:3], tail[index + 1][:3], "pelvis" if index == 0 else f"tail_{index}", tail[index][3])
    bpy.ops.object.mode_set(mode="OBJECT")
    rig.show_in_front = True
    for pose in rig.pose.bones:
        pose.rotation_mode = "QUATERNION"
    return rig


def skin_weights(position):
    distances = []
    for name, (start, end, radius) in BONES.items():
        if name in ("root", "jaw") or name.startswith("ear"):
            continue
        vector = end - start
        fraction = max(0, min(1, (position - start).dot(vector) / vector.length_squared))
        distance = (position - (start + vector * fraction)).length
        score = (distance + 0.055) / (radius ** 0.42)
        distances.append((score, name))
    distances.sort()
    influences = [(name, 1 / max(score, 0.01) ** 5) for score, name in distances[:4]]
    total = sum(weight for name, weight in influences)
    return [(name, weight / total) for name, weight in influences]


def bind(obj, rig):
    groups = {name: obj.vertex_groups.new(name=name) for name in BONES if name != "root"}
    exact = EXACT_WEIGHTS.get(obj.name)
    if exact:
        groups[exact].add(list(range(len(obj.data.vertices))), 1, "REPLACE")
    else:
        for vertex in obj.data.vertices:
            position = obj.matrix_world @ vertex.co
            for name, weight in skin_weights(position):
                groups[name].add([vertex.index], weight, "REPLACE")
    modifier = obj.modifiers.new("Wolf skeletal deformation", "ARMATURE")
    modifier.object = rig
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()


def bake_material(obj):
    activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.015)
    bpy.ops.object.mode_set(mode="OBJECT")
    art_uv = obj.data.uv_layers.new(name="FurReferenceProjection")
    for loop in obj.data.loops:
        point = obj.data.vertices[loop.vertex_index].co
        projected_x = (point.x + 2.02) / 3.78
        projected_z = (point.z - 0.015) / 2.12
        art_uv.data[loop.index].uv = (
            projected_x + point.y * 0.075,
            projected_z + point.y * 0.035,
        )
    obj.data.uv_layers.active_index = 0
    mat = bpy.data.materials.new("MAT_Wolf_Fur")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    colors = nodes.new("ShaderNodeVertexColor")
    colors.layer_name = "Coat"
    art = nodes.new("ShaderNodeTexImage")
    art.image = bpy.data.images.load(
        str(ASSETS / "hd/pets/wip_review/wolf_beauty_photocraft.png"),
        check_existing=True,
    )
    art.extension = "EXTEND"
    projection = nodes.new("ShaderNodeUVMap")
    projection.uv_map = "FurReferenceProjection"
    links.new(projection.outputs["UV"], art.inputs["Vector"])
    opacity = nodes.new("ShaderNodeMath")
    opacity.operation = "MULTIPLY"
    links.new(art.outputs["Alpha"], opacity.inputs[0])
    links.new(colors.outputs["Alpha"], opacity.inputs[1])
    mixture = nodes.new("ShaderNodeMixRGB")
    links.new(opacity.outputs[0], mixture.inputs[0])
    links.new(colors.outputs["Color"], mixture.inputs[1])
    links.new(art.outputs["Color"], mixture.inputs[2])
    principled = nodes.new("ShaderNodeBsdfPrincipled")
    principled.inputs["Roughness"].default_value = 0.82
    links.new(mixture.outputs[0], principled.inputs["Base Color"])
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(principled.outputs[0], output.inputs["Surface"])
    fine = nodes.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 145
    fine.inputs["Detail"].default_value = 2
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.12
    bump.inputs["Distance"].default_value = 0.009
    links.new(fine.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], principled.inputs["Normal"])
    target_uv = nodes.new("ShaderNodeUVMap")
    target_uv.uv_map = obj.data.uv_layers[0].name
    image = bpy.data.images.new("wolf_coat_basecolor", width=1024, height=1024, alpha=False)
    image.filepath_raw = str(SOURCES / "wolf_coat_basecolor.png")
    image.file_format = "PNG"
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    links.new(target_uv.outputs["UV"], texture.inputs["Vector"])
    nodes.active = texture
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.render.bake.margin = 8
    scene.render.bake.use_pass_color = True
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    modifier = obj.modifiers[0]
    modifier.show_render = False
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
    modifier.show_render = True
    image.save()
    image.pack()
    links.remove(principled.inputs["Base Color"].links[0])
    links.new(texture.outputs["Color"], principled.inputs["Base Color"])
    nodes.remove(colors)
    nodes.remove(art)
    nodes.remove(projection)
    nodes.remove(opacity)
    nodes.remove(mixture)
    obj.data.color_attributes.remove(obj.data.color_attributes["Coat"])
    obj.data.uv_layers.remove(art_uv)
    return image


def world_axis_rotation(pose, angle, axis=(0, 1, 0)):
    rest = pose.bone.matrix_local.to_quaternion()
    pose.rotation_quaternion = rest.inverted() @ Quaternion(axis, angle) @ rest


def segment_pose(rig, name, start, end, root_matrix):
    pose = rig.pose.bones[name]
    rest = pose.bone
    rest_direction = (rest.tail_local - rest.head_local).normalized()
    direction = (Vector(end) - Vector(start)).normalized()
    rotation = rest_direction.rotation_difference(direction) @ rest.matrix_local.to_quaternion()
    pose.matrix = root_matrix @ Matrix.LocRotScale(Vector(start), rotation, Vector((1, 1, 1)))
    bpy.context.view_layer.update()


def knee_point(start, end, upper, lower, bend):
    vector = end - start
    distance = min(vector.length, upper + lower - 0.001)
    unit = vector.normalized()
    along = (upper * upper - lower * lower + distance * distance) / (2 * distance)
    height = math.sqrt(max(0.0001, upper * upper - along * along))
    perpendicular = Vector((-unit.z, 0, unit.x)).normalized() * bend
    return start + unit * along + perpendicular * height


def animate(rig):
    for action_name, (frame_count, loop) in CLIPS.items():
        action = bpy.data.actions.new(f"wolf_{action_name}")
        action.use_fake_user = True
        rig.animation_data_create()
        rig.animation_data.action = action
        for index in range(frame_count + (1 if loop else 0)):
            frame = index * 3 + 1
            fraction = index / (frame_count if loop else frame_count - 1)
            wave = math.sin(math.tau * fraction)
            anticipation = math.sin(math.pi * min(1, fraction / 0.28)) if fraction < 0.28 else 0
            attack = math.sin(math.pi * max(0, min(1, (fraction - 0.22) / 0.57))) if action_name == "attack" else 0
            fall = smoothstep((fraction - 0.16) / 0.72) if action_name == "death" else 0
            howl = math.sin(math.pi * fraction) ** 1.5 if action_name == "cast" else 0
            recoil = math.sin(math.pi * fraction) if action_name == "hit" else 0
            bob = 0.008 * wave
            if action_name == "move":
                bob = 0.035 * math.cos(2 * math.tau * fraction)
            if action_name == "attack":
                bob = 0.19 * attack - 0.065 * anticipation
            root_matrix = Matrix.Translation((0.18 * attack - 0.10 * recoil, 0.10 * fall, bob + 0.34 * fall))
            root_matrix @= Matrix.Rotation(-1.49 * fall, 4, "X")
            root_matrix @= Matrix.Rotation(0.13 * recoil - 0.06 * attack, 4, "Y")
            for pose in rig.pose.bones:
                pose.location = (0, 0, 0)
                pose.rotation_quaternion = (1, 0, 0, 0)
                pose.scale = (1, 1, 1)
            rig.pose.bones["root"].matrix = root_matrix @ rig.data.bones["root"].matrix_local
            world_axis_rotation(rig.pose.bones["spine_01"], 0.008 * wave + 0.03 * attack)
            world_axis_rotation(rig.pose.bones["chest"], 0.008 * wave - 0.08 * anticipation if action_name == "attack" else 0.008 * wave)
            world_axis_rotation(rig.pose.bones["neck"], -0.22 * howl + 0.13 * attack + 0.06 * recoil)
            world_axis_rotation(rig.pose.bones["head"], -0.35 * howl + 0.09 * recoil - 0.025 * wave)
            world_axis_rotation(rig.pose.bones["jaw"], 0.35 * howl + 0.20 * attack + 0.04 * recoil)
            for side, label in ((-1, "L"), (1, "R")):
                world_axis_rotation(rig.pose.bones[f"ear_{label}"], 0.03 * wave + 0.24 * recoil, (1, 0, 0))
            for tail_index in range(1, 5):
                world_axis_rotation(rig.pose.bones[f"tail_{tail_index}"], 0.055 * math.sin(math.tau * fraction - tail_index * 0.5) - 0.10 * attack, (0, 0, 1))
            bpy.context.view_layer.update()
            inverse_root = root_matrix.inverted()
            for side, label in ((-1, "L"), (1, "R")):
                for prefix, bend, base_x, base_y, base_z in [
                    ("front", -1, 0.51, side * 0.29, 0.20),
                    ("rear", 1, -0.79, side * 0.31, 0.14),
                ]:
                    phase = math.tau * fraction + (math.pi if (side < 0) != (prefix == "front") else 0)
                    stride = 0.28 * math.cos(phase) if action_name == "move" else 0
                    lift = 0.16 * max(0, math.sin(phase)) if action_name == "move" else 0
                    if action_name == "attack":
                        stride = (0.39 if prefix == "front" else -0.20) * attack - 0.05 * anticipation
                        lift = (0.20 if prefix == "front" else 0.12) * attack
                    if action_name == "death":
                        stride = (0.16 if prefix == "front" else 0.12) * fall
                        lift = 0.32 * fall
                    ankle = Vector((base_x + stride, base_y, base_z + lift))
                    upper_name = f"{prefix}_upper_{label}"
                    lower_name = f"{prefix}_lower_{label}"
                    upper_pose = rig.pose.bones[upper_name]
                    parent_pose = upper_pose.parent
                    parent_rest = upper_pose.bone.parent.matrix_local
                    start = inverse_root @ parent_pose.matrix @ parent_rest.inverted() @ upper_pose.bone.head_local
                    upper_length = rig.data.bones[upper_name].length
                    lower_length = rig.data.bones[lower_name].length
                    target = ankle if prefix == "front" else ankle + Vector((-0.07, 0, 0.18))
                    knee = knee_point(start, target, upper_length, lower_length, bend)
                    segment_pose(rig, upper_name, start, knee, root_matrix)
                    segment_pose(rig, lower_name, knee, target, root_matrix)
                    if prefix == "rear":
                        segment_pose(rig, f"rear_hock_{label}", target, ankle, root_matrix)
                    toe = ankle + Vector((0.25, 0, -0.11 if prefix == "front" else -0.05))
                    segment_pose(rig, f"{prefix}_paw_{label}", ankle, toe, root_matrix)
            for pose in rig.pose.bones:
                pose.keyframe_insert("location", frame=frame, group=pose.name)
                pose.keyframe_insert("rotation_quaternion", frame=frame, group=pose.name)
            for curve in action.fcurves:
                for key in curve.keyframe_points:
                    key.interpolation = "BEZIER"
                    key.handle_left_type = "AUTO_CLAMPED"
                    key.handle_right_type = "AUTO_CLAMPED"
        track = rig.animation_data.nla_tracks.new()
        track.name = action.name
        strip = track.strips.new(action.name, 1, action)
        strip.action_frame_start = 1
        strip.action_frame_end = frame_count * 3 + 1 if loop else (frame_count - 1) * 3 + 1
        track.mute = True
    rig.animation_data.action = bpy.data.actions["wolf_idle"]
    bpy.context.scene.frame_set(1)


def lighting(scene):
    collection = bpy.data.collections.new("COL_Wolf_Lighting")
    scene.collection.children.link(collection)
    for name, position, energy, size, color in [
        ("LGT_Wolf_Key", (3.5, -4, 5.5), 580, 4.0, (1.0, 0.90, 0.80)),
        ("LGT_Wolf_Fill", (1, 4, 3.5), 400, 4.0, (0.69, 0.80, 1.0)),
        ("LGT_Wolf_Rim", (-3, 1.5, 4.5), 650, 3.0, (0.64, 0.82, 1.0)),
    ]:
        data = bpy.data.lights.new(name, "AREA")
        data.energy, data.size, data.color = energy, size, color
        obj = bpy.data.objects.new(name, data)
        collection.objects.link(obj)
        obj.location = position
        obj.rotation_euler = (Vector((0, 0, 1)) - obj.location).to_track_quat("-Z", "Y").to_euler()
    world = bpy.data.worlds.new("World_Wolf_Studio")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.20, 0.24, 0.29, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.42
    scene.world = world
    cameras = bpy.data.collections.new("COL_Wolf_Cameras")
    scene.collection.children.link(cameras)
    data = bpy.data.cameras.new("CAM_Wolf_Orthographic")
    camera = bpy.data.objects.new(data.name, data)
    cameras.objects.link(camera)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 4.35
    camera.location = (4.7, -7.5, 3.9)
    target = Vector((-0.08, 0, 1.02))
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 48
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.resolution_x, scene.render.resolution_y = 1400, 1100
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.fps, scene.render.fps_base = 50, 1
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1
    return camera


def build():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    scene = bpy.data.scenes.new("Wolf · refined sprite production")
    bpy.context.window.scene = scene
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for old_scene in list(bpy.data.scenes):
        if old_scene != scene:
            bpy.data.scenes.remove(old_scene)
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    collection = bpy.data.collections.new("COL_Wolf_Model")
    scene.collection.children.link(collection)
    body, tail = build_body(collection)
    add_vertex_colors(body)
    parts = [body] + details(collection)
    rig = build_rig(collection, tail)
    for obj in parts:
        bind(obj, rig)
    mesh = join_objects(parts, "SM_Wolf")
    topology = bmesh.new()
    topology.from_mesh(mesh.data)
    bmesh.ops.recalc_face_normals(topology, faces=list(topology.faces))
    topology.to_mesh(mesh.data)
    topology.free()
    mesh.parent = rig
    while len(mesh.modifiers) > 1:
        mesh.modifiers.remove(mesh.modifiers[-1])
    texture = bake_material(mesh)
    animate(rig)
    camera = lighting(scene)
    scene.frame_start, scene.frame_end = 1, 94
    activate(rig)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCES / "wolf_refined.blend"))
    scene.render.filepath = str(OUTPUT / "wolf_model_beauty.png")
    bpy.ops.render.render(write_still=True)
    mesh.data.calc_loop_triangles()
    report = {
        "triangles": len(mesh.data.loop_triangles),
        "vertices": len(mesh.data.vertices),
        "bones": len(rig.data.bones),
        "actions": {name: {"frames": count, "loop": loop, "fps": 50 / 3} for name, (count, loop) in CLIPS.items()},
        "source": str(SOURCES / "wolf_refined.blend"),
        "basecolor": str(texture.filepath_raw),
        "beauty": scene.render.filepath,
    }
    (OUTPUT / "model_report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2))
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    build()
