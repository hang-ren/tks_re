extends SceneTree
## Bake the pinned PixelFX generators into the pet battle atlases.
## Run with the upstream repository as --path. See the asset README.

const FX = preload("res://addons/pixelfx/core/fx.gd")
const FRAME = preload("res://addons/pixelfx/core/frame.gd")
const PAINTER = preload("res://addons/pixelfx/core/painter.gd")
const COLORS = preload("res://addons/pixelfx/core/color.gd")
const SEMANTICS = preload("res://addons/pixelfx/native/semantics.gd")
const PIN := "b9b6c75a965f707b1f055c79f9bf6fabbf6aef2d"
const FRAME_COUNT := 32
const FPS := 30.0
const CELL := Vector2i(256, 224)
const ANCHOR := Vector2i(128, 168)
const CANVAS := Rect2i(-256, -336, 512, 448)
const CYAN := ["#071a28", "#0c3048", "#125477", "#1888aa", "#36bcd1", "#7ee4ee", "#c9fcff", "#ffffff"]
const GOLD := ["#281020", "#532130", "#88432b", "#ba6b2f", "#e8a33d", "#ffcf70", "#fff0bc", "#ffffff"]
const TEAL := ["#062523", "#0b443b", "#12675a", "#249b82", "#4acbb1", "#8aead5", "#cffff0", "#ffffff"]
const VIOLET := ["#170f28", "#31204b", "#583171", "#81529d", "#b984c8", "#deb2e9", "#f8ddff", "#ffffff"]

var _output := ""
var _only := ""
var _manifest: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _component(path: String, zoom: float, offset: Vector2,
		speed: float, delay: float = 0.0, options: Dictionary = {},
		stretch: Vector2 = Vector2.ONE, start: float = 0.0) -> Dictionary:
	return {
		"generator": path, "zoom": zoom, "offset": offset,
		"speed": speed, "delay": delay, "options": options, "stretch": stretch, "start": start,
	}

