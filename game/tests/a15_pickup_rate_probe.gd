extends Node
## A15 核对：特殊物品获得率。
##
## 台账候选（2013 说明）：特殊物品「最高 97%」获得率缺陷。
##
## 原版依据：`tkmat` 中 type=110 的拾取实体只保存 3 组
## `(item_min, item_max, quantity_min, quantity_max)`，位于 raw[53..64]，
## **没有任何概率/获得率字段**。原版脚本用 `Attribute(-1,11,n)` 直接递增
## 特殊物品计数，`GetItem` 由 type=110 的拾取逻辑执行。
##
## 因此不存在可被"97%"描述的概率判定：获得率恒为 100%，数量固定。
## 2013 说明所述缺陷在原版数据里没有对应载体。
##
## 本探针固化两条可证伪事实：
##   1) type=110 记录无概率类字段。
##   2) 全部拾取实体的 3 组字段都是 min==max（无随机区间），且只用第 1 组。

const MAT_PATH := "res://assets/data/tkmat.json"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A15_PICKUP_RATE_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var rows := _load_mat()
	_check("tkmat_loaded", rows.size() > 0)
	var pickups: Array = []
	for r in rows:
		if int(r.get("type", 0)) == 110:
			pickups.append(r)
	_check("pickup_entities_present", pickups.size() > 0)

	# 1) 无概率字段。
	var prob_keys := ["prob", "rate", "percent", "chance", "drop_prob", "drop_rate"]
	var with_prob := 0
	for r in pickups:
		for k in prob_keys:
			if r.has(k):
				with_prob += 1
				break
	_check("no_probability_field_on_pickups", with_prob, 0)

	# 2) 三组字段全部 min==max，且只用第一组。
	var ranged := 0
	var multi_group := 0
	var with_payload := 0
	for r in pickups:
		var raw: Array = r.get("raw", [])
		if raw.size() < 65:
			continue
		var active := 0
		for group in 3:
			var base := 53 + group * 4
			if int(raw[base]) <= 0:
				continue
			active += 1
			if int(raw[base]) != int(raw[base + 1]):
				ranged += 1
			if int(raw[base + 2]) != int(raw[base + 3]):
				ranged += 1
		if active > 0:
			with_payload += 1
		if active > 1:
			multi_group += 1
	_check("pickups_have_payload", with_payload > 0)
	_check("no_random_item_range", ranged, 0)
	_check("only_first_group_used", multi_group, 0)

	# 3) EntityRecord.pickup_groups() 与 raw 偏移一致（53 + group*4）。
	var src := FileAccess.get_file_as_string(
		"res://features/world/map/entity/EntityRecord.gd")
	_check("record_maps_groups_at_53", src.contains("53 + group * 4"))

func _load_mat() -> Array:
	var f := FileAccess.open(MAT_PATH, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Array else []

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
