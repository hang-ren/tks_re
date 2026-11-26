extends Node
## A23 核对（含台账纠正）：WarData 字节偏移 70 的真实语义。
##
## 台账原记：「旧键 `enemy_lv`（偏移 70）是原版阵营 9DF761，不是等级」。
##
## 复核结论：**「阵营」不成立。** `DAT_009df761` 是按战斗单位索引的 **byte**
## 数组，初始化与消费都是移动值语义：
##   - `4307CC:00430B6A` `MOV byte [EDX],0x64` → 写 **100**（满值）
##   - `431094:60`       `(&DAT_009df761)[local_8] = 0x14` → 写 **20**
##   - `43292C`/`434510`/`431E70` 均以 `== 'd'(100)` 判定，满 100 才走后续分支
##
## WarData.dat 物理布局：219 条 × 498 字节；偏移 70 的字节分布为
## {0:181, 20:37, 9:1}，与「等级」不符（等级不会 181 条全 0），
## 与"按难度档赋 20 或 100、未初始化留 0"的移动值语义一致。
##
## 本探针锁住"偏移 70 不是阵营"，避免再次被误读。文件路径用工作区绝对路径，
## 因为 WarData.dat 未复制到 reference/data。

## 工作区根由 engine 的 res:// 推出（res:// = <root>/game）。
const UID_WORKSPACE_HINT := "WarData.dat"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A23_WARDATA_OFFSET70 ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var wardata := _as_array(_load_json("res://assets/data/wardata.json"))
	_check("wardata_loaded", wardata.size() > 0)
	_check("wardata_record_count", wardata.size(), 219)

	# 1) JSON 侧：enemy_lv 是 18 槽数组，不是单值等级。
	var first: Dictionary = wardata[0] if wardata.size() > 0 else {}
	var lv = first.get("enemy_lv")
	_check("enemy_lv_is_array", lv is Array)
	_check("enemy_lv_has_18_slots", (lv as Array).size() if lv is Array else -1, 18)

	# 2) 原始文件 219 × 498。
	# WarData.dat 属于参考样本，仓库未提供时只跳过原始字节核对（上面的 JSON 断言仍然有效）。
	var raw := _read_wardata_raw()
	if raw.size() == 0:
		print("[note] WarData.dat 不存在，跳过原始字节核对")
		return
	_check("wardata_raw_present", raw.size() > 0)
	_check("wardata_raw_is_219x498", raw.size(), 219 * 498)

	# 3) 偏移 70 的分布：绝大多数为 0，档位很少 —— 不符合等级语义。
	var counts := {}
	for i in int(raw.size() / 498):
		var v := int(raw[i * 498 + 70])
		counts[v] = int(counts.get(v, 0)) + 1
	_check("offset70_mostly_zero", int(counts.get(0, 0)) > 100)
	_check("offset70_distinct_values_le_3", counts.size() <= 3)
	_check("offset70_zero_count_is_181", int(counts.get(0, 0)), 181)

## 优先读参考样本 ../reference/data/，其次回落到工作区 source/；路径由 res:// 的上一级推出。
func _read_wardata_raw() -> PackedByteArray:
	var candidates := [
		"reference/data/WarData.dat",
		"../source/真三国群侠传/WarData.dat",
		"../../source/真三国群侠传/WarData.dat",
	]
	for rel in candidates:
		var abs_path := ProjectSettings.globalize_path("res://" + rel)
		if FileAccess.file_exists(abs_path):
			return FileAccess.get_file_as_bytes(abs_path)
	return PackedByteArray()

func _as_array(v: Variant) -> Array:
	return v if v is Array else []

func _load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
