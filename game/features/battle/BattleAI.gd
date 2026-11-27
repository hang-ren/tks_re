class_name BattleAI
extends RefCounted
## AI 只决定目标、路径和技能，不访问场景节点，不执行动画或改战斗状态。
## 保留既有 sub_4359A4 简化评估与 43D8B0 阵营筛选。

static func _zero_score_summon(unit: Dictionary, skill_id: int) -> bool:
	if skill_id not in [222, 224, 225, 226, 227, 228, 229, 230, 231, 251]:
		return false
	var kon := GameData.skill_kon(int(unit.get("warpc_id", unit["id"])), skill_id)
	# These released records have zero values for every field scored by 43E980.
	return int(kon.get("index", -1)) in [55, 311, 392, 407, 638, 636, 252]

## AI 能用的最远技能射程，用于移动寻路时优先靠近到可施法位置。
static func skill_reach(unit: Dictionary) -> int:
	var reach := 0
	for skill_id in unit.get("skills", []):
		if int(skill_id) == 197:
			continue
		if _zero_score_summon(unit, int(skill_id)):
			continue
		var record := GameData.skill(int(skill_id))
		if record.is_empty():
			continue
		if int(record.get("mp_cost", 0)) <= 0 or int(unit["mp"]) < int(record.get("mp_cost", 0)):
			continue
		var desc := GameData.skill_description(int(skill_id))
		if BattleRules.desc_has_any(desc, ["恢复", "治疗", "回复"]):
			continue
		var r := 1 if BattleRules.desc_has_any(desc, ["近身", "邻近"]) else 3
		reach = maxi(reach, r)
	return reach

## AI 治疗目标：原版 sub_43E980 对同阵营目标给正值，选最需要治疗的同阵营单位
## （含自己）。写死治疗自己会让会治疗的单位只顾自保，与 43D8B0 faction=1 的范围不符。
static func heal_target(unit: Dictionary, units: Array) -> Dictionary:
	var best: Dictionary = unit
	var best_ratio := 1.0
	for other in same_side(unit, units):
		var max_hp := maxi(1, int(other["max_hp"]))
		var ratio := float(int(other["hp"])) / float(max_hp)
		if ratio < best_ratio:
			best_ratio = ratio
			best = other
	return best

