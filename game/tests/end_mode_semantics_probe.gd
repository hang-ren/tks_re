extends Node
## 原版 End 模式边界探针。
##
## TKD 文本中的 -1/-4 是 16 位无符号操作数 0xFFFF/0xFFFC 的有符号显示；
## 运行时应分别落到模式 1（A 链递增）和模式 4（A 链清零）。探针同时
## 执行真实 ScriptVM 命令边界，并验证 MapScene 的阶段更新只作用于 A 链。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _run() -> void:
	await _test_decode_boundary()
	_test_source_samples()
	_test_stage_effects()
	_finish()

func _test_decode_boundary() -> void:
	for entry: Array in [
		[0, 0], [1, 1], [-1, 1], [4, 4], [-4, 4], [-6, 6], [-7, -7]
	]:
		var raw_mode := int(entry[0])
		var expected := int(entry[1])
		var vm: ScriptVM = ScriptVM.new()
		add_child(vm)
		await vm._exec_cmd("End", [raw_mode])
		_expect(vm.end_mode, expected, "decode End(%d)" % raw_mode)
		_expect(vm._ended, true, "End(%d) stops VM" % raw_mode)
		vm.queue_free()
	await get_tree().process_frame

func _test_source_samples() -> void:
	var samples: Array[Dictionary] = [
		{"define": 1376256, "entity": 21, "mode": -1, "text": "End(-1)"},
		{"define": 2228224, "entity": 34, "mode": -1, "text": "End(-1)"},
		{"define": 2818048, "entity": 43, "mode": -4, "text": "End(-4)"},
	]
	for sample: Dictionary in samples:
		var body := GameData.define_body(int(sample.define))
		_expect(not body.is_empty(), true, "source DEFINE %d exists" % int(sample.define))
		_expect(body.contains(String(sample.text)), true,
			"source entity #%d keeps %s" % [int(sample.entity), String(sample.text)])

func _test_stage_effects() -> void:
	var map := MapScene.new()
	# #21/#34 的 End(-1) 经 VM 解码后是模式 1：A=1 在 max_A=1 时环绕到 0。
	for entity_id: int in [21, 34]:
		GameState.entity_overrides.erase(entity_id)
		GameState.set_entity_stage(entity_id, 0, 1)
		map._advance_script_stage(null, entity_id, 1)
		_expect(GameState.get_entity_stage(entity_id, 0, -1), 0,
			"entity #%d mode1 wraps A" % entity_id)
	# #43 的 End(-4) 经 VM 解码后是模式 4：只清零 A，不触碰 C。
	GameState.entity_overrides.erase(43)
	GameState.set_entity_stage(43, 0, 1)
	GameState.set_entity_stage(43, 2, 1)
	map._advance_script_stage(null, 43, 4)
	_expect(GameState.get_entity_stage(43, 0, -1), 0, "entity #43 mode4 clears A")
	_expect(GameState.get_entity_stage(43, 2, -1), 1, "entity #43 mode4 keeps C")

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _finish() -> void:
	for error in errors:
		push_error(error)
	print("END_MODE_SEMANTICS ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	get_tree().quit(0 if errors.is_empty() else 1)
