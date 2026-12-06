class_name BattleRewards
extends RefCounted
## 一场战斗的奖励事务；击杀/命中累计与战后发放同属此对象。
## 当前样本结算证据：docs/evidence/original_tks_a03_rewards.md（41F784 / 43B7FC / 43BF20）。

const MAX_DROP_ENTRIES := 64

var exp_pool := 0
var jp_pool := 0
var gold_pool := 0
var personal_exp: Dictionary = {}
var personal_jp: Dictionary = {}
var granted_exp: Dictionary = {}
var granted_jp: Dictionary = {}
var shared_exp := 0
var granted_gold := 0
var reward_multiplier := 1
var drop_lines: Array = []
var drop_queue: Array[Dictionary] = []
var level_lines: Array = []
## 结算页 43B648 的掉落行直接用「物品 id + 数量」画图标/名字/数量；
## drop_queue 在 flush_drops 里会被清空，这里留存本场实际入队的条目副本。
var granted_drops: Array[Dictionary] = []
## 43B7FC 里升级会把 word_9D6F50[unit] 置 1，结算循环据此闪「Lv Up」(wm 块14)。
var leveled_ids: Dictionary = {}

func reset() -> void:
	exp_pool = 0
	jp_pool = 0
	gold_pool = 0
	personal_exp.clear()
	personal_jp.clear()
	granted_exp.clear()
	granted_jp.clear()
	shared_exp = 0
	granted_gold = 0
	reward_multiplier = 1
	drop_lines.clear()
	drop_queue.clear()
	level_lines.clear()
	granted_drops.clear()
	leveled_ids.clear()

## 原版 4400DC：只有阵营100击中阵营signed byte<10的目标才生成普通奖励。
## B(v)=v+trunc(v*signed_byte(enemy_power)/3)，与人物等级无关。
## 击杀个人经验为 B(剩余HP)+(B(剩余HP)>>1)，公共经验为其两倍。
## 逐条公式、字段与队列依据见 docs/evidence/original_tks_a03_accumulation.md。
func accumulate_enemy_reward(enemy: Dictionary, killer: Dictionary, rng: TksRandom) -> void:
	if not _earns_combat_reward(killer, enemy):
		return
	var hp := int(enemy.get("_hp_before_death", enemy["hp"]))
	var base := _scaled_reward(hp, enemy)
	var kill_exp := _signed_dword(base + (base >> 1))
	var killer_id := int(killer["id"])
	personal_exp[killer_id] = _signed_dword(int(personal_exp.get(killer_id, 0)) + kill_exp)
	exp_pool = _signed_dword(exp_pool + kill_exp * 2)
	jp_pool = _signed_dword(jp_pool + _scaled_reward(int(enemy["jp_reward"]), enemy))
	gold_pool = _signed_dword(gold_pool + _scaled_reward(int(enemy["gold_reward"]), enemy) * 2)
	_trace_accumulation("kill", killer, enemy, hp)
	var drops: Array = enemy["drops"]
	if drops.size() > 0 and int(drops[0]) > 0:
		queue_drop(int(drops[0]), 1)
	if drops.size() > 1 and int(drops[1]) > 0 and rng.randi_range(0, 999) < 200:
		queue_drop(int(drops[1]), 1)
	if drops.size() > 2 and int(drops[2]) > 0 and rng.randi_range(0, 999) < 50:
		queue_drop(int(drops[2]), 1)

## 原版 441B55：先对power乘积除3，再加实际伤害、乘2。
func hit_exp(attacker: Dictionary, target: Dictionary, damage: int) -> void:
	if not _earns_combat_reward(attacker, target):
		return
	exp_pool = _signed_dword(exp_pool + _scaled_reward(damage, target) * 2)
	_trace_accumulation("hit", attacker, target, damage)

## 原版 4400DC：HP/MP恢复每次按恢复量>>3累积施术者个人经验。
func restore_exp(caster: Dictionary, amount: int) -> void:
	if amount <= 0 or caster.is_empty():
		return
	var caster_id := int(caster.get("id", -1))
	if caster_id < 0:
		return
	personal_exp[caster_id] = _signed_dword(int(personal_exp.get(caster_id, 0)) + (amount >> 3))

func add_exploration_reward(unit: Dictionary, experience: int, skill_points: int) -> void:
	var character_id := int(unit.get("id", -1))
	if character_id < 0:
		return
	if experience > 0:
		personal_exp[character_id] = _signed_dword(
			int(personal_exp.get(character_id, 0)) + experience)
	if skill_points > 0:
		personal_jp[character_id] = _signed_dword(
			int(personal_jp.get(character_id, 0)) + skill_points)