func _recipes() -> Array[Dictionary]:
	return [
		{"key": "claw_rend", "id": 1001, "name": "裂爪", "components": [
			_component("arcane/spell_charge", 0.9, Vector2(-28, -6), 1.4, 0.0,
				{"palette": GOLD}),
			_component("melee/spear_sweep", 1.15, Vector2.ZERO, 1.8, 0.2,
				{"palette": GOLD}),
		]},
		{"key": "dread_roar", "id": 1002, "name": "震慑咆哮", "custom": "roar_cast", "components": [
			_component("arcane/spell_charge", 0.9, Vector2(-12, -12), 1.6, 0.0,
				{"palette": GOLD}),
			_component("spawn/poof", 0.75, Vector2(28, -16), 2.4, 0.2,
				{"seed": 19}),
		]},
		{"key": "tough_hide", "id": 1003, "name": "皮糙肉厚", "components": [
			_component("holy/divine_shield", 1.3, Vector2.ZERO, 1.8, 0.0,
				{"palette": GOLD, "radius": 40}),
			_component("impacts/shield_block", 0.8, Vector2(-38, -2), 1.2, 0.05,
				{"palette": GOLD}),
		]},
		{"key": "spirit_leap", "id": 1004, "name": "灵性跃动", "components": [
			_component("status/haste", 1.2, Vector2(15, -7), 1.4, 0.0,
				{"palette": CYAN, "light": 0.45}),
			_component("nature/leaf_storm", 1.25, Vector2.ZERO, 2.4, 0.0,
				{"palette": TEAL, "leaves": ["#207c66", "#4fbd93", "#a4e8c5", "#e5ffed"]}),
		]},
		{"key": "pack_hunt", "id": 1101, "name": "成群结队", "components": [
			_component("status/haste", 0.9, Vector2(-32, -5), 2.4, 0.0,
				{"palette": CYAN}),
			_component("status/haste", 0.8, Vector2(35, -25), 2.4, 0.12,
				{"palette": CYAN, "flip": true}),
			_component("nature/leaf_storm", 0.85, Vector2.ZERO, 2.1, 0.0,
				{"palette": CYAN}),
		]},
		{"key": "tiger_pounce", "id": 1102, "name": "饿虎扑食", "components": [
			_component("status/rage", 1.25, Vector2.ZERO, 1.8, 0.0,
				{"palette": GOLD}),
			_component("melee/heavy_cleave", 1.15, Vector2(-45, -1), 1.3, 0.2,
				{"palette": GOLD}),
		]},
		{"key": "last_stand", "id": 1103, "name": "殊死一战", "components": [
			_component("impacts/ground_slam", 0.9, Vector2.ZERO, 3.2, 0.0,
				{"palette": GOLD, "stone": "#755452", "reach": 108}),
			_component("status/rage", 1.2, Vector2.ZERO, 1.6),
		]},
		{"key": "gale_spiral", "id": 1104, "name": "疾风回旋", "components": [
			_component("nature/tornado", 1.0, Vector2.ZERO, 2.0, 0.0,
				{"palette": CYAN, "height": 108}),
			_component("water/whirlpool", 0.9, Vector2(0, -4), 2.0, 0.0,
				{"palette": TEAL}),
		]},
		{"key": "dew_blessing", "id": 1105, "name": "天水朝露", "components": [
			_component("holy/blessing", 1.2, Vector2.ZERO, 2.6, 0.0,
				{"palette": CYAN}),
			_component("arcane/spell_charge", 1.15, Vector2(-25, -8), 1.6, 0.0,
				{"palette": TEAL}),
		]},
		{"key": "silken_web", "id": 1106, "name": "天罗地网", "components": [
			_component("arcane/spell_charge", 1.0, Vector2(-24, -8), 1.4, 0.0,
				{"palette": VIOLET}),
			_component("nature/acid_splash", 0.65, Vector2(32, -20), 3.0, 0.2,
				{"palette": TEAL}),
		]},
		{"key": "dragon_advance", "id": 1107, "name": "横行天下", "components": [
			_component("sunburst", 0.82, Vector2(0, -44), 3.4, 0.0,
				{"palette": GOLD}),
			_component("holy/holy_pillar", 0.65, Vector2.ZERO, 3.2, 0.0,
				{"palette": GOLD}),
		]},
		{"key": "great_wings", "id": 1108, "name": "大鹏展翅", "custom": "wings", "components": [
			_component("holy/feather_burst", 1.0, Vector2(0, -58), 3.0, 0.0,
				{"palette": GOLD, "glow": "#ffdf91"}),
		]},
		{"key": "tidal_fury", "id": 1109, "name": "怒海狂澜", "components": [
			_component("water/whirlpool", 1.6, Vector2(0, -3), 2.6),
			_component("water/water_orb", 1.7, Vector2.ZERO, 2.3, 0.0,
				{"palette": CYAN}),
		]},
		{"key": "beast_affinity", "id": 344, "name": "万兽亲和", "components": [
			_component("arcane/magic_circle_cast", 0.65, Vector2.ZERO, 3.9, 0.0,
				{"palette": TEAL}),
		]},
	]

