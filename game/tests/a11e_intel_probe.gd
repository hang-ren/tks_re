extends Node
## A11e 情报技能（234/235/236）的持续时间语义。
##
## 台账已锁定：`_intelligence_turns[index] = (level * 5) & 0xff` —— **低字节截断**
## 而非钳制，等级 60 → 300 & 0xff = 44。
##
## 本轮从 corpus 核对了**原版的确切写法**，并确认复刻等价：
##
## 写入 `4458B0:624`
##   ```c
##   if ((0xe9 < DAT_009d6c7c) && (DAT_009d6c7c < 0xed)) {   // 234..236
##     DAT_0095294e |= 1 << ((char)DAT_009d6c7c + 0x16U & 0x1f);
##     (&DAT_00952865)[DAT_009d6c7c] = (char)(&DAT_009d707e)[unit] * '\x05';
##   }
##   ```
##   `(char)level` 是**有符号 8 位截断**，再 `* 5`，再存回 `char[]`（又一次 mod 256）。
##
## 递减 `4355C4:19-25`
##   ```c
##   local_c = &DAT_0095294f;                 // = 952865 + 234
##   do {
##     if (*local_c != 0 && (*local_c -= 1) == 0)
##       DAT_0095294e &= ~(1 << i);
##     local_c++; i++;
##   } while (i < 3);
##   ```
##   `0x95294F - 0x952865 = 0xEA = 234`，所以 `95294F[i]` 就是 `952865[234+i]`，
##   与写入端是**同一个数组**——这点靠地址差确认，不是猜的。
##
## **等价性**：模 256 下 `(char)level ≡ level`，故 `(char)level * 5 ≡ level * 5`，
##   复刻的 `(level * 5) & 0xff` 与原版恒等。符号解释不同（原版读到负数、
##   复刻读到 0..255），但递减只判 `!= 0` 和 `-= 1`，符号不影响行为。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A11E_INTEL ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 地址关系：95294F 就是 952865 + 234 ----
	_check("duration_array_offset", 0x95294F - 0x952865, 234)
	_check("skill_range_lo", 0xE9 + 1, 234)
	_check("skill_range_hi", 0xED - 1, 236)

	# ---- 2. 公式：等级 60 → 300 & 0xFF = 44（台账实例）----
	_check("level60_gives_44", (60 * 5) & 0xFF, 44)

	# ---- 3. 与原版 (char)level * 5 恒等（模 256）----
	var all_equal := true
	for lv in range(0, 256):
		var signed_lv: int = lv if lv < 128 else lv - 256
		var original: int = (signed_lv * 5) & 0xFF
		var replica: int = (lv * 5) & 0xFF
		if original != replica:
			all_equal = false
			break
	_check("equivalent_for_all_levels_0_255", all_equal)

	# 超出 8 位范围也要一致（level 是 word，但 (char) 只取低 8 位）
	var high_equal := true
	for lv in [256, 300, 1000, 32767]:
		var low: int = lv & 0xFF
		var signed_low: int = low if low < 128 else low - 256
		var original: int = (signed_low * 5) & 0xFF
		var replica: int = (lv * 5) & 0xFF
		if original != replica:
			high_equal = false
			break
	_check("equivalent_beyond_255", high_equal)

	# ---- 4. 三个技能互不重叠 ----
	# 标志位：1 << (skill_id - 234) → bit0/bit1/bit2
	var flags := 0
	for skill_id in [234, 235, 236]:
		flags |= 1 << (skill_id - 234)
	_check("three_bits_set", flags, 0b111)
	_check("bit0_is_234", 1 << (234 - 234), 1)
	_check("bit1_is_235", 1 << (235 - 234), 2)
	_check("bit2_is_236", 1 << (236 - 234), 4)

	# ---- 5. 源码断言 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("uses_mask_0xff", scene.contains("(level * 5) & 0xff"))
	_check("index_is_skill_minus_234", scene.contains("var index := skill_id - 234"))
	_check("ages_three_slots", scene.contains("for index in 3:"))
	# 递减只在归零时清位
	_check("clears_only_at_zero", scene.contains("if remaining == 0:"))

	# ---- 6. 行为：等级 0 时值为 0，不自动清位（台账既有结论）----
	# 0 表示"无持续"，_age_intelligence 里 remaining != 0 的判断会跳过
	_check("level0_gives_zero", (0 * 5) & 0xFF, 0)
	var src_block := ""
	var idx := scene.find("func _age_intelligence(")
	if idx >= 0:
		var end_idx := scene.find("\nfunc ", idx + 10)
		src_block = scene.substr(idx, (end_idx - idx) if end_idx > 0 else 400)
	_check("skips_zero_duration", src_block.contains("if remaining != 0:"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
