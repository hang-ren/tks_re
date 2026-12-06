class_name GameSkillCatalog
extends RefCounted
## 原版技能、角色战斗记录与动作映射；不依赖场景树或运行时状态。

var skill_records: Dictionary = {}
var warpc_records: Dictionary = {}
var tkkon_records: Array = []
var tkact_records: Array = []

const SKILL_GROUP_HEADS := [0, 10, 21, 32, 43, 69, 83, 100, 107, 143, 151, 158, 171, 180, 193, 209, 223, 233, 241, 248]

const SKILL_PAGE_BY_HEAD := {
	0: 0, 10: 1, 21: 2, 32: 3,
	43: 0, 69: 0, 83: 2, 100: 0, 107: 0, 143: 2, 151: 3,
	158: 3, 171: 2, 180: 2, 193: 3, 209: 1, 223: 1, 233: 2,
	241: 2, 248: 2,
}

const CAPTURE_SKILL := {
	"index": 344,
	"type": 0,
	"jp_cost": 300,
	"sub_count": 0,
	"mp_cost": 0,
	"atk_type": 0,
	"timing": 0,
	"skill_text_id": 0,
	"skill_desc_id": 0,
}

func skill(skill_id: int) -> Dictionary:
	if skill_id == 344:
		return CAPTURE_SKILL
	return skill_records.get(skill_id, {})

func warpc(character_id: int) -> Dictionary:
	return warpc_records.get(character_id, {})

## 原版 WarPC[273 + skill_id] 存该角色使用该技能时的 TKKon 索引；
## 敌方记录用它决定会哪些技能（sub_435D68 的 AI 技能选择）。
func unit_skills(character_id: int) -> Array:
	var record := warpc(character_id)
	if record.is_empty():
		return []
	var raw: Array = record.get("_raw16", [])
	var result: Array = []
	for skill_id in range(0, 254):
		var idx := 273 + skill_id
		if idx >= raw.size():
			break
		if int(raw[idx]) <= 0:
			continue
		var skill := skill_record(skill_id)
		if skill.is_empty():
			continue
		if int(skill.get("type", 0)) == 1:
			continue
		if int(skill.get("mp_cost", 0)) <= 0:
			continue
		result.append(skill_id)
	return result

func skill_record(skill_id: int) -> Dictionary:
	if skill_id == 344:
		return CAPTURE_SKILL
	return skill_records.get(skill_id, {})

## 读取一条完整 TKAct 动作记录，保留方向表、图层槽位和推进字段。
## type=1 图层绑定 Aa.jvg；type=2/3 绑定 Af.jvg；type=4/5 只作锚点/结束标记。
func tkact_action(tkact_id: int) -> Dictionary:
	if tkact_id < 0 or tkact_id >= tkact_records.size():
		return {}
	var act: Dictionary = tkact_records[tkact_id]
	var param16: Array = act.get("param16", [])
	var dirs: Array = act.get("dirs", []).duplicate(true)
	# 原始76/170的左上序重复slot4，遗漏唯一角色层slot1；只修已核对的原始行。
	if tkact_id in [76, 170] and dirs.size() == 4 \
			and PackedInt32Array(dirs[3]) == PackedInt32Array([3, 4, 5, 4, 2, 0, 0, 0]):
		dirs[3][3] = 1
	var layers: Array = []
	for slot_index in range(8):
		var raw: Array = act.get("layers", [])[slot_index] if slot_index < act.get("layers", []).size() else []
		if raw.size() < 20:
			continue
		var layer_type := int(raw[0])
		if layer_type <= 0:
			continue
		layers.append({
			"slot": slot_index + 1,
			"type": layer_type,
			"block": int(raw[1]),
			"direction_mode": int(raw[2]),
			"x_offsets": raw.slice(3, 7),
			"y_offsets": raw.slice(7, 11),
			"blend_mode": int(raw[11]),
			"blend_param": int(raw[12]),
			"blend_param_step": int(raw[13]),
			"dir_frame_offset": int(raw[16]),
			"first_frame": int(raw[17]),
			"last_frame": int(raw[18]),
			"loop_behavior": int(raw[19]),
			"tick_interval": maxi(1, int(raw[21])) if raw.size() > 21 else 1,
			"start_delay": maxi(0, int(raw[22])) if raw.size() > 22 else 0,
			# sub_4434BC 在每次达到 tick_interval 后按该方向推进值更新帧。
			# 文件字段 24 是运行时方向槽，原始记录通常为 0，需按首/末帧推导。
			"frame_direction": int(raw[24]) if raw.size() > 24 else 0,
			"move_mode": int(raw[25]) if raw.size() > 25 else 0,
			"step_value": int(raw[26]) if raw.size() > 26 else 0,
			"step_delta": int(raw[27]) if raw.size() > 27 else 0,
		})
	return {
		"tkact": tkact_id,
		"dirs": dirs,
		"param16": param16,
		"total_frames": int(param16[2]) if param16.size() > 2 else 0,
		"event_frames": param16.slice(4, 12) if param16.size() >= 12 else [],
		"layers": layers,
	}