func _hit_recipes() -> Dictionary:
	return {
		"claw_rend": {"description": "目标爪伤与迸裂火花", "components": [
			_component("melee/claw_swipe", 1.65, Vector2(-58, 10), 1.8, 0.0, {}, Vector2.ONE, 0.08),
			_component("impacts/hit_spark", 1.0, Vector2(22, -42), 1.5),
		]},
		"dread_roar": {"description": "目标短促声压与衰弱波纹", "custom": "pressure", "components": [
			_component("spawn/poof", 0.7, Vector2(0, -16), 2.8, 0.0, {"seed": 31}),
		]},
		"pack_hunt": {"description": "目标交错三连爪击", "components": [
			_component("melee/claw_swipe", 1.2, Vector2(-64, 4), 2.0, 0.0, {"palette": CYAN}, Vector2.ONE, 0.06),
			_component("melee/claw_swipe", 1.2, Vector2(52, -12), 2.0, 0.06, {"palette": CYAN, "flip": true}, Vector2.ONE, 0.06),
			_component("melee/claw_swipe", 1.2, Vector2(-30, -30), 2.0, 0.12, {"palette": CYAN}, Vector2.ONE, 0.06),
			_component("impacts/hit_spark", 0.9, Vector2(0, -26), 1.8, 0.08, {"palette": CYAN}),
		]},
		"tiger_pounce": {"description": "目标虎爪爆发与破甲碎片", "components": [
			_component("impacts/crit_hit", 1.0, Vector2(0, -10), 1.8, 0.0, {"palette": GOLD}),
			_component("melee/claw_swipe", 1.3, Vector2(-45, -4), 2.0, 0.03, {"palette": GOLD}, Vector2.ONE, 0.08),
		]},
		"last_stand": {"description": "目标钝击与土屑", "components": [
			_component("impacts/blunt_hit", 1.2, Vector2(0, -34), 1.8),
			_component("impacts/hit_spark", 0.9, Vector2(0, -32), 1.7, 0.0, {"palette": GOLD}),
		]},
		"gale_spiral": {"description": "目标风刃切割与碎叶", "components": [
			_component("melee/spin_slash", 1.2, Vector2.ZERO, 1.8, 0.0, {"palette": CYAN}),
			_component("nature/leaf_storm", 1.0, Vector2.ZERO, 3.0, 0.0, {"palette": CYAN}),
		]},
		"dew_blessing": {"description": "受疗者露光花瓣与恢复光环", "fade_start": 0.68, "fade_end": 0.94, "components": [
			_component("holy/heal", 1.5, Vector2.ZERO, 2.3, 0.0, {"palette": TEAL}, Vector2.ONE, 0.18),
			_component("holy/heal_aoe", 0.65, Vector2.ZERO, 3.5, 0.0, {"palette": CYAN, "reach": 76}, Vector2.ONE, 0.3),
		]},
		"silken_web": {"description": "目标毒网铺展与缠足", "custom": "web", "fade_start": 0.66, "fade_end": 0.94, "components": [
			_component("nature/root_snare", 1.05, Vector2.ZERO, 3.4, 0.0,
				{"palette": VIOLET, "glow": ["#123d33", "#397a61", "#81dca3", "#d6ffe1"]}, Vector2.ONE, 0.16),
			_component("nature/toxic_puddle", 0.95, Vector2(0, -2), 3.0, 0.0,
				{"palette": TEAL, "width": 72}),
		]},
		"dragon_advance": {"description": "目标龙威压力金印", "custom": "seal", "components": [
			_component("impacts/blunt_hit", 0.65, Vector2(0, -34), 2.2, 0.0, {"palette": GOLD}),
			_component("holy/halo", 0.9, Vector2.ZERO, 3.0, 0.0, {"palette": GOLD}),
		]},
		"great_wings": {"description": "目标羽刃切割与风压命中", "components": [
			_component("melee/double_slash", 1.1, Vector2(-42, -2), 1.7, 0.0, {"palette": GOLD}, Vector2.ONE, 0.04),
			_component("holy/feather_burst", 0.7, Vector2(0, -35), 4.5, 0.0, {"palette": GOLD, "glow": "#ffdf91"}, Vector2.ONE, 0.2),
			_component("impacts/hit_spark", 1.0, Vector2(0, -30), 1.6, 0.02, {"palette": CYAN}),
		]},
		"tidal_fury": {"description": "目标浪峰冲击与溅射", "fade_start": 0.65, "fade_end": 0.95, "components": [
			_component("water/wave_crash", 1.05, Vector2.ZERO, 4.2, 0.0, {}, Vector2(1, 1.85), 0.85),
			_component("water/splash", 0.95, Vector2(12, -24), 2.8, 0.0, {"palette": CYAN}),
		]},
		"beast_affinity": {"description": "目标捕获光笼与收束印", "fade_start": 0.7, "fade_end": 0.98, "custom": "seal", "components": [
			_component("holy/divine_shield", 1.25, Vector2.ZERO, 2.4, 0.0, {"palette": GOLD, "radius": 38}),
			_component("arcane/rune_circle", 1.15, Vector2.ZERO, 3.0, 0.0, {"palette": TEAL}),
		]},
	}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for index in range(args.size()):
		if args[index] == "--output" and index + 1 < args.size():
			_output = args[index + 1]
		if args[index] == "--only" and index + 1 < args.size():
			_only = args[index + 1]
	if _output.is_empty():
		push_error("Pass --output with the absolute pet asset directory.")
		quit(1)
		return
	var revision: Array = []
	OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "HEAD"], revision)
	if revision.is_empty() or String(revision[0]).strip_edges() != PIN:
		push_error("PixelFX checkout must match pinned commit " + PIN)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	_manifest = {
		"schema_version": 2,
		"source": "https://github.com/norvancc/pixelfx-godot",
		"commit": PIN, "license": "MIT",
		"frames": FRAME_COUNT, "fps": FPS, "columns": 8, "rows": 4,
		"cell_px": [CELL.x, CELL.y], "anchor_px": [ANCHOR.x, ANCHOR.y],
		"scale": 1.0, "effects": [],
	}
	var hit_recipes := _hit_recipes()
	for recipe in _recipes():
		if not _only.is_empty() and String(recipe.key) != _only:
			continue
		var attack := _bake(recipe, String(recipe.key), "attack")
		var record := {
			"skill_id": recipe.id, "key": recipe.key, "name": recipe.name,
			"front": attack.front, "back": attack.back, "generators": attack.generators,
			"attack": attack,
		}
		if hit_recipes.has(recipe.key):
			record["hit"] = _bake(hit_recipes[recipe.key], String(recipe.key), "hit")
		_manifest.effects.append(record)
	if _only.is_empty():
		var file := FileAccess.open(_output.path_join("pixelfx_manifest.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(_manifest, "\t") + "\n")
	SEMANTICS.shutdown()
	print("PET_PIXELFX_BAKE_DONE ", _manifest.effects.size())
	quit(1 if not SEMANTICS.errors.is_empty() else 0)

func _actor_mask() -> Dictionary:
	# Authored quadruped mask supplies contact geometry. Pixels stay transparent.
	# No upstream actor sprite is included in the rendered effects.
	var mask: Array = []
	var pixels: Array = []
	for y in range(44):
		for x in range(64):
			var torso := pow((x - 30.0) / 25.0, 2.0) + pow((y - 19.0) / 10.0, 2.0) < 1.0
			var head := pow((x - 54.0) / 9.0, 2.0) + pow((y - 10.0) / 11.0, 2.0) < 1.0
			var legs := y >= 22 and y < 43 and (x in range(12, 18) or x in range(43, 49))
			var tail := x < 14 and absf(y - (27.0 - x * 0.7)) < 2.5
			mask.append(1 if torso or head or legs or tail else 0)
			pixels.append(0)
	return {
		"mask": {"w": 64, "h": 44, "data": mask}, "pixels": pixels,
		"x": -32, "y": -44, "w": 64, "h": 44, "k": 1,
		"head": [22, -34], "chest": [0, -23],
	}

func _bake(recipe: Dictionary, key: String, phase: String) -> Dictionary:
	var front := Image.create(CELL.x * 8, CELL.y * 4, false, Image.FORMAT_RGBA8)
	var back := Image.create(CELL.x * 8, CELL.y * 4, false, Image.FORMAT_RGBA8)
	var components: Array[Dictionary] = []
	var sources: Array[String] = []
	for definition: Dictionary in recipe.components:
		var source_path := "res://addons/pixelfx/effects/" + String(definition.generator) + ".gd"
		var module = load(source_path).new()
		var options: Dictionary = definition.options.duplicate(true)
		options["actor"] = _actor_mask()
		var component := definition.duplicate(true)
		component["instance"] = FX.new(module, options)
		component["canvas"] = FRAME.new(CANVAS.size.x, CANVAS.size.y, CANVAS.position.x, CANVAS.position.y)
		component.canvas.track_writes = module.has_method("source_module")
		components.append(component)
		sources.append(String(definition.generator))
	for index in range(FRAME_COUNT):
		var time := float(index) / FPS
		var cell_front := Image.create(CELL.x, CELL.y, false, Image.FORMAT_RGBA8)
		var cell_back := Image.create(CELL.x, CELL.y, false, Image.FORMAT_RGBA8)
		for component: Dictionary in components:
			if time < float(component.delay):
				continue
			var instance = component.instance
			var target_time := float(component.start) + (time - float(component.delay)) * float(component.speed)
			instance.update(maxf(0.0, target_time - float(instance.t)))
			var fade_start: float = recipe.get("fade_start", 0.84 if phase == "attack" else 0.45)
			var fade_end: float = recipe.get("fade_end", 31.0 / FPS if phase == "attack" else 0.78)
			var fade := smoothstep(0.0, 0.07 if phase == "attack" else 0.025, time)
			fade *= 1.0 - smoothstep(fade_start, fade_end, time)
			instance.stop_at = instance.t - (1.0 - fade) * 0.3
			_draw_component(component, "back", cell_back)
			_draw_component(component, "front", cell_front)
		if recipe.get("custom", "") == "web":
			_draw_web(cell_back, time, phase == "hit")
		if recipe.get("custom", "") == "wings":
			_draw_wings(cell_front, time)
		if recipe.get("custom", "") in ["pressure", "seal"]:
			_draw_pressure(cell_front, time, recipe.custom == "seal")
		if recipe.get("custom", "") == "roar_cast":
			_draw_pressure(cell_front, time, false, true)
		var destination := Vector2i((index % 8) * CELL.x, (index / 8) * CELL.y)
		front.blit_rect(cell_front, Rect2i(Vector2i.ZERO, CELL), destination)
		back.blit_rect(cell_back, Rect2i(Vector2i.ZERO, CELL), destination)
	var suffix := "_hit" if phase == "hit" else ""
	var front_file := key + suffix + "_atlas.png"
	var back_file := key + suffix + "_back_atlas.png"
	var front_path := _output.path_join(front_file)
	var back_path := _output.path_join(back_file)
	assert(front.save_png(front_path) == OK)
	assert(back.save_png(back_path) == OK)
	print("PET_PIXELFX_BAKED ", key, " ", phase)
	return {
		"role": "caster" if phase == "attack" else "recipient",
		"description": recipe.get("description", "施法者起手与释放"),
		"front": front_file, "back": back_file,
		"generators": sources, "custom": recipe.get("custom", ""),
		"visible_seconds": recipe.get("fade_end", 31.0 / FPS if phase == "attack" else 0.78),
	}

func _draw_component(component: Dictionary, layer: String, target: Image) -> void:
	var frame = component.canvas
	frame.clear()
	component.instance.draw(frame, layer)
	var image: Image = frame.image()
	var zoom := float(component.zoom)
	var stretch: Vector2 = component.stretch
	image.resize(roundi(CANVAS.size.x * zoom * stretch.x),
		roundi(CANVAS.size.y * zoom * stretch.y), Image.INTERPOLATE_NEAREST)
	var offset: Vector2 = component.offset
	var destination := ANCHOR + Vector2i(
		roundi(CANVAS.position.x * zoom * stretch.x + offset.x),
		roundi(CANVAS.position.y * zoom * stretch.y + offset.y))
	target.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), destination)

