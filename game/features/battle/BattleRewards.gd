class_name BattleRewards
extends RefCounted
## 一场战斗的奖励事务；击杀/命中累计与战后发放同属此对象。
## 当前样本结算证据：docs/evidence/original_tks_a03_rewards.md（41F784 / 43B7FC / 43BF20）。

var exp_pool := 0
var jp_pool := 0
var gold_pool := 0
var personal_exp: Dictionary = {}
var granted_exp: Dictionary = {}
var granted_jp: Dictionary = {}
var shared_exp := 0
var granted_gold := 0
var drop_lines: Array = []
var drop_queue: Dictionary = {}
var level_lines: Array = []

func reset() -> void:
	exp_pool = 0
	jp_pool = 0
	gold_pool = 0
	personal_exp.clear()
	granted_exp.clear()
	granted_jp.clear()
	shared_exp = 0
	granted_gold = 0
	drop_lines.clear()
	drop_queue.clear()
	level_lines.clear()

## 原版 sub_4400DC：击杀时
##   击杀者个人经验 += 敌人剩余 HP × (等级+3) / 2
##   经验池   += 敌人剩余 HP × (等级+3)
##   JP 池    += jp_reward × (等级+3) / 3
##   金钱池   += 2 × gold_reward × (等级+3) / 3
## 非击杀伤害另计经验池 += 2 × 伤害 × (等级+3) / 3，见 _hit_exp。
## 掉落在击杀时只入队列，战后由 sub_43B7FC 统一 GetItem（数量钳 99）。
func accumulate_enemy_reward(enemy: Dictionary, killer: Dictionary, rng: RandomNumberGenerator) -> void:
	var hp := int(enemy.get("_hp_before_death", enemy["max_hp"]))
	var level := maxi(1, int(enemy["level"]))
	var base := hp * (level + 3)
	if not killer.is_empty() and bool(killer.get("ally", false)):
		var killer_id := int(killer.get("id", -1))
		personal_exp[killer_id] = int(personal_exp.get(killer_id, 0)) + base / 2
	exp_pool += base
	var jp_base := int(enemy["jp_reward"])
	jp_pool += jp_base * (level + 3) / 3
	var gold_base := int(enemy["gold_reward"])
	gold_pool += 2 * gold_base * (level + 3) / 3
	var drops: Array = enemy["drops"]
	if drops.size() > 0 and int(drops[0]) > 0:
		queue_drop(int(drops[0]), 1)
	if drops.size() > 1 and int(drops[1]) > 0 and rng.randi_range(1, 1000) < 200:
		queue_drop(int(drops[1]), 1)
	if drops.size() > 2 and int(drops[2]) > 0 and rng.randi_range(1, 1000) < 50:
		queue_drop(int(drops[2]), 1)

## 原版 4400DC：对敌人造成伤害（未击杀）时经验池 += 2 × 伤害 × (等级+3) / 3。
func hit_exp(attacker: Dictionary, target: Dictionary, damage: int) -> void:
	if bool(attacker["ally"]) == bool(target["ally"]):
		return
	if not bool(attacker["ally"]):
		return
	var level := maxi(1, int(target["level"]))
	exp_pool += 2 * damage * (level + 3) / 3

func add_drop(item_id: int, count: int) -> void:
	GameState.add_item(item_id, count)
	note_drop(item_id, count)

## 原版 43B7FC 第五节：掉落先进队列，战后统一 GetItem，数量钳 99。
func queue_drop(item_id: int, count: int) -> void:
	var current := int(drop_queue.get(item_id, 0))
	drop_queue[item_id] = mini(99, current + count)

func flush_drops() -> void:
	for item_id in drop_queue.keys():
		var count := mini(99, int(drop_queue[item_id]))
		if count <= 0:
			continue
		GameState.add_item(int(item_id), count)
		note_drop(int(item_id), count)
	drop_queue.clear()

func note_drop(item_id: int, count: int) -> void:
	var line := "获得 %s ×%d" % [GameData.item_name(item_id), count]
	if not drop_lines.has(line):
		drop_lines.append(line)

func grant_rewards(living: Array, rng: RandomNumberGenerator) -> void:
	if living.is_empty():
		return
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
			unit["status"] = 0
			unit["status_turns"].clear()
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
	shared_exp = pool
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
		gain = mini(gain, 30000)
		# 43BA51：每名存活者获得完整 JP 池，不按人数均分。
		var jp_gain := jp_pool
		# 天才：战后技点增加% （43B7FC:106）
		var jp_bonus := int(character.get("jp_bonus", 0))
		if jp_bonus > 0:
			jp_gain += int(ceil(float(jp_gain) * float(jp_bonus) / 100.0))
		# 無方戒：JP ×2~3（43B7FC 第五阶段）
		if int(character.get("special_flags", 0)) & 0x01:
			jp_gain *= rng.randi_range(2, 3)
		elif party_flags & 0x20:
			jp_gain *= 2
		granted_exp[character_id] = gain
		granted_jp[character_id] = jp_gain
		var levels := GameState.gain_exp(character_id, gain)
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
	flush_drops()
	if gold_pool > 0:
		granted_gold = gold_pool
		# 43BCBD：無心戒的随机倍率分支优先于六無玄冥石。
		if party_flags & 0x10:
			granted_gold *= rng.randi_range(2, 5)
		elif party_flags & 0x20:
			granted_gold *= 5
		granted_gold = mini(granted_gold, 9999)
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
		var character: Dictionary = unit["character"]
		if character.is_empty():
			continue
		character.hp = 1 if int(unit["hp"]) <= 0 else int(unit["hp"])
		character.mp = maxi(0, int(unit["mp"]))