## TKAct 记录本身不带 exec_flags（它在 TKKon 上），但渲染时要靠这一位决定
## 是否保留 Awt 待机层。`004434bc.asm:00444136-00444147`：
##   CMP 单位==出招单位 → TEST byte[0x9d6c4e],0x1 → JZ 跳过 Awt。
## `9D6C4E` 就是该 TKKon 的 exec_flags 低字节。数据自洽（零例外）：
## 650 条 TKKon 里 exec_flags&1==1 的 59 条**全部没有 type=1 层**；
## 反过来 548 条有 type=1 层的**全部 bit0=0**（另 8 条是完全没有层的空动作）。
func _kon_exec_flags(kon: Dictionary) -> int:
	return int(kon.get("exec_flags", 0))

## 原版 sub_4434BC 对 TKAct[4..11] 的事件帧统计。
## 只有严格递增、且小于动作总帧数的有效前缀会计入分段数。
func action_event_frames(action: Dictionary) -> Array:
	var total_frames := int(action.get("total_frames", 0))
	if total_frames <= 0:
		return []
	var raw_events: Array = action.get("event_frames", [])
	var events: Array = []
	var previous := -1
	for raw_value in raw_events:
		if events.size() >= 8:
			break
		var tick := int(raw_value)
		if tick < 0 or tick >= total_frames or tick <= previous:
			break
		events.append(tick)
		previous = tick
	return events

## 复刻 4400DC 的剩余伤害分段算法：当前段按剩余值与剩余段数向上取整，
## 再从剩余值中扣除。40/3 会得到 14、13、13，41/3 会得到 14、14、13。
func split_action_damage(total_damage: int, segment_count: int) -> Array:
	if segment_count <= 1:
		return [total_damage]
	var parts: Array = []
	var remaining := total_damage
	for index in segment_count:
		var remaining_segments := segment_count - index
		var part := int(ceil(float(remaining) / float(remaining_segments)))
		parts.append(part)
		remaining -= part
	return parts

## 原版普通攻击动作：WarPC[525] -> TKKon[tkact_id] -> TKAct。
## 保留兼容字段 block/dir_mode，旧调用方可继续读取首个 type=1 层。
func attack_anim(character_id: int) -> Dictionary:
	var record := warpc(character_id)
	if record.is_empty():
		return {}
	var raw: Array = record.get("_raw16", [])
	if raw.size() <= 525:
		return {}
	var kon_idx := int(raw[525])
	if kon_idx < 0 or kon_idx >= tkkon_records.size():
		return {}
	var tkact_id := int(tkkon_records[kon_idx].get("tkact_id", -1))
	if tkact_id < 0 or tkact_id >= tkact_records.size():
		return {}
	var action := tkact_action(tkact_id)
	if action.is_empty():
		return {}
	action["exec_flags"] = _kon_exec_flags(tkkon_records[kon_idx])
	for layer in action.get("layers", []):
		if int(layer.get("type", 0)) == 1:
			action["block"] = int(layer.get("block", -1))
			action["dir_mode"] = int(layer.get("direction_mode", 0))
			break
	return action

## 原版技能动作：WarPC[273 + skill_id] -> TKKon -> TKAct。
## tkact_id=-1 时继承该角色的普通攻击动作（原版 4434BC 路径）。
func skill_anim(character_id: int, skill_id: int) -> Dictionary:
	var kon := skill_kon(character_id, skill_id)
	if kon.is_empty():
		return attack_anim(character_id)
	var tkact_id := int(kon.get("tkact_id", -1))
	if tkact_id < 0:
		return attack_anim(character_id)
	var action := tkact_action(tkact_id)
	if action.is_empty():
		return attack_anim(character_id)
	action["exec_flags"] = _kon_exec_flags(kon)
	return action