func _draw_web(target: Image, time: float, hit: bool = false) -> void:
	var frame = FRAME.new(CELL.x, CELL.y, -ANCHOR.x, -ANCHOR.y)
	var painter = PAINTER.new(frame)
	var growth := smoothstep(0.0, 0.12 if hit else 0.3, time)
	var alpha := growth * (1.0 - smoothstep(0.66 if hit else 0.72, 0.94 if hit else 31.0 / FPS, time))
	var color: int = COLORS.hex("#e5d5ff")
	var glow: int = COLORS.hex("#a981e5")
	var radius := 102.0 * growth
	for spoke in range(12):
		var angle := float(spoke) * TAU / 12.0
		var endpoint := Vector2(cos(angle), sin(angle) * 0.4) * radius
		painter.line(0, 0, endpoint.x, endpoint.y, color, alpha * 0.75)
		for ring in range(1, 6):
			var r := radius * float(ring) / 5.0
			var next_angle := angle + TAU / 12.0
			var a := Vector2(cos(angle), sin(angle) * 0.4) * r
			var b := Vector2(cos(next_angle), sin(next_angle) * 0.4) * r
			var midpoint := (a + b) * 0.46
			painter.polyline([[a.x, a.y], [midpoint.x, midpoint.y], [b.x, b.y]], color, alpha * 0.8)
		painter.glow(endpoint.x, endpoint.y, 7, glow, alpha * 0.5)
		painter.dot(endpoint.x, endpoint.y, color, alpha)
	target.blend_rect(frame.image(), Rect2i(Vector2i.ZERO, CELL), Vector2i.ZERO)