## 446EB9..446F30: group 6 adds silver outside the two training battle ranges.
func damage_compensation(unit: Dictionary, battle_id: int) -> void:
	if (battle_id >= 9 and battle_id <= 13) or (battle_id >= 71 and battle_id <= 80):
		return
	var shift := (BattleRules.first_passive_slot(unit) - 318) & 31
	var amount := _signed_word(_signed_word(1 << shift) * 10) + 10
	gold_pool = _signed_dword(gold_pool + amount)

func _trace_accumulation(kind: String, attacker: Dictionary, target: Dictionary, amount: int) -> void:
	if OS.get_environment("SANGUO_REWARD_TRACE") == "1":
		print("[reward] ", JSON.stringify({
			"kind": kind, "attacker": int(attacker["id"]), "target": int(target.get("id", -1)),
			"amount": amount, "power": _signed_byte(int(target.get("enemy_power", 0))),
			"jp_base": int(target.get("jp_reward", 0)), "gold_base": int(target.get("gold_reward", 0)),
			"exp_pool": exp_pool, "jp_pool": jp_pool, "gold_pool": gold_pool,
			"personal_exp": personal_exp,
		}))

func _earns_combat_reward(attacker: Dictionary, target: Dictionary) -> bool:
	return not attacker.is_empty() and int(attacker.get("battle_faction", -1)) == 100 \
		and _signed_byte(int(target.get("battle_faction", 100))) < 10

func _scaled_reward(value: int, target: Dictionary) -> int:
	var power := _signed_byte(int(target.get("enemy_power", 0)))
	return _signed_dword(value + _signed_dword(value * power) / 3)

func _signed_byte(value: int) -> int:
	return ((value + 128) & 0xff) - 128

func _signed_dword(value: int) -> int:
	return ((value + 2147483648) & 0xffffffff) - 2147483648

func add_drop(item_id: int, count: int) -> void:
	GameState.add_item(item_id, count)
	note_drop(item_id, count)

## 原版 4419B8/441A35/441AA8：重复物品也分别占用一条记录，上限64条。
func queue_drop(item_id: int, count: int) -> void:
	if drop_queue.size() < MAX_DROP_ENTRIES:
		drop_queue.append({"item_id": item_id, "count": count})

func flush_drops() -> void:
	# 43B648 逐条画掉落队列（不合并同类），结算页需要原始条目，先留副本。
	granted_drops = drop_queue.duplicate(true)
	for entry: Dictionary in drop_queue:
		var count := mini(99, int(entry["count"]))
		if count <= 0:
			continue
		GameState.add_item(int(entry["item_id"]), count)
		note_drop(int(entry["item_id"]), count)
	drop_queue.clear()

func note_drop(item_id: int, count: int) -> void:
	var line := "获得 %s ×%d" % [GameData.item_name(item_id), count]
	drop_lines.append(line)