## 原版 WarPC[527*i + 273 + skill] -> TKKon 记录索引。
func skill_kon(character_id: int, skill_id: int) -> Dictionary:
	var record := warpc(character_id)
	if record.is_empty():
		return {}
	var raw: Array = record.get("_raw16", [])
	var idx := 273 + skill_id
	if idx < 0 or idx >= raw.size():
		return {}
	var kon_index := int(raw[idx])
	if kon_index <= 0 or kon_index >= tkkon_records.size():
		return {}
	return tkkon_records[kon_index]

## TKKon[0..5] 拆解（TKKon_字段语义逆向分析报告 §1-3）：
##   exec_mode 高字节 = 攻击距离（<0 自身、0 单格、1-3 近战、>=6 远程），低字节 0=菱形扩散
##   target_param 高字节 = 效果半径（<0 全场、-1 全场、-2 排除中心），低字节 0=扩散
##   target_filter 高字节 = 格子类型（0 全部/1 仅角色/2 仅空地），低字节 = 阵营（0 敌/1 同/2 任意）
func skill_kon_shape(character_id: int, skill_id: int) -> Dictionary:
	return kon_shape(skill_kon(character_id, skill_id))

func kon_shape(kon: Dictionary) -> Dictionary:
	if kon.is_empty():
		return {}
	var exec_mode := int(kon.get("exec_mode", 0))
	var target_param := int(kon.get("target_param", 0))
	var target_filter := int(kon.get("target_filter", 0))
	var range_value := _signed_byte((exec_mode >> 8) & 0xFF)
	var aoe_radius := _signed_byte((target_param >> 8) & 0xFF)
	var cell_type := (target_filter >> 8) & 0xFF
	var faction := target_filter & 0xFF
	return {
		"range": range_value,
		"self_only": range_value < 0,
		"diamond": (exec_mode & 0xFF) == 0,
		"aoe_radius": aoe_radius,
		"whole_field": aoe_radius < 0 and aoe_radius != -2 or aoe_radius == -1,
		"exclude_center": aoe_radius == -2,
		"cell_type": cell_type,
		"faction": faction,
		"hp_damage": int(kon.get("hp_damage", 0)),
		"mp_damage": int(kon.get("mp_damage", 0)),
		"accuracy": int(kon.get("accuracy", 0)),
		"hp_restore": int(kon.get("hp_restore", 0)),
		"mp_restore": int(kon.get("mp_restore", 0)),
		"inflict": (int(kon.get("inflict_status_lo", 0)) & 0xFFFF) | ((int(kon.get("inflict_status_hi", 0)) & 0xFFFF) << 16),
		"cure": (int(kon.get("remove_status_lo", 0)) & 0xFFFF) | ((int(kon.get("remove_status_hi", 0)) & 0xFFFF) << 16),
		"timing_mod": int(kon.get("timing_mod", 0)),
		"exec_flags": int(kon.get("exec_flags", 0)),
	}

func _signed_byte(value: int) -> int:
	return value - 256 if value >= 128 else value

## 技能消耗（金钱/兽元/灵魂/内力）与额外血气代价，原版 TKSkill 78-86 + 136 特判。
func skill_cost(character_id: int, skill_id: int) -> Dictionary:
	var record := skill(skill_id)
	var result := {
		"mp": int(record.get("mp_cost", 0)),
		"gold": int(record.get("cost_gold", 0)),
		"res2": int(record.get("cost_res2", 0)),
		"res3": int(record.get("cost_res3", 0)),
		"hp": 50 if skill_id == 136 else 0,
	}
	return result

## 原版 sub_43E980 的天候归一：TKSkill 152-157 依次对应天候 1..6。
## byte_95294D 的可用取值 1=烈阳 2=暴雨 3=风云 4=天阴 5=皓月 6=雷霆；
## 只有 1/2/4 参与元素伤害翻倍（43E980 §3.3）。
func weather_state_for_skill(skill_id: int) -> int:
	if skill_id >= 152 and skill_id <= 157:
		return skill_id - 151
	return 0

