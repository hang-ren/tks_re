class_name MainDataChecks
extends Node
## 原始数据、物品公式与存档字节验收；不参与游戏流程或持有 Main。

signal finished

@onready var _reward_vm: ScriptVM = $RewardVM

## 物品加成自检：把每件物品的「隐藏属性」文案与 TKItem/TKSkill 原始字段逐项比对，
## 并统计有多少件物品真的会多出加成行（用于菜单描述的完整性验收）。
func _run_item_check() -> void:
	var total := 0
	var with_bonus := 0
	var mismatch := 0
	for record in GameData.item_by_index:
		var item_id := int(record.get("item_id", -1))
		if item_id <= 0:
			continue
		total += 1
		var lines := GameData.item_bonus_lines(item_id)
		if lines.is_empty():
			continue
		with_bonus += 1
		var text := "\n".join(lines)
		for pair in [["hp_inc", "生命上限"], ["mp_inc", "内力上限"], ["atk", "攻击"],
				["def_", "防御"], ["hit", "命中"], ["dodge", "闪避"], ["spd", "速度"]]:
			var value := int(record.get(String(pair[0]), 0))
			if value == 0:
				continue
			var want := "%s%+d" % [String(pair[1]), value]
			if not text.contains(want):
				mismatch += 1
				print("[itemcheck] MISS item=", item_id, " want=", want, " got=", text)
				break
		if with_bonus <= 8:
			print("[itemcheck] item=", item_id, " name=", GameData.item_name(item_id),
				" extra=", GameData.item_extra_description(item_id).replace("\n", " / "))
	print("[itemcheck] total=", total, " with_bonus=", with_bonus, " mismatch=", mismatch)
	_run_equip_verify()

