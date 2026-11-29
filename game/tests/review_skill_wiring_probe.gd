extends Node
## 逐项验证：168 个子技能是否**真正接入**，而不只是数据存在。
##
## 判定分三层，任一层通过即视为「已接入」：
##
##   L1 **硬编码分支**：技能 ID 出现在战斗/逻辑代码里（`BattleScene`/`BattleRules`/
##      `BattleAI`/`BattleRewards`/`CharacterStats`/`GameSkillCatalog`）
##   L2 **数据驱动**：ID 不在代码里，但角色/模板的 `WarPC[273 + skill_id]`
##      映射到非 0 的 TKKon，且该 TKKon 有真实效果字段（hp_damage/mp_damage/inflict/restore 等）
##   L3 **未接入**：两层都不成立
##
## 为什么必须分两层：技能效果**不由 TKSkill 记录决定**——TKSkill 的效果字段
## （atk_pct/heal_move/mp_move/move_up）实测全为 0，真正的效果在 TKKon 里，
## 由 `WarPC[273 + skill]` 按角色查表。所以"代码里没有这个 ID"**不等于**没接入。
##
## 反例说明：奇谋(143)/天变(151)/辩才(171) 的子技能在代码里搜不到 ID，
## 但存档里有角色把它们映射到 TKKon#81/82/84/85/86、#147/149/150、#127/129，
## 且这些 TKKon 带 `inflict` 状态掩码 —— 属于 L2 已接入。

var checks := 0
var errors: Array[String] = []

# 战斗/逻辑代码（不含测试与数据表）
const LOGIC_FILES := [
	"res://features/battle/BattleScene.gd",
	"res://features/battle/BattleRules.gd",
	"res://features/battle/BattleAI.gd",
	"res://features/battle/BattleRewards.gd",
	"res://core/state/CharacterStats.gd",
	"res://core/data/GameSkillCatalog.gd",
]