## 被动/移动技能按技能编号的硬编码行为（TKSkill 303-343，语义见 TKT 说明文本）。
## 303-305 近战反击、307-308 远程反击、310 法术反弹、314 先发制人、
## 316 时序回馈、329 有福同享；334 飘浮、335 飙行、337 解除陷阱、
## 336 搜寻宝物、338-340 自愈、341-343 回气。
func skill_passive_effect(skill_id: int) -> Dictionary:
	match skill_id:
		303, 304, 305:
			# 实测 trigger_prob = 30 / 60 / 90，与写死值一致；
			# 改为读字段，避免以后调平衡时漏改。
			return {"kind": "melee_counter", "chance": int(skill(skill_id).get("trigger_prob", 0))}
		306, 307, 308:
			return {"kind": "ranged_counter", "chance": int(skill(skill_id).get("trigger_prob", 0))}
		309, 310, 311:
			return {"kind": "spell_reflect", "chance": int(skill(skill_id).get("trigger_prob", 0))}
		312:
			return {"kind": "first_strike", "range": 12}
		313:
			return {"kind": "first_strike", "range": 9}
		314:
			return {"kind": "first_strike", "range": 6}
		315, 316, 317:
			return {"kind": "timing_gain", "chance": int(skill(skill_id).get("trigger_prob", 0)), "extra": 1}
		327, 328, 329:
			return {"kind": "share_heal", "pct": skill_id * 15 - 4885}
		# 以下四组此前缺失（反应组 6/7/8/10 无实现）。效果语义取自 TKT 描述文本：
		#   #318-320 损伤赔偿：被攻击命中受伤时获得赔偿金
		#   #321-323 环境探索：触发陷阱或取得宝藏时获得经验
		#   #324-326 国色天香：敌人攻击时有几率反让其陷入『迷恋』
		#   #330     国士无双：被敌人「指令技能」指定为目标时该技能自动失效
		318, 319, 320:
			# 数值与原版 `BattleRewards.damage_compensation` 一致：
			# `(1 << (skill_id - 318)) * 10 + 10` → 20 / 30 / 50
			return {"kind": "damage_compensation",
				"gold": (1 << (skill_id - 318)) * 10 + 10}
		321, 322, 323:
			return {
				"kind": "explore_exp",
				"exp": [0, 50, 100, 150][skill_id - 320],
				"jp": [0, 0, 5, 10][skill_id - 320],
			}
		324, 325, 326:
			return {"kind": "charm_attacker",
				"chance": int(skill(skill_id).get("trigger_prob", 0))}
		330:
			return {"kind": "nullify_command"}
		334:
			return {"kind": "float_move", "eva_pct": 10}
		335:
			return {"kind": "extra_move"}
		336:
			return {"kind": "search_treasure"}
		337:
			return {"kind": "disarm_trap"}
		338, 339, 340:
			return {"kind": "move_heal", "pct": int(skill(skill_id).get("heal_move", 0))}
		341, 342, 343:
			return {"kind": "move_mp", "pct": int(skill(skill_id).get("mp_move", 0))}
	return {}

## 422BBC type 2 overwrites one reaction group and its trigger WORD.
func reaction_from_skills(skill_ids: Array, previous_trigger: int = 0) -> Dictionary:
	var result := {"group": 0, "chance": previous_trigger, "skill_id": -1}
	for value in skill_ids:
		var skill_id := int(value)
		var record := skill(skill_id)
		if int(record.get("type", 0)) != 2:
			continue
		if skill_id >= 303:
			result.group = mini(10, (skill_id - 303) / 3 + 1)
		result.chance = int(record.get("trigger_prob", 0))
		result.skill_id = skill_id
	return result

func character_reaction(character: Dictionary) -> Dictionary:
	if character.has("reaction_skill"):
		return {
			"group": int(character.get("reaction_group", 0)),
			"chance": int(character.get("reaction_trigger", 0)),
			"skill_id": int(character.reaction_skill),
		}
	var slots: Array = character.get("skill_slots", [])
	var equipped := slots.slice(2, 6) if character.has("skill_slots") else character.get("passives", [])
	return reaction_from_skills(equipped, int(character.get("reaction_trigger", 0)))

## Equipped passive/movement skills and the single final reaction.
func character_passives(character: Dictionary) -> Array:
	var ids: Array = []
	for slot_skill in character.get("passives", []):
		if int(slot_skill) > 0 and int(skill(int(slot_skill)).get("type", 0)) != 2:
			ids.append(int(slot_skill))
	var reaction := character_reaction(character)
	if int(reaction.group) > 0:
		ids.append(int(reaction.skill_id))
	var effects: Array = []
	for skill_id in ids:
		var effect := skill_passive_effect(skill_id)
		if not effect.is_empty():
			effect["id"] = skill_id
			effects.append(effect)
	return effects

func character_passive_value(character: Dictionary, kind: String, field: String, fallback: int = 0) -> int:
	for effect in character_passives(character):
		if String(effect.get("kind", "")) == kind:
			return int(effect.get(field, fallback))
	return fallback

func character_has_passive(character: Dictionary, kind: String) -> bool:
	for effect in character_passives(character):
		if String(effect.get("kind", "")) == kind:
			return true
	return false