## 装备加成核对：把每件装备真装到角色身上，比对实际属性增量与 TKItem 字段是否一致。
## 用来验证「菜单里写的加成」与「战斗里生效的加成」是同一份数据。
func _run_equip_verify() -> void:
	var checked := 0
	var bad := 0
	for record in GameData.item_by_index:
		var item_id := int(record.get("item_id", -1))
		if item_id <= 0 or not GameData.item_is_equipment(item_id):
			continue
		# 带附加技能的装备会叠加百分比加成，平加字段与实际增量本来就不相等，
		# 这类交给 item_bonus_lines 的「特效」行走另一条核对。
		if int(record.get("attach_skill", 0)) > 0:
			continue
		var ch := GameState.character(0)
		GameState._apply_equipment_stats(ch)
		var before := {
			"atk": int(ch.atk), "def": int(ch.def), "hit": int(ch.hit),
			"eva": int(ch.eva), "spd": int(ch.spd), "luk": int(ch.luk),
			"wis": int(ch.wis), "mov": int(ch.mov),
			"max_hp": int(ch.max_hp), "max_mp": int(ch.max_mp),
		}
		ch.equipment = [item_id, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		var after := {
			"atk": int(ch.atk), "def": int(ch.def), "hit": int(ch.hit),
			"eva": int(ch.eva), "spd": int(ch.spd), "luk": int(ch.luk),
			"wis": int(ch.wis), "mov": int(ch.mov),
			"max_hp": int(ch.max_hp), "max_mp": int(ch.max_mp),
		}
		ch.equipment = [0, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		checked += 1
		var flat := [
			["atk", "atk"], ["def", "def_"], ["hit", "hit"], ["eva", "dodge"],
			["spd", "spd"], ["luk", "luk"], ["wis", "spi"], ["mov", "vit"],
		]
		for pair in flat:
			var want := int(record.get(String(pair[1]), 0))
			var got := int(after[String(pair[0])]) - int(before[String(pair[0])])
			if want != got:
				bad += 1
				print("[equipverify] MISMATCH item=", item_id, " stat=", pair[0],
					" field=", want, " applied=", got)
				break
	print("[equipverify] equipment=", checked, " mismatches=", bad)
	# 带附加技能的装备：核对装备后技能被动确实被计入（取第一件做样例打印）。
	for record in GameData.item_by_index:
		var item_id := int(record.get("item_id", -1))
		var skill_id := int(record.get("attach_skill", 0))
		if item_id <= 0 or skill_id <= 0 or not GameData.item_is_equipment(item_id):
			continue
		var ch := GameState.character(0)
		ch.equipment = [0, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		var base_atk := int(ch.atk)
		var base_hp := int(ch.max_hp)
		ch.equipment = [item_id, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		var bonus := GameData.skill_passive_bonus(skill_id)
		print("[equipverify] attach sample item=", item_id, " skill=", skill_id,
			" atk ", base_atk, "->", int(ch.atk), " max_hp ", base_hp, "->", int(ch.max_hp),
			" skill_bonus=", bonus)
		ch.equipment = [0, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		break

## 文本控制码自检：原版 sub_44E49C 的 FCOLOR/FRESET 分段必须还原，
## 否则三仙台词里的「太古九鼎」「董卓」等关键词不会标红。
## 同时验证 GetItem 模板 9/10 的 VARTXT/VARNUM 255 能取到 last_acquired。
func _run_text_check() -> void:
	var colored := 0
	var sample := ""
	for text_id in [1010, 1015, 1019, 1020, 25241]:
		var segments := GameData.display_segments(text_id)
		var colors: Array = []
		for seg in segments:
			colors.append(int(seg["color"]))
			if int(seg["color"]) != 17:
				colored += 1
		if text_id == 1010:
			sample = GameData.segments_to_bbcode(segments)
		print("[textcheck] id=", text_id, " segs=", segments.size(), " colors=", colors)
	print("[textcheck] red segments=", colored)
	print("[textcheck] bbcode=", sample.left(120))
	GameState.add_item(8001, 1)
	print("[textcheck] last_acquired=", GameState.last_acquired, " tmpl10=",
		GameData.segments_plain_text(GameData.display_segments(10)))
	GameState.add_item(10000, 250)
	print("[textcheck] money last_acq=", GameState.last_acquired, " tmpl9=",
		GameData.segments_plain_text(GameData.display_segments(9)))

## 物品发放链路自检：验证「弹提示」与「真的入包/卸装」是同一次调用，
## 并覆盖脚本里真实存在的三种用法：正数入包、金钱、qty=-1 没收装备。
func _run_grant_check() -> void:
	var ch := GameState.character(0)
	# 1) 正数入包
	GameState.items.clear()
	GameState.grant_item(8001, 1)
	print("[grant] item 8001 bag=", GameState.item_count(8001),
		" tmpl=", GameData.segments_plain_text(GameData.display_segments(10)))
	# 2) 叠加 + 上限 99
	GameState.items.clear()
	GameState.grant_item(8070, 60)
	GameState.grant_item(8070, 60)
	print("[grant] stack 8070 =", GameState.item_count(8070), "(原版上限 99)")
	# 3) 金钱
	var before := GameState.money
	GameState.grant_item(10000, 250)
	print("[grant] money ", before, " -> ", GameState.money,
		" tmpl=", GameData.segments_plain_text(GameData.display_segments(9)))
	# 4) qty=-1：从队员身上没收装备（库存里本来没有）
	GameState.items.clear()
	ch.equipment = [0, 0, 0, 0]
	GameState._apply_equipment_stats(ch)
	var base_atk := int(ch.atk)
	ch.equipment = [301, 0, 0, 0]
	GameState._apply_equipment_stats(ch)
	var eq_atk := int(ch.atk)
	GameState.grant_item(301, -1)
	print("[grant] remove -1: slot=", ch.equipment[0], " bag=", GameState.item_count(301),
		" atk base=", base_atk, " equipped=", eq_atk, " after=", int(ch.atk))
	ch.equipment = [0, 0, 0, 0]
	GameState._apply_equipment_stats(ch)

func run() -> void:
	if OS.get_environment("SANGUO_ITEMCHECK") == "1":
		_run_item_check()
	if OS.get_environment("SANGUO_TEXTCHECK") == "1":
		_run_text_check()
	if OS.get_environment("SANGUO_GRANTCHECK") == "1":
		_run_grant_check()
	var ch := GameState.character(0)
	print("[selfcheck] skill44 tree=", GameData.skill_tree_refs(44), " ready=", GameData.skill_tree_ready(ch, 44))
	ch.jp = 99999
	ch.skill_states[44] = 10
	print("[selfcheck] learn44=", GameState.learn_skill(0, 44), " state=", ch.skill_states.get(44))
	var before_atk := int(ch.eva)
	print("[selfcheck] passive303 effect=", GameData.skill_passive_effect(303))
	ch.passives.append(334)
	GameState._apply_equipment_stats(ch)
	print("[selfcheck] eva ", before_atk, " -> ", ch.eva, " (>0 means 飘浮 +10%)")
	for scene_id in [1, 7, 17, 103, 144, 200, 220]:
		print("[selfcheck] scene ", scene_id, " bgm=", GameData.scene_default_music(scene_id))
	var kon := GameData.skill_kon_shape(0, 44)
	print("[selfcheck] kon44=", kon)
	print("[selfcheck] kon44 hp_mult(atk24)=", BattleRules.kon_hp_damage_multiplier(int(kon["hp_damage"]), {"atk": 24}, {"hp": 100}, 44))
	print("[selfcheck] resource 1030 of 200=", BattleRules.kon_resource_amount(1030, 200), " 80=", BattleRules.kon_resource_amount(80, 200))
	print("[selfcheck] item rights: 8070(btl)=", GameState.can_use_item(0, 8070, true), " 8006(btl/non)=", GameState.can_use_item(0, 8006, true), "/", GameState.can_use_item(0, 8006, false))
	print("[selfcheck] tkact sounds(attack hero)=", GameData.attack_sound_events(0).size())
	print("[selfcheck] money cap=", GameState.MONEY_CAP, " mail patch=", GameData.define_body(94109954).contains("AddTeamJP(50)"),
		" reward doubled=", GameData.define_body(94109954).contains("GetItem(10000,600)"))
	for character_id in [1, 11, 30]:
		var member := GameState.character(character_id)
		print("[selfcheck] char", character_id, " lv=", member.level, " base_hp=", member.base_hp, " max_hp=", member.max_hp,
			" base_atk=", member.base_atk, " atk=", member.atk, " eva=", member.eva, " slots=", member.skill_slots)
	_check_mail_reward()
	_run_save_codec_check()
	finished.emit()

## 送信结算段（DEFINE 94109954）补丁的运行时验证：解析打完补丁的正文并真正执行奖励指令。
func _check_mail_reward() -> void:
	var vm: ScriptVM = _reward_vm
	var ast: Array = vm._get_ast(94109954, GameData.define_body(94109954))
	var reward: Array = []
	_collect_commands(ast, ["GetItem", "AddTeamJP"], reward)
	GameState.reset_new_game()
	for statement in reward:
		vm._exec_cmd(String(statement["name"]), statement["args"])
	print("[selfcheck] mail reward money=", GameState.money, " jp=", int(GameState.character(0).get("jp", 0)),
		" cmds=", reward.size())
	var reachable: Array = []
	for chain in 3:
		for stage in range(0, GameData.entity_max_stage(1436, chain) + 1):
			reachable.append(GameData.entity_stage_define(1436, chain, stage))
	print("[selfcheck] mail defines reachable=", reachable, " has_reward_stage=", reachable.has(94109954))
	GameState.add_money(50000)
	var past_old_cap := GameState.money
	GameState.add_money(9999999)
	print("[selfcheck] money past 30000=", past_old_cap, " capped=", GameState.money, " cap=", GameState.MONEY_CAP)

func _collect_commands(nodes: Array, names: Array, out: Array) -> void:
	for statement in nodes:
		if not statement is Dictionary:
			continue
		if names.has(String(statement.get("name", ""))):
			out.append(statement)
		for key in ["body", "else_body"]:
			var branch = statement.get(key)
			if branch is Array:
				_collect_commands(branch, names, out)

func _run_save_codec_check() -> void:
	var path := "/Users/tianzuoxin/Desktop/sanguo/source/真三国群侠传/Save/sav.1"
	var seg := TKSSaveCodec.load_sav(path)
	if seg.is_empty():
		print("[selfcheck] sav.1 decode failed")
		return
	var raw: PackedByteArray = seg["warpc"]
	var rec_offset: int = 1 * TKSSaveCodec.WARPC_REC
	var words: Array = []
	for i in range(0, 12):
		words.append(TKSSaveCodec.read_i16(raw, rec_offset + i * 2))
	print("[selfcheck] sav.1 raw char1 w0..11=", words)
	print("[selfcheck] sav.1 A=", seg["block_a"].size(), " B=", seg["block_b"].size(), " C=", seg["warpc"].size())
	var state := TKSSaveCodec.to_state(seg)
	print("[selfcheck] sav.1 gold=", state["money"], " party=", state["party"], " flags=", state["flags"].size(), " items=", state["items"].size())
	var probe_id := 1
	var probe: Dictionary = state["characters"].get(str(probe_id), {})
	if not probe.is_empty():
		print("[selfcheck] sav.1 char", probe_id, " lv=", probe["level"], " hp=", probe["hp"], "/", probe["max_hp"],
			" equipment=", probe["equipment"], " slots=", probe["skill_slots"])
	var out := TKSSaveCodec.from_state(state, seg["block_a"], seg["block_b"], seg["warpc"])
	var ok := TKSSaveCodec.save_sav("/tmp/rt1.sav", out["block_a"], out["block_b"], out["warpc"])
	var seg2 := TKSSaveCodec.load_sav("/tmp/rt1.sav")
	print("[selfcheck] roundtrip ok=", ok,
		" A=", seg2["block_a"] == seg["block_a"],
		" B=", seg2["block_b"] == seg["block_b"],
		" C=", seg2["warpc"] == seg["warpc"])
	_print_diff("A", seg["block_a"], seg2["block_a"])
	_print_diff("B", seg["block_b"], seg2["block_b"])
	_print_diff("C", seg["warpc"], seg2["warpc"])
	# 原生存档接入：用 codec 直接写 /tmp，避免污染 user:// 存档槽
	var native_state := {
		"flags": {}, "variables": {}, "switches": {}, "results": {}, "notes": {},
		"items": {"8037": 2}, "money": 12345, "party": [0, 1],
		"characters": {}, "current_scene": 7, "counters": {"12": 3, "15": 9},
		# dword_755B5C：受控实体必须能过原生存档往返（SetPlayer 后切场景/存档要保住）。
		"current_char": 448,
	}
	var a := PackedByteArray()
	a.resize(TKSSaveCodec.SEG1_SIZE)
	var b2 := PackedByteArray()
	b2.resize(TKSSaveCodec.SEG2_SIZE)
	var c2 := PackedByteArray()
	c2.resize(TKSSaveCodec.WARPC_REC * TKSSaveCodec.WARPC_COUNT)
	var built2 := TKSSaveCodec.from_state(native_state, a, b2, c2)
	var wrote := TKSSaveCodec.save_sav("/tmp/native9.sav", built2["block_a"], built2["block_b"], built2["warpc"])
	var reread := TKSSaveCodec.to_state(TKSSaveCodec.load_sav("/tmp/native9.sav"))
	print("[selfcheck] native current_char=", reread.get("current_char", -1), " (expect 448)")
	print("[selfcheck] native write=", wrote, " read money=", reread["money"],
		" scene=", reread["current_scene"], " party=", reread["party"],
		" items=", reread["items"], " counters=", reread["counters"])

func _print_diff(tag: String, before: PackedByteArray, after: PackedByteArray) -> void:
	var diff := 0
	var samples: Array = []
	for i in mini(before.size(), after.size()):
		if before[i] != after[i]:
			diff += 1
			if samples.size() < 6:
				samples.append([i, before[i], after[i]])
	print("[selfcheck] diff ", tag, " count=", diff, " first=", samples)