func _draw_pressure(target: Image, time: float, seal: bool, cast: bool = false) -> void:
	var frame = FRAME.new(CELL.x, CELL.y, -ANCHOR.x, -ANCHOR.y)
	var painter = PAINTER.new(frame)
	var alpha := smoothstep(0.14, 0.22, time) if cast else smoothstep(0.0, 0.025, time)
	alpha *= 1.0 - smoothstep(0.68 if cast else 0.35, 0.98 if cast else 0.74, time)
	var color: int = COLORS.hex("#ffdf8c" if seal or cast else "#c0b5a2")
	for ring in range(3):
		var expansion := clampf((time - ring * 0.045 - (0.14 if cast else 0.0)) / 0.5, 0.0, 1.0)
		var radius := (10.0 + (70.0 if cast else 46.0) * expansion) if not seal else (42.0 - 18.0 * expansion + ring * 4.0)
		var points: Array = []
		for step in range(49):
			var angle := float(step) * TAU / 48.0
			points.append([cos(angle) * radius + (14 if cast else 0), sin(angle) * radius * 0.65 - 34])
		painter.polyline(points, color, alpha * 0.75)
		painter.glow_ring(14 if cast else 0, -34, radius, 4, color, alpha * 0.14)
	if seal:
		for ray in range(8):
			var angle := float(ray) * TAU / 8.0 + time * 0.7
			var point := Vector2(cos(angle), sin(angle) * 0.6) * 38
			painter.line(point.x * 0.72, point.y * 0.72 - 34, point.x, point.y - 34, color, alpha)
	target.blend_rect(frame.image(), Rect2i(Vector2i.ZERO, CELL), Vector2i.ZERO)

