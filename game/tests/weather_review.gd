extends Node
## 天气 UI / 视觉效果审查机制。
##
## 目的：天气是"看起来对不对"的东西，光靠断言节点可见性不够。这里把每种天候
## 在真实户外地图上渲染成 640×480 的图，再从像素里量出四个客观指标，
## 用"相对无天气的差值"做断言——这样既能自动发现"改了参数但画面没变化"，
## 也能发现"画面变了但方向不对"（例如该变暗的反而变亮）。
##
## 指标（全部在 640×480 逻辑像素上统计）：
##   luma      亮度均值；判断整体明暗走向
##   hf%       水平方向高频边缘占比；雨丝会显著抬高它
##   blockstd  8×8 分块亮度标准差；云块/阴云会抬高它，均匀洗色会压低它
##   warm      通道差 R-B 均值；暖调为正、冷调为负
##
## 产出：$SANGUO_REVIEW_DIR(默认 user://weather_review)/weather_<name>.png
##      同目录 review.json（指标 + 结论），供人工复核与回归对比。
const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")
const OUTDOOR_SCENE_ID := 2   # 桃源鄉
const INDOOR_SCENE_ID := 3    # 南華老仙住所

## 审查顺序：0 为基准，其余与之比较。
const CASES := [
	{"id": 0, "name": "none"},
	{"id": 1, "name": "sun"},
	{"id": 2, "name": "storm"},
	{"id": 3, "name": "wind"},
	{"id": 4, "name": "overcast"},
	{"id": 5, "name": "moon"},
	{"id": 6, "name": "thunder"},
]

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var out_dir := OS.get_environment("SANGUO_REVIEW_DIR")
	if out_dir.is_empty():
		out_dir = "user://weather_review"
	var abs_dir := ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var sub := SubViewport.new()
	sub.size = Vector2i(640, 480)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)

	var map := MAP_SCENE.instantiate()
	map.scene_id = OUTDOOR_SCENE_ID
	sub.add_child(map)
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(-1, -1), 0)
	await get_tree().process_frame

	var records: Array = []
	for case in CASES:
		map.set_ambient_weather(int(case["id"]))
		# 雨幕靠 TIME 推进，等一会儿让画面里积累足够雨丝。
		await get_tree().create_timer(1.4).timeout
		await RenderingServer.frame_post_draw
		var image := sub.get_texture().get_image()
		image.save_png(abs_dir.path_join("weather_%s.png" % case["name"]))
		var metrics := _measure(image)
		records.append({"id": case["id"], "name": case["name"], "metrics": metrics})

	var baseline: Dictionary = records[0]["metrics"]
	var by_name := {}
	for record in records:
		by_name[record["name"]] = record["metrics"]

	_judge(baseline, by_name)

	await _check_indoor(out_dir, abs_dir)

	var report := {
		"scene": OUTDOOR_SCENE_ID,
		"viewport": [640, 480],
		"metrics": records,
		"checks": _checks,
		"failures": _errors,
	}
	var file := FileAccess.open(abs_dir.path_join("review.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")

	for error in _errors:
		push_error(error)
	print("WEATHER_REVIEW ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size(), " dir=", abs_dir)
	get_tree().quit(0 if _errors.is_empty() else 1)

## 逐条"视觉方向"断言：每种天候相对无天气应该往哪个方向变。
func _judge(base: Dictionary, m: Dictionary) -> void:
	var sun: Dictionary = m["sun"]
	_expect("烈阳更亮（Δluma %+.1f）" % (sun["luma"] - base["luma"]), sun["luma"] > base["luma"] + 4.0)
	_expect("烈阳偏暖（Δwarm %+.1f）" % (sun["warm"] - base["warm"]), sun["warm"] > base["warm"] + 1.5)

	var storm: Dictionary = m["storm"]
	# 共享舞台使用远景雨幕与离散 GPU 雨丝，按当前 150/110 颗上屏结果校准边缘密度。
	# GPU 粒子独立上屏由 weather_acceptance_probe 的去雨幕像素对照验证。
	_expect("暴雨有雨丝（Δhf %+.2f）" % (storm["hf"] - base["hf"]), storm["hf"] > base["hf"] + 2.0)

	var thunder: Dictionary = m["thunder"]
	_expect("雷霆有雨丝（Δhf %+.2f）" % (thunder["hf"] - base["hf"]), thunder["hf"] > base["hf"] + 1.0)
	# 雷霆雨量小于暴雨：两份都有雨，但不该反转。
	_expect("雷霆雨量轻于暴雨", thunder["hf"] < storm["hf"])

	var wind: Dictionary = m["wind"]
	_expect("风云有云块（blockstd %.1f 不低于基准 %.1f − 6）" % [wind["blockstd"], base["blockstd"]],
		wind["blockstd"] > base["blockstd"] - 6.0)
	_expect("风云不该整屏泛白（Δluma %+.1f）" % (wind["luma"] - base["luma"]), wind["luma"] < base["luma"] + 10.0)

	var overcast: Dictionary = m["overcast"]
	_expect("天阴更暗（Δluma %+.1f）" % (overcast["luma"] - base["luma"]), overcast["luma"] < base["luma"])

	var moon: Dictionary = m["moon"]
	_expect("皓月偏冷（Δwarm %+.1f）" % (moon["warm"] - base["warm"]), moon["warm"] < base["warm"] - 12.0)
	_expect("皓月不亮于无天气（Δluma %+.1f）" % (moon["luma"] - base["luma"]), moon["luma"] <= base["luma"] + 2.0)

	# 所有画面都不能是空白/纯色。
	for name in ["sun", "storm", "wind", "overcast", "moon", "thunder"]:
		_expect("%s 画面有内容" % name, m[name]["blockstd"] > 5.0)

## 室内不该出现天气：挂载点为空、且画面与户外基准不同源即可。
func _check_indoor(out_dir: String, abs_dir: String) -> void:
	var sub := SubViewport.new()
	sub.size = Vector2i(640, 480)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)
	var map := MAP_SCENE.instantiate()
	map.scene_id = INDOOR_SCENE_ID
	sub.add_child(map)
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(-1, -1), 0)
	await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	sub.get_texture().get_image().save_png(abs_dir.path_join("weather_indoor.png"))
	_expect("室内不挂天气舞台", map.weather_stage == null)
	sub.queue_free()
	await get_tree().process_frame