func grant_rewards(living: Array, rng: TksRandom) -> void:
	# 43B7FC 结算的是存活队员；召唤单位没有队员 WarPC，不参与分配。
	living = living.filter(func(unit: Dictionary) -> bool:
		return not bool(unit.get("is_pet", false)) \
			and not unit.get("character", {}).is_empty())
	if living.is_empty():
		return
	# Explicit story-run acceleration applies after the original reward calculation.
	reward_multiplier = 1 if OS.get_environment("SANGUO_STORY_RUN").is_empty() else \
		clampi(int(OS.get_environment("SANGUO_STORY_REWARD_MULTIPLIER")), 1, 10)
	# 当前发行样本 41F784 汇总全队饰品，43B7FC 再按存活者结算。
	# 证据：docs/evidence/original_tks_a03_rewards.md。
	var party_flags := _party_accessory_flags()
	var exp_double := -1
	var exp_solo := -1
	for unit in living:
		var character: Dictionary = unit["character"]
		var flags := int(character.get("special_flags", 0))
		if flags & 0x02 or party_flags & 0x20:
			character.hp = int(character.max_hp)
			character.mp = int(character.max_mp)
			character.status = 0
			unit["hp"] = int(character.max_hp)
			unit["mp"] = int(character.max_mp)
			BattleRules.remove_status(unit, 0x7fffffff)
		if flags & 0x04:
			exp_double = int(unit["id"])
		if flags & 0x08:
			exp_solo = int(unit["id"])
	# 第二阶段：经验池重分配
	var share := maxi(1, living.size())
	var pool := exp_pool
	if exp_double >= 0 and share > 1:
		# 43B90C/43B921：中间份额和个人经验之和按有符号 word 运算。
		var share_exp := _signed_word(int(ceil(float(pool) / float(share))))
		pool -= share_exp
		var boosted := _signed_word(int(personal_exp.get(exp_double, 0)) + share_exp)
		boosted = 30000 if boosted > 15000 else _signed_word(boosted * 2)
		pool = mini(30000, pool + boosted)
		personal_exp[exp_double] = 0
		if exp_solo < 0:
			pool = int(ceil(float(pool) / float(share - 1)))
	elif exp_solo < 0:
		pool = int(ceil(float(pool) / float(share)))
	shared_exp = pool * reward_multiplier
	for unit in living:
		var character: Dictionary = unit["character"]
		var character_id := int(unit["id"])
		var gain := pool + int(personal_exp.get(character_id, 0))
		# 鬼才：战后经验增加% （43B7FC:103）
		var exp_bonus := int(character.get("exp_bonus", 0))
		if exp_bonus > 0:
			gain += int(ceil(float(gain) * float(exp_bonus) / 100.0))
		if party_flags & 0x20:
			gain *= 2
		if character_id == exp_double or (exp_solo >= 0 and exp_solo != character_id):
			gain = 0
		gain = mini(gain, 30000) * reward_multiplier
		# 43BA51：每名存活者获得完整 JP 池，不按人数均分。
		var jp_gain := jp_pool + int(personal_jp.get(character_id, 0))
		# 天才：战后技点增加% （43B7FC:106）
		var jp_bonus := int(character.get("jp_bonus", 0))
		if jp_bonus > 0:
			jp_gain += int(ceil(float(jp_gain) * float(jp_bonus) / 100.0))
		# 無方戒：JP ×2~3（43B7FC 第五阶段）
		if int(character.get("special_flags", 0)) & 0x01:
			jp_gain *= rng.randi_range(2, 3)
		elif party_flags & 0x20:
			jp_gain *= 2
		jp_gain *= reward_multiplier
		granted_exp[character_id] = gain
		granted_jp[character_id] = jp_gain
		var levels := GameState.gain_exp_for_character(character, gain)
		character.jp = mini(30000, int(character.get("jp", 0)) + jp_gain)
		if levels > 0:
			unit["level"] = int(character.level)
			unit["max_hp"] = int(character.max_hp)
			unit["max_mp"] = int(character.max_mp)
			unit["hp"] = int(character.max_hp)
			unit["mp"] = int(character.max_mp)
			unit["atk"] = int(character.atk)
			unit["def"] = int(character.def)
			unit["hit"] = int(character.hit)
			unit["eva"] = int(character.eva)
			unit["spd"] = int(character.spd)
			level_lines.append("%s 升到了 Lv%d！" % [String(unit["name"]), int(character.level)])
			leveled_ids[character_id] = true
	flush_drops()
	if gold_pool > 0:
		granted_gold = gold_pool
		# 43BCBD：無心戒的随机倍率分支优先于六無玄冥石。
		if party_flags & 0x10:
			granted_gold *= rng.randi_range(2, 5)
		elif party_flags & 0x20:
			granted_gold *= 5
		granted_gold = mini(granted_gold, 9999) * reward_multiplier
		GameState.add_money(granted_gold)

func _party_accessory_flags() -> int:
	var flags := 0
	for character_id in GameState.party.slice(0, 6):
		if int(character_id) < 0:
			break
		var character := GameState.character(int(character_id))
		var equipment: Array = character.get("equipment", [])
		for slot in range(2, mini(4, equipment.size())):
			var item := GameData.item(int(equipment[slot]))
			flags |= int(item.get("extra_flags", 0))
	return flags

func _signed_word(value: int) -> int:
	return ((value + 32768) & 0xffff) - 32768

func write_back_party(allies: Array) -> void:
	for unit in allies:
		if bool(unit.get("is_pet", false)):
			continue
		var character: Dictionary = unit["character"]
		if character.is_empty():
			continue
		character.hp = 1 if int(unit["hp"]) <= 0 else int(unit["hp"])
		character.mp = maxi(0, int(unit["mp"]))
		if bool(unit.get("battle_character_copy", false)):
			GameState.character(int(unit["id"])).merge(character, true)

func write_back_pets(allies: Array) -> void:
	for unit in allies:
		if not bool(unit.get("is_pet", false)):
			continue
		var pet := GameState.pet_by_uid(int(unit.get("pet_uid", -1)))
		if pet.is_empty():
			continue
		pet["hp"] = 1 if int(unit.get("hp", 0)) <= 0 else int(unit["hp"])
		pet["mp"] = clampi(int(unit.get("mp", 0)), 0, int(unit.get("max_mp", 0)))