## 返回技能所属页签 0..3。组头自身归其 group；组员归所属组头；其余归最近的前一个组头。
func skill_page(skill_id: int) -> int:
	var head := skill_group_head(skill_id)
	if head >= 0:
		return int(SKILL_PAGE_BY_HEAD.get(head, 0))
	var last := 0
	for group_head in SKILL_GROUP_HEADS:
		if group_head > skill_id:
			break
		last = group_head
	return int(SKILL_PAGE_BY_HEAD.get(last, 0))

func skill_group_head(skill_id: int) -> int:
	for group_head in SKILL_GROUP_HEADS:
		if skill_id == group_head:
			return group_head
		var count := maxi(0, int(skill(group_head).get("sub_count", 0)))
		if skill_id > group_head and skill_id <= group_head + count:
			return group_head
	return -1

## 原版 sub_41E248 学习树：8 组 (ref_skill, ref_type)。
func skill_tree_refs(skill_id: int) -> Array:
	var record := skill(skill_id)
	if record.is_empty():
		return []
	var refs: Array = []
	for i in 8:
		var ref_id := int(record.get("ref_skill%d" % i, 0))
		var weight := int(record.get("ref_type%d" % i, 0))
		if ref_id == 0 and weight == 0:
			continue
		refs.append({"ref": ref_id, "weight": weight})
	return refs

## 4189BC uses the skill's own 10..19 state; refs are outgoing unlock weights.
func skill_tree_ready(character: Dictionary, skill_id: int) -> bool:
	if skill(skill_id).is_empty():
		return false
	var states: Dictionary = character.get("skill_states", {})
	var state := int(states.get(skill_id, 0))
	return state >= 10 and state < 20

## 原版 sub_422BBC：被动/移动技能对属性的加成。type 1=主动(装备加成) 2=被动 3=移动。
## 返回 {atk_pct, def_pct, hit_pct, eva_pct, spd_pct, move_up, atk_count,
##        hp_pct, mp_pct, mp_reduce, special_flags, immunity, magic_def, exp_bonus, jp_bonus}
func skill_passive_bonus(skill_id: int) -> Dictionary:
	var record := skill(skill_id)
	if record.is_empty():
		return {}
	var bonus := {
		"hp_pct": int(record.get("hp_pct", 0)),
		"mp_pct": int(record.get("mp_pct", 0)),
		"atk_pct": int(record.get("atk_pct", 0)),
		"def_pct": int(record.get("def_pct", 0)),
		"hit_pct": int(record.get("hit_pct", 0)),
		"eva_pct": int(record.get("eva_pct", 0)),
		"spd_pct": int(record.get("spd_pct", 0)),
		"move_up": int(record.get("move_up", 0)),
		"atk_count": int(record.get("atk_count", 0)),
		"mp_reduce": int(record.get("mp_reduce", 0)),
		"special_flags": int(record.get("special_flags", 0)),
		"immunity": (int(record.get("immunity1", 0)) & 0xFFFF) | ((int(record.get("immunity2", 0)) & 0xFFFF) << 16),
		"magic_def": int(record.get("magic_def", 0)),
		"exp_bonus": int(record.get("exp_bonus", 0)),
		"jp_bonus": int(record.get("jp_bonus", 0)),
	}
	return bonus

## TKAct 末尾 0x2D0 起 16 组 (sound_id, trigger_frame)。见 tkact_record_structure.md §5。
func tkact_sound_events(tkact_id: int) -> Array:
	if tkact_id < 0 or tkact_id >= tkact_records.size():
		return []
	var act: Dictionary = tkact_records[tkact_id]
	var tail: Array = act.get("tail", [])
	var events: Array = []
	for i in range(0, mini(tail.size(), 32) - 1, 2):
		var sound_id := int(tail[i])
		var frame := int(tail[i + 1])
		if sound_id > 0:
			events.append({"sound": sound_id, "frame": frame})
	return events

## 某角色普通攻击动作（WarPC[525] → TKKon → TKAct）的音效事件。
func attack_sound_events(character_id: int) -> Array:
	var anim := attack_anim(character_id)
	if anim.is_empty():
		return []
	return tkact_sound_events(int(anim.get("tkact", -1)))

## 某角色使用某技能时的音效事件（WarPC[273+skill] → TKKon → TKAct）。
func skill_sound_events(character_id: int, skill_id: int) -> Array:
	var kon := skill_kon(character_id, skill_id)
	if kon.is_empty():
		return []
	return tkact_sound_events(int(kon.get("tkact_id", -1)))