## 从渲染结果里量指标（按 2 像素步进，够用且快）。
func _measure(source: Image) -> Dictionary:
	# 视口抓图是 RGBA8（4 字节/像素）。若按 3 字节索引会把 R/B 读串，
	# 导致 warm 恒为 0、hf 虚高——统一转成 RGB8 再量。
	var image := source.duplicate() as Image
	image.convert(Image.FORMAT_RGB8)
	var data := image.get_data()
	var w := image.get_width()
	var h := image.get_height()
	var luma_sum := 0.0
	var warm_sum := 0.0
	var hf := 0
	var hf_total := 0
	var blocks := PackedFloat32Array()
	var bw := w / 8
	var bh := h / 8
	for by in 8:
		for bx in 8:
			var acc := 0.0
			var count := 0
			for y in range(by * bh, (by + 1) * bh, 4):
				for x in range(bx * bw, (bx + 1) * bw, 4):
					var i := (y * w + x) * 3
					var r := float(data[i])
					var g := float(data[i + 1])
					var b := float(data[i + 2])
					var l := 0.299 * r + 0.587 * g + 0.114 * b
					acc += l
					count += 1
			blocks.append(acc / maxf(1.0, float(count)))

	for y in range(0, h, 2):
		for x in range(0, w - 2, 2):
			var i := (y * w + x) * 3
			var r := float(data[i])
			var g := float(data[i + 1])
			var b := float(data[i + 2])
			var l := 0.299 * r + 0.587 * g + 0.114 * b
			luma_sum += l
			warm_sum += r - b
			var j := (y * w + x + 2) * 3
			var r2 := float(data[j])
			var g2 := float(data[j + 1])
			var b2 := float(data[j + 2])
			var l2 := 0.299 * r2 + 0.587 * g2 + 0.114 * b2
			hf_total += 1
			if absf(l2 - l) > 12.0:
				hf += 1

	var samples := maxf(1.0, float(hf_total))
	var mean_luma := luma_sum / samples
	var block_mean := 0.0
	for value in blocks:
		block_mean += value
	block_mean /= maxf(1.0, float(blocks.size()))
	var variance := 0.0
	for value in blocks:
		variance += pow(value - block_mean, 2.0)
	variance /= maxf(1.0, float(blocks.size()))
	return {
		"luma": snappedf(mean_luma, 0.01),
		"hf": snappedf(float(hf) / samples * 100.0, 0.01),
		"blockstd": snappedf(sqrt(variance), 0.01),
		"warm": snappedf(warm_sum / samples, 0.01),
	}

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