func _draw_wings(target: Image, time: float) -> void:
	var frame = FRAME.new(CELL.x, CELL.y, -ANCHOR.x, -ANCHOR.y)
	var painter = PAINTER.new(frame)
	var spread := smoothstep(0.0, 0.22, time)
	var alpha := spread * (1.0 - smoothstep(0.48, 0.96, time))
	var gold: int = COLORS.hex("#ffd789")
	var white: int = COLORS.hex("#fff9dd")
	for side in [-1.0, 1.0]:
		for feather in range(8):
			var u := float(feather) / 7.0
			var tip := Vector2(side * (25.0 + 81.0 * u) * spread,
				-42.0 - sin(u * PI * 0.8) * 64.0 * spread)
			var root := Vector2(side * 6.0, -24.0)
			var middle := root.lerp(tip, 0.65) + Vector2(0, -16 * spread)
			painter.glow_line(root.x, root.y, tip.x, tip.y, 5.0, gold, alpha * 0.28)
			painter.poly([[root.x, root.y], [middle.x - side * 5, middle.y],
				[tip.x, tip.y], [middle.x + side * 3, middle.y + 9]], gold, alpha * 0.9)
			painter.line(middle.x, middle.y, tip.x, tip.y, white, alpha)
	target.blend_rect(frame.image(), Rect2i(Vector2i.ZERO, CELL), Vector2i.ZERO)