static func nearest_foe(unit: Dictionary, units: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := 99999
	for other in units:
		if not bool(other["alive"]):
			continue
		if bool(other["ally"]) == bool(unit["ally"]):
			continue
		var dist := grid_distance(unit["cell"], other["cell"])
		if dist < best_dist:
			best_dist = dist
			best = other
	return best

## AI 施法：优先使用消耗得起、且在射程内的技能。
static func choose_skill(unit: Dictionary, target: Dictionary, units: Array, rng: TksRandom) -> Dictionary:
	if BattleRules.has_status(unit, 19) or BattleRules.has_status(unit, 23) or BattleRules.has_status(unit, 26):
		return {}
	if BattleRules.has_status(unit, 20) and rng.randi_range(1, 100) <= 50:
		return {}
	var candidates: Array = []
	for skill_id in BattleRules.usable_skills(unit):
		# 发行版技能197的 TKKon 175/502 评分字段均为零，43E980 返回零。
		# 在选候选时排除，避免它遮住其他可用技能。
		if int(skill_id) == 197:
			continue
		if _zero_score_summon(unit, int(skill_id)):
			continue
		var record := GameData.skill(int(skill_id))
		var cost := int(record.get("mp_cost", 0))
		if cost <= 0 or int(unit["mp"]) < cost:
			continue
		var desc := GameData.skill_description(int(skill_id))
		var shape := GameData.skill_kon_shape(int(unit.get("warpc_id", unit["id"])), int(skill_id))
		var heal := int(shape.get("hp_restore", 0)) > 0
		if shape.is_empty():
			heal = BattleRules.desc_has_any(desc, ["恢复", "治疗", "回复"]) and not BattleRules.desc_has_any(desc, ["恢复体力", "恢复内力"])
		var range_value := 1
		if not shape.is_empty():
			range_value = maxi(1, int(shape.get("range", 0)))
		else:
			range_value = 1 if BattleRules.desc_has_any(desc, ["近身", "邻近", "自身"]) else 3
		if heal:
			# 原版 43D8B0 faction=1：治疗作用域是施法者的同阵营，目标为其中伤势最重者。
			# 只看施法者自身 HP 会让会治疗的单位永远不去救残血队友。
			var wounded := heal_target(unit, units)
			if wounded.is_empty():
				continue
			if int(wounded["hp"]) * 10 >= int(wounded["max_hp"]) * 6:
				continue
			# 原版 43E980 §5.3：同阵营目标走减号分支。
			# 治疗量按缺口比例折算成"伤害"项，命中项用命中率。
			var heal_amount: int = int(wounded["max_hp"]) - int(wounded["hp"])
			var heal_hit: int = BattleRules.ai_score_hit_chance(
				int(unit.get("atk", 0)), int(wounded.get("def", 0)), range_value)
			candidates.append([int(skill_id),
				BattleRules.ai_score_faction_sign(100, heal_hit, heal_amount,
					true, wounded == unit, int(wounded["hp"]) <= heal_amount)])
		else:
			# 原版 TKKon：hp_damage==0 且 faction==1 的纯增益（集中/刚体/云身…）不是攻击，
			# 不能拿敌方距离做射程判定，也不能当敌对目标去选。修前它们与普通攻击同样处理。
			var is_buff := int(shape.get("hp_damage", -1)) == 0 and int(shape.get("faction", -1)) == 1
			if is_buff:
				candidates.append([int(skill_id), 40])
				continue
			if grid_distance(unit["cell"], target["cell"]) > range_value:
				continue
			# 原版 43E980 在算出基础评分后再过一遍状态修正
			#（破兵 -300%、蓄力 +30%、虚弱 -15%，与效果侧的 -30% 是两套规则）。
			# 原版 43E980:57-58：基础值为 -1 时改读施法者面板值。
			# TKKon 的 hp_damage 有 142/650 条为 -1，这个分支不能省。
			var raw_base := int(shape.get("hp_damage", 0))
			var base_score: int
			if BattleRules.ai_score_uses_panel_base(raw_base):
				base_score = BattleRules.ai_score_panel_base(unit)
			else:
				base_score = int(record.get("atk_pct", 0)) + 50
			# 彩虹系列（101..106）在 43E980 里走独立分支：
			# 101..105 按 sVar3*(1/4/7/10/13) 累加，106 直接 = sVar3<<4。
			if BattleRules.is_rainbow_skill(int(skill_id)):
				var skill_attack := BattleRules.rainbow_skill_attack(unit, int(skill_id))
				if int(skill_id) == 106:
					base_score = int(skill_attack) << 4
				else:
					base_score += BattleRules.ai_score_rainbow_bonus(int(skill_id), skill_attack)
			else:
				# 其余技能专属公式（45/53/56/58/113/114/118/128），
				# 见 sub_43E980_formula_analysis.md §2。返回 -1 表示不适用。
				var branch := BattleRules.ai_score_skill_branch(
					int(skill_id), base_score,
					BattleRules.rainbow_skill_attack(unit, int(skill_id)),
					int(unit.get("hp", 0)), int(unit.get("max_hp", 0)),
					int(unit.get("wis", 0)), maxi(1, units.size() / 2),
					# byte_9537D5 是全局「冲锋加成」标记，复刻端尚无对应来源，
					# 无该数据时按 0 处理（即不追加），不臆造数值。
					0)
				if branch >= 0:
					base_score = branch
			# 原版 43E980:141-154：基础值按 1000/2001/3001 三段修正。
			var tiered: Array = BattleRules.ai_score_base_tier(
				base_score, int(unit.get("atk", 0)))
			base_score = int(tiered[0])
			var extra := int(tiered[1])
			if extra != 0:
				# 1001..2000 区间：额外项按目标 HP 比例叠加（43E980 后续使用 local_1c）
				base_score += int(target.get("hp", 0)) * extra / 100
			# 原版 43E980:355-358：200/219 在评分里直接算"必杀"。
			if BattleRules.is_ai_instant_kill_skill(int(skill_id)):
				base_score = BattleRules.ai_score_instant_kill_value(int(target.get("hp", 1)))
			# 原版 43E980 §5.4：状态施加/移除本身有价值。
			# 掩码来自 TKKon（GameSkillCatalog 已合成 inflict/cure 两个 32 位值）。
			var add_mask := int(shape.get("inflict", 0))
			var remove_mask := int(shape.get("cure", 0))
			if add_mask != 0 or remove_mask != 0:
				# 属性取目标单位的对应字段（原版 word_9D707E[target]）。
				var status_attr := int(target.get("atk", 0))
				var status_value := BattleRules.ai_score_status_value(
					status_attr, add_mask, remove_mask)
				# 对敌：我方施加负面 = 正收益；但掩码表已按"施法者视角"给出符号，
				# 敌对目标需整体取反（43E980 的正负号段最后统一翻转）。
				base_score += -status_value
			# 原版 43E980 §5.3：敌对目标走加号分支，命中与伤害各作独立增减项。
			# 命中段：目标防御先过三处掩码修正（43E980:190-200）
			var tgt_def := BattleRules.ai_score_target_defense(
				int(target.get("def", 0)),
				BattleRules.has_status(target, 1),    # 破兵：防御 -30%
				BattleRules.has_status(target, 6),    # 刚体：防御 +30%
				BattleRules.has_status(target, 24))   # 虚弱：防御 -15%
			var atk_hit: int = BattleRules.ai_score_hit_chance(
				int(unit.get("atk", 0)), tgt_def, range_value)
			var lethal: bool = base_score >= int(target.get("hp", 1))
			var scored := BattleRules.ai_score_faction_sign(
				BattleRules.ai_score_status_adjust(unit, base_score),
				atk_hit, base_score, false, target == unit, lethal)
			candidates.append([int(skill_id), scored])
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	# 原版 sub_4359A4 的平手规则（AI_decision_analysis.md §4）：
	#   同分候选之间，`452AC0(1000) < 0x1F4`（即 50%）时替换为后遇到的候选，
	#   否则保留当前格候选优先级。这里等价实现为「同分随机挑一个」。
	var best_score := int(candidates[0][1])
	var tied: Array = []
	for entry in candidates:
		if int(entry[1]) == best_score:
			tied.append(int(entry[0]))
	var pick := int(tied[0]) if tied.size() == 1 else int(tied[rng.randi_range(0, tied.size() - 1)])
	var record := GameData.skill(pick)
	var desc := GameData.skill_description(pick)
	var shape := GameData.skill_kon_shape(int(unit.get("warpc_id", unit["id"])), pick)
	var heal_pick := int(shape.get("hp_restore", 0)) > 0 or int(shape.get("mp_restore", 0)) > 0
	if shape.is_empty():
		heal_pick = BattleRules.desc_has_any(desc, ["恢复", "治疗", "回复"]) and not BattleRules.desc_has_any(desc, ["恢复体力", "恢复内力"])
	var aoe_pick := int(shape.get("aoe_radius", 0)) > 0 or bool(shape.get("whole_field", false))
	if shape.is_empty():
		aoe_pick = BattleRules.desc_has_any(desc, ["全体", "全部", "我方全员", "敌方全体"])
	var buff_pick := int(shape.get("hp_damage", -1)) == 0 and int(shape.get("faction", -1)) == 1
	if shape.is_empty():
		buff_pick = false
	var skill := {
		"id": pick,
		"name": GameData.skill_name(pick),
		"cost": int(record.get("mp_cost", 0)),
		"heal": heal_pick,
		"damage": not heal_pick,
		"aoe": aoe_pick,
		"range": maxi(1, int(shape.get("range", 0))) if not shape.is_empty() else (1 if BattleRules.desc_has_any(desc, ["近身", "邻近", "自身"]) else 3),
		"status": int(shape.get("inflict", 0)) if int(shape.get("inflict", 0)) != 0 else BattleRules.skill_status_bits(desc),
		"shape": shape,
		"atk_type": int(record.get("atk_type", 0)),
	}
	var victim := unit
	if heal_pick or buff_pick:
		# 治疗/增益的作用域都是施法者同阵营（TKKon faction=1），绝不能指向敌方。
		victim = heal_target(unit, units) if heal_pick else unit
	else:
		# 原版 43E980 §5.3：对自身/同阵营目标评分为负（-命中-伤害），AI 绝不会打自己或队友。
		# 修复前这里无条件 victim = unit，导致敌方施法时把自己当成施法目标。
		var hostile := target
		if hostile.is_empty() or not bool(hostile.get("alive", false)) or bool(hostile["ally"]) == bool(unit["ally"]):
			hostile = nearest_foe(unit, units)
		if hostile.is_empty():
			# 原流程在最后一次敌对目标校验前已经记录待执行技能。
			return {"skill": skill, "victim": {}}
		victim = hostile
	skill["caster"] = unit
	return {"skill": skill, "victim": victim}

static func grid_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

static func same_side(unit: Dictionary, units: Array) -> Array:
	var result: Array = []
	for other in units:
		if bool(other["alive"]) and bool(other["ally"]) == bool(unit["ally"]):
			result.append(other)
	return result

static func movement_path(reachable: Dictionary, field: Dictionary, skill_reach: int) -> Array:
	var best_cell := Vector2i(-1, -1)
	var best_path: Array = []
	var best_dist := 99999
	for cell in reachable.keys():
		var path: Array = reachable[cell]
		var dist := int(field.get(cell, 99999))
		var in_reach := dist <= skill_reach
		if in_reach:
			dist = -1
		if dist < best_dist or (dist == best_dist and path.size() < best_path.size()):
			best_cell = cell
			best_path = path
			best_dist = dist
	return best_path if best_cell != Vector2i(-1, -1) else []