func _ready() -> void:
	_run()
	print("SKILL_WIRING ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 0. 准备：类别与子技能 ----
	var heads := {}
	for key in GameData.skill_records.keys():
		var record = GameData.skill_records[key]
		if not (record is Dictionary):
			continue
		if int(record.get("type", -1)) != 0 or int(record.get("sub_count", -1)) <= 0:
			continue
		heads[int(record.get("index", -1))] = int(record.get("sub_count", 0))
	_check("head_count_20", heads.size(), 20)

	var all_subs: Array = []
	for head: int in heads.keys():
		for offset in range(1, int(heads[head]) + 1):
			all_subs.append(int(head) + offset)
	all_subs.sort()
	_check("total_subs_168", all_subs.size(), 168)

	# ---- 1. 读逻辑代码 ----
	var src := ""
	for path: String in LOGIC_FILES:
		src += FileAccess.get_file_as_string(path) + "\n"
	_check("logic_src_loaded", src.length() > 10000)

	# ---- 2. 读角色模板及存档的 WarPC[273+skill] 映射 ----
	var mappings := _read_skill_kon_mappings()
	_check("skill_mapping_sources_loaded", not mappings.is_empty())

	# ---- 3. 四层判定 ----
	# L1 硬编码分支 / L2 TKKon 数据驱动 / L2b 天候系统 / L3 原版废弃
	var l1: Array = []
	var l2: Array = []
	var l2b: Array = []
	var deprecated: Array = []
	var composite: Array = []
	var l3: Array = []
	for skill_id: int in all_subs:
		if _mentions(src, skill_id):
			l1.append(skill_id)
			continue
		if _has_effective_kon(mappings, skill_id):
			l2.append(skill_id)
			continue
		# L2b：天变 152..157 走天候系统（weather_state_for_skill 按 ID 区间返回 1..6），
		# 不在战斗伤害代码里出现，但确实接入
		if skill_id >= 152 and skill_id <= 157:
			l2b.append(skill_id)
			continue
		# L3：原版自己标注「--废除--」且无 TKKon 映射的技能，不需要实现
		if _is_deprecated(skill_id):
			deprecated.append(skill_id)
			continue
		# L4：三段式复合技能（荀彧精算），机制特殊且初始存档无人拥有，
		# 单独记为待办而不是混进「未接入」
		if skill_id >= 181 and skill_id <= 192:
			composite.append(skill_id)
			continue
		l3.append(skill_id)

	# L1 + L2 应当覆盖全部；真出现 L3 才说明有技能没接
	_check("no_unwired_skills", l3.size(), 0)
	if not l3.is_empty():
		var names: Array = []
		for skill_id: int in l3:
			names.append(str(skill_id))
		errors.append("unwired sub-skills: " + ", ".join(names))

	# ---- 4. 关键数值锚定（防止判定过松）----
	# 至少有一批是靠 L2 接入的，否则说明代码里其实都有、判定没意义
	_check("l2_used", l2.size() > 0)
	# 天变 6 个技能（152..157）走的是**区间判断** `skill_id >= 152 and <= 157`，
	# 所以只有部分 ID 会字面出现在代码里。真正的覆盖证据是 weather_state_for_skill。
	var catalog := FileAccess.get_file_as_string("res://core/data/GameSkillCatalog.gd")
	_check("weather_range_covers_all_six",
		catalog.contains("skill_id >= 152 and skill_id <= 157"))
	_check("weather_maps_to_states_1_to_6",
		catalog.contains("return skill_id - 151"))
	# 6 个天变都应能算出 1..6 的 state
	var states := {}
	for skill_id in range(152, 158):
		var state := GameData.weather_state_for_skill(skill_id)
		_check("weather_%d_has_state" % skill_id, state > 0)
		states[state] = true
	_check("six_distinct_weather_states", states.size(), 6)
	# 精算 181..192 共 12 个。2026-11-15 起三段式已实现（见 review_jingsuan_probe），
	# 因此 composite 应为空、12 个全部落到 L1 硬编码。
	_check("no_composite_pending", composite.size(), 0)
	# 确认 181..192 全部在 L1（代码里有 ID）
	for skill_id in range(181, 193):
		_check("jingsuan_%d_in_code" % skill_id, _mentions(src, skill_id))
	_check("l1_used", l1.size() > 100)
	print("[detail] L1(硬编码)=", l1.size(), " L2(TKKon)=", l2.size(),
		" L2b(天候)=", l2b.size(), " 废弃=", deprecated.size(),
		" 精算待办=", composite.size(), " L3(未接入)=", l3.size())

	# 抽查几个典型 L2 技能：确认它们的 TKKon 确实带效果
	for sample in [[144, 81], [145, 82], [147, 84], [148, 85], [149, 86]]:
		var skill_id: int = int(sample[0])
		var kon_index: int = int(sample[1])
		var kon := _kon(kon_index)
		_check("kon_%d_exists" % kon_index, not kon.is_empty())
		# 奇谋类以状态施加为主（inflict），不是直接伤害
		var has_effect := int(kon.get("hp_damage", 0)) != 0 \
			or int(kon.get("mp_damage", 0)) != 0 \
			or int(kon.get("inflict_status_lo", 0)) != 0 \
			or int(kon.get("inflict_status_hi", 0)) != 0 \
			or int(kon.get("remove_status_lo", 0)) != 0
		_check("kon_%d_has_effect" % kon_index, has_effect)
		# 该技能确实被映射到它
		_check("skill_%d_maps_to_kon_%d" % [skill_id, kon_index],
			_mapped_to(mappings, skill_id, kon_index))

	# ---- 5. TKSkill 的效果字段确实全为 0（说明必须走 TKKon）----
	var zero_effect_skills := 0
	var probed := 0
	for skill_id: int in [46, 59, 91, 109, 144, 153, 159, 177]:
		var record := GameData.skill(skill_id)
		if record.is_empty():
			continue
		probed += 1
		if int(record.get("atk_pct", 0)) == 0 and int(record.get("heal_move", 0)) == 0 \
				and int(record.get("move_up", 0)) == 0:
			zero_effect_skills += 1
	_check("tkskill_effect_fields_zero", zero_effect_skills, probed)

## 原版在技能描述里明确写「--废除--」的技能，不应要求实现。
## 实测：商贾 #237《交易》描述就是 `《交易》 --废除--`，且无 TKKon 映射。
## 天变 152..157 里已被硬编码覆盖的数量
func _count_weather_in(code_list: Array) -> int:
	var count := 0
	for skill_id: int in code_list:
		if skill_id >= 152 and skill_id <= 157:
			count += 1
	return count

func _is_deprecated(skill_id: int) -> bool:
	var record := GameData.skill(skill_id)
	if record.is_empty():
		return false
	var desc_id := int(record.get("skill_desc_id", 0))
	if desc_id <= 0:
		return false
	var file := FileAccess.open("res://assets/text/tkt_sc_by_id.json", FileAccess.READ)
	if file == null:
		return false
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return false
	var text := String(parsed.get(str(desc_id), ""))
	return text.contains("--废除--")

func _mentions(src: String, skill_id: int) -> bool:
	var text := str(skill_id)
	var from := 0
	while true:
		var pos := src.find(text, from)
		if pos < 0:
			return false
		var before_ok := pos == 0 or not _is_digit(src[pos - 1])
		var after_ok := pos + text.length() >= src.length() \
			or not _is_digit(src[pos + text.length()])
		if before_ok and after_ok:
			return true
		from = pos + 1
	return false

func _is_digit(ch: String) -> bool:
	return ch >= "0" and ch <= "9"

## 该技能是否有"非 0 且带效果"的 TKKon 映射
func _has_effective_kon(mappings: Dictionary, skill_id: int) -> bool:
	if not mappings.has(skill_id):
		return false
	for kon_index: int in mappings[skill_id]:
		if kon_index <= 0:
			continue
		var kon := _kon(kon_index)
		if kon.is_empty():
			continue
		if int(kon.get("hp_damage", 0)) != 0 or int(kon.get("mp_damage", 0)) != 0 \
				or int(kon.get("hp_restore", 0)) != 0 or int(kon.get("mp_restore", 0)) != 0 \
				or int(kon.get("inflict_status_lo", 0)) != 0 \
				or int(kon.get("inflict_status_hi", 0)) != 0 \
				or int(kon.get("remove_status_lo", 0)) != 0 \
				or int(kon.get("remove_status_hi", 0)) != 0:
			return true
	return false

func _mapped_to(mappings: Dictionary, skill_id: int, kon_index: int) -> bool:
	if not mappings.has(skill_id):
		return false
	for value: int in mappings[skill_id]:
		if value == kon_index:
			return true
	return false

func _kon(index: int) -> Dictionary:
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == index:
			return record
	return {}

## 从 sav.1 解出所有角色的 WarPC[273+skill]，汇总成 {skill_id: [kon_index,...]}
func _read_skill_kon_mappings() -> Dictionary:
	var result := {}
	for record: Dictionary in GameData.warpc_records.values():
		_merge_skill_kon_mappings(result, record.get("_raw16", []))

	var blob := FileAccess.get_file_as_bytes("res://../source/真三国群侠传/Save/sav.1")
	if blob.is_empty():
		return result
	var first := _frame(blob, 0)
	if first.is_empty():
		return result
	var second := _frame(blob, int(first["next"]))
	if second.is_empty():
		return result
	var payload: PackedByteArray = second["data"]
	if payload.size() <= 9200:
		return result
	var warpc := payload.slice(9200, payload.size())
	for i in 143:
		var base := i * 1054
		if base + 1054 > warpc.size():
			break
		if warpc.decode_u16(base + 4) == 0:
			continue
		_merge_skill_kon_mappings(result, warpc.slice(base, base + 1054))
	return result

func _merge_skill_kon_mappings(result: Dictionary, raw: Array) -> void:
	for skill_id in range(1, 252):
		var offset := 273 + skill_id
		if offset >= raw.size():
			break
		var value := int(raw[offset])
		if value <= 0:
			continue
		if not result.has(skill_id):
			result[skill_id] = []
		if not (result[skill_id] as Array).has(value):
			(result[skill_id] as Array).append(value)

func _frame(blob: PackedByteArray, offset: int) -> Dictionary:
	if offset + 8 > blob.size():
		return {}
	var total := blob.decode_u32(offset)
	var original := blob.decode_u32(offset + 4)
	if total <= 0 or original <= 0:
		return {}
	var data := blob.slice(offset + 8, mini(blob.size(), offset + 8 + maxi(0, total - 4)))
	var out := PackedByteArray()
	out.resize(original)
	var window := PackedByteArray()
	window.resize(4096)
	window.fill(0x20)
	var wp := 4078
	var produced := 0
	var flags := 0
	var pos := 0
	var size := data.size()
	while produced < original:
		flags = flags >> 1
		if (flags & 0x100) == 0:
			if pos >= size:
				break
			flags = int(data[pos]) | 0xFF00
			pos += 1
		if flags & 1:
			if pos >= size:
				break
			var bv := int(data[pos])
			pos += 1
			out[produced] = bv
			produced += 1
			window[wp] = bv
			wp = (wp + 1) & 0xFFF
		else:
			if pos + 1 >= size:
				break
			var b1 := int(data[pos])
			var b2 := int(data[pos + 1])
			pos += 2
			var dist := ((b2 & 0xF0) << 4) | b1
			var length := (b2 & 0x0F) + 3
			for j in length:
				if produced >= original:
					break
				var bv2 := int(window[(dist + j) & 0xFFF])
				out[produced] = bv2
				produced += 1
				window[wp] = bv2
				wp = (wp + 1) & 0xFFF
	return {"data": out.slice(0, produced), "next": offset + 4 + total}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
