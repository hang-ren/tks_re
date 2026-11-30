extends Node

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors: Array[String] = []
var _main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = MAIN.instantiate()
	add_child(_main)
	for _frame in 8:
		await get_tree().process_frame
	GameState.reset_new_game()
	_check(GameState.party == [0], "new game reset")
	var member := GameState.character(10)
	_check(not bool(member.team_initialized), "unjoined WarPC sentinel stays pending")
	_check(int(member.level) == 20 and int(member.base_hp) == 35,
		"template level and pre-join base stats are preserved")
	var unjoined_state := {
		"party": GameState.party.duplicate(),
		"characters": GameState.characters.duplicate(true),
	}
	var unjoined_segments := _roundtrip_native(unjoined_state)
	_check(TKSSaveCodec.read_i16(unjoined_segments.warpc, 10 * 1054 + 6) == -1,
		"unjoined template sentinel survives native save encoding")
	_check(GameState.add_team_member(10), "first team join succeeds")
	_check(int(member.level) == 20 and bool(member.team_initialized),
		"join activates the original template level")
	_check([int(member.base_hp), int(member.base_mp), int(member.base_atk),
		int(member.base_def), int(member.base_hit), int(member.base_eva), int(member.base_spd)]
		== [87, 150, 25, 25, 43, 54, 83], "level-20 stats use original join growth")
	_check(int(member.jp) == 300, "join preserves WarPC starting JP")
	_check(member.equipment == [-1, 436, -1, -1], "join preserves template equipment")
	_check(member.skill_slots == [-1, -1, -1, -1, -1, -1],
		"join preserves the template's six empty skill slots")
	_check(_skill_states_match_record(member, GameData.warpc(10)),
		"join preserves each template skill state")
	_check(int(member.hp) == int(member.max_hp) and int(member.mp) == int(member.max_mp),
		"join restores HP and MP after equipment application")

	var joined_stats := [int(member.base_hp), int(member.base_mp), int(member.base_atk),
		int(member.base_def), int(member.base_hit), int(member.base_eva), int(member.base_spd)]
	member.exp = 37
	var joined_state := {
		"party": GameState.party.duplicate(),
		"characters": GameState.characters.duplicate(true),
	}
	var joined_segments := _roundtrip_native(joined_state)
	var restored_state := TKSSaveCodec.to_state(joined_segments)
	var restored_member: Dictionary = restored_state.characters.get("10", {})
	_check(int(restored_member.get("exp", -1)) == 37,
		"native save roundtrip preserves accumulated experience")
	_check(bool(restored_member.get("team_initialized", false)),
		"native save roundtrip preserves initialized member state")
	_check(int(restored_member.get("jp", -1)) == 300,
		"native save roundtrip preserves starting JP")
	_check(restored_member.get("equipment", []) == [-1, 436, -1, -1],
		"native save roundtrip preserves template equipment")
	var restored_stats := [int(restored_member.get("base_hp", -1)),
		int(restored_member.get("base_mp", -1)), int(restored_member.get("base_atk", -1)),
		int(restored_member.get("base_def", -1)), int(restored_member.get("base_hit", -1)),
		int(restored_member.get("base_eva", -1)), int(restored_member.get("base_spd", -1))]
	_check(restored_stats == joined_stats,
		"native save roundtrip preserves initialized base stats")
	_check(int(restored_member.get("growth_early", 0))
		== int(GameData.warpc(10).get("growth_early", 27))
		and int(restored_member.get("growth_mid", 0))
		== int(GameData.warpc(10).get("growth_mid", 24))
		and int(restored_member.get("growth_late", 0))
		== int(GameData.warpc(10).get("growth_late", 21)),
		"native save roundtrip preserves future growth rates")
	_check(_skill_states_match_record(restored_member, GameData.warpc(10)),
		"native save roundtrip preserves template skill states")
	GameState.characters[10] = restored_member
	member = restored_member
	GameState.save_root = "user://party_initialization_probe"
	_check(GameState.save_game(9), "joined member saves to JSON and native formats")
	var parsed_save = JSON.parse_string(
		FileAccess.get_file_as_string(GameState.save_path(9)))
	var saved_characters: Dictionary = parsed_save.get("characters", {}) \
		if parsed_save is Dictionary else {}
	var saved_member: Dictionary = saved_characters.get("10", {})
	_check(int(saved_member.get("exp", -1)) == 37
		and bool(saved_member.get("team_initialized", false)),
		"JSON save preserves experience and initialized state")
	member.exp = 99
	_check(GameState.load_game(9), "JSON save reload succeeds")
	member = GameState.character(10)
	_check(int(member.exp) == 37 and bool(member.team_initialized),
		"JSON reload restores experience and initialized state")
	GameState.remove_team_member(10)
	_check(GameState.add_team_member(10), "rejoining an activated member succeeds")
	_check(joined_stats == [int(member.base_hp), int(member.base_mp), int(member.base_atk),
		int(member.base_def), int(member.base_hit), int(member.base_eva), int(member.base_spd)],
		"rejoining does not apply initial growth twice")
	_check(int(member.jp) == 300 and int(member.exp) == 37,
		"rejoining preserves remaining JP and experience")

	_main.queue_free()
	for _frame in 4:
		await get_tree().process_frame
	await Audio.shutdown()
	print("PARTY_INITIALIZATION %s checks=%d errors=%d" % [
		"PASS" if _errors.is_empty() else "FAIL", _checks, _errors.size()])
	for error in _errors:
		push_error(error)
	get_tree().quit(1 if not _errors.is_empty() else 0)

func _roundtrip_native(state: Dictionary) -> Dictionary:
	var block_a := PackedByteArray()
	block_a.resize(TKSSaveCodec.SEG1_SIZE)
	var block_b := PackedByteArray()
	block_b.resize(TKSSaveCodec.SEG2_SIZE)
	var warpc := PackedByteArray()
	warpc.resize(TKSSaveCodec.WARPC_REC * TKSSaveCodec.WARPC_COUNT)
	for character_id in TKSSaveCodec.WARPC_COUNT:
		var record: Dictionary = GameData.warpc(character_id)
		var raw: Array = record.get("_raw16", [])
		for word_index in mini(raw.size(), TKSSaveCodec.WARPC_REC >> 1):
			TKSSaveCodec.write_i16(warpc,
				character_id * TKSSaveCodec.WARPC_REC + word_index * 2,
				int(raw[word_index]))
	var encoded := TKSSaveCodec.from_state(state, block_a, block_b, warpc)
	return {
		"block_a": encoded.block_a,
		"block_b": encoded.block_b,
		"warpc": encoded.warpc,
	}

func _skill_states_match_record(character: Dictionary, record: Dictionary) -> bool:
	var raw: Array = record.get("_raw16", [])
	for skill_id in 344:
		var word_index := 88 + skill_id / 2
		var word := int(raw[word_index]) if word_index < raw.size() else 0
		var expected := (word >> (8 * (skill_id % 2))) & 0xFF
		var actual := int(character.skill_states.get(str(skill_id),
			character.skill_states.get(skill_id, 0)))
		if actual != expected:
			return false
	return true

func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(description)
