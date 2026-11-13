extends Node
## 脚本 PC 续播最小探针。
##
## 只验证复刻端已经接入的工程边界：AST 节点有稳定 WORD 游标、SetWait 按实体
## 逻辑计数完成、Nop/SetWait 保存下一条 PC、从保存 PC 进入条件分支时不重新执行条件。它不把 AST 游标
## 冒充原版字节码恢复；原版依据仍记录在 evidence/original_tks_r04_script_timing.md。

class ScriptMapStub extends Node:
	var pcs: Array[int] = []
	var waits: Array[int] = []
	var wait_remaining := 0
	var wait_reads := 0

	func set_script_pc(_entity_id: int, pc: int, _saved_pc: int = -2) -> void:
		pcs.append(pc)

	func set_script_wait(_entity_id: int, ticks: int) -> void:
		waits.append(ticks)
		wait_remaining = ticks

	func script_wait_remaining(_entity_id: int) -> int:
		wait_reads += 1
		var current := wait_remaining
		# 探针把每次读取视作一个已完成的逻辑拍，避免依赖墙钟。
		wait_remaining = maxi(0, wait_remaining - 1)
		return current

	func lock_input(_source: Object) -> void:
		pass

	func unlock_input(_source: Object) -> void:
		pass

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _run() -> void:
	await _test_linear_resume()
	await _test_branch_resume()
	await _test_logic_wait_resume()
	print("SCRIPT_PC_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _test_linear_resume() -> void:
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 7
	var ast: Array = [
		{"name": "Nop", "args": [], "body": null, "else_body": []},
		{"name": "SetWait", "args": [-2, 1, 1], "body": null, "else_body": []},
		{"name": "End", "args": [0], "body": null, "else_body": []},
	]
	vm._annotate_ast(ast, 0)
	_check("linear_pc_first", int(ast[0].pc), 0)
	_check("linear_pc_after_nop", int(ast[0].next_pc), 1)
	_check("linear_pc_after_wait", int(ast[1].next_pc), 5)
	await vm._exec_nodes(ast)
	_check("linear_wait_saved_next_pc", map.pcs.has(5), true)
	_check("linear_wait_written_ticks", map.waits.has(1), true)
	vm.queue_free()
	map.queue_free()

	var resume_map := ScriptMapStub.new()
	add_child(resume_map)
	var resume_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(resume_vm)
	resume_vm.setup(resume_map, null, null)
	resume_vm.owner_entity_id = 7
	resume_vm.script_pc = int(ast[1].pc)
	resume_vm._resume_target_pc = int(ast[1].pc)
	await resume_vm._exec_nodes(ast)
	_check("linear_resume_skips_previous_nop", not resume_map.pcs.has(0), true)
	_check("linear_resume_hits_wait_pc", resume_map.pcs.has(int(ast[1].pc)), true)
	resume_vm.queue_free()
	resume_map.queue_free()

func _test_logic_wait_resume() -> void:
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 9
	var ast: Array = [
		{"name": "SetWait", "args": [-2, 2, 2], "body": null, "else_body": []},
		{"name": "End", "args": [0], "body": null, "else_body": []},
	]
	vm._annotate_ast(ast, 0)
	# `_exec_nodes()` 会在执行命令前把当前节点的下一条 WORD PC
	# 写入 `_active_next_pc`；直接调用等待函数时显式复现这一宿主状态。
	vm._active_next_pc = int(ast[0].next_pc)
	# 由宿主的逻辑计数读取模拟两个 60ms 拍；若实现错误地依赖墙钟，
	# 此探针不会提前完成或读取 wait_remaining。
	await vm._wait_ticks(2, 2, -2)
	_check("logic_wait_saved_next_pc", map.pcs.has(int(ast[0].next_pc)), true)
	_check("logic_wait_reaches_zero", map.wait_remaining, 0)
	_check("logic_wait_clears_entity", map.waits[-1], 0)
	vm.queue_free()
	map.queue_free()

func _test_branch_resume() -> void:
	GameState.reset_new_game()
	GameState.set_flag(1, 1)
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 8
	var body: Array = [
		{"name": "Nop", "args": [], "body": null, "else_body": []},
		{"name": "End", "args": [0], "body": null, "else_body": []},
	]
	var else_body: Array = [
		{"name": "SetWait", "args": [-2, 0, 0], "body": null, "else_body": []},
	]
	var ast: Array = [{
		"name": "CheckFlag", "args": [1, 1, 0],
		"body": body, "else_body": else_body,
	}]
	vm._annotate_ast(ast, 0)
	var saved_pc := int(body[0].pc)
	GameState.set_flag(1, 0)
	vm.script_pc = saved_pc
	vm._resume_target_pc = saved_pc
	await vm._exec_nodes(ast)
	_check("branch_resume_keeps_saved_path", map.pcs.has(saved_pc), true)
	_check("branch_resume_does_not_take_else", not map.waits.has(0), true)
	vm.queue_free()
	map.queue_free()

func _check(label: String, actual: Variant, expected: Variant) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
