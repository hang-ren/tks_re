class_name TksRandom
extends RefCounted
## 原版随机数发生器（忠实复刻 `sub_452968` / `452948` / `4529D8` / `452AC0`）。
##
## 为什么必须复刻而不是用 Godot 的 randi_range：
##   台账里 A04/A05/A06/A07/A09c 等多条都写着「原版随机序列仍待核」——
##   因为它们全部经过这个 PRNG。用内置随机数会让**每一次随机判定都不同**，
##   战斗伤害浮动、逃跑成败、掉落、AI 选招都无法与原版对齐或复现。
##
## 结构（滞后 103 的 XOR 斐波那契）：
##   `452968`：
##     local_2 = idx < 0x93 ? idx + 0x67 : idx - 0x93      # 0x93=147, 0x67=103
##     out     = buf[idx] XOR buf[local_2]
##     idx += 1; if idx > 0xF8: idx = 0                    # 0xF8=248
##   即 250 个 ushort 的环形缓冲（初始化写 0xFA 个），取值只用 0..248。
##
##   `452948`（LCG 步进，初始化期间用）：
##     seed = seed * 0x015A4E35 + 1
##     return (seed >> 16) & 0x7FFF
##
##   `4529D8`（初始化）：
##     buf[i] = step() for i in 0..249
##     if 该项的 step() > 0x4000: buf[i] |= 0x8000   ← 注意顺序：先填值再判定
##     idx = 0
##
##   `452AC0(n)`（拒绝采样取模）：
##     n == 0 → 0
##     循环直到 v < (0xFFFF / n) * n，返回 v % n

const BUF_SIZE := 250
const LAG := 103
const WRAP_AT := 248

var _buf := PackedInt32Array()
var _idx := 0
var _seed := 0

func _init(seed_value: int = 0) -> void:
	_buf.resize(BUF_SIZE)
	if seed_value == 0:
		seed_value = int(Time.get_ticks_usec()) & 0x7FFFFFFF
	reseed(seed_value)

## 原版 `4529D8`：用给定种子重建缓冲。
func reseed(seed_value: int) -> void:
	_seed = seed_value & 0xFFFFFFFF
	_idx = 0
	for i in BUF_SIZE:
		_buf[i] = _lcg_step()
	# 原版对每个槽位再取一次 step()，若 > 0x4000 则把最高位置 1。
	# 这是**独立的一次抽样**，不是复用上面那个值。
	for i in BUF_SIZE:
		if _lcg_step() > 0x4000:
			_buf[i] = _buf[i] | 0x8000

## 原版 `452948`：32 位 LCG，返回高 16 位的低 15 位。
func _lcg_step() -> int:
	_seed = (_seed * 0x015A4E35 + 1) & 0xFFFFFFFF
	return (_seed >> 16) & 0x7FFF

## 原版 `452968`：取一个 ushort。
func next_raw() -> int:
	var other := _idx + 0x67 if _idx < 0x93 else _idx - 0x93
	var value := _buf[_idx] ^ _buf[other]
	_idx += 1
	if _idx > WRAP_AT:
		_idx = 0
	return value & 0xFFFF

## 原版 `452AC0(n)`：拒绝采样取模，保证均匀。
##   bound <= 0 时返回 0（原版 param_1 == 0 分支）。
func next_mod(bound: int) -> int:
	if bound <= 0:
		return 0
	var limit := (0xFFFF / bound) * bound
	var value := 0
	# 原版是 do-while：至少取一次。
	for _guard in 1024:
		value = next_raw()
		if value < limit:
			return value % bound
	# 极端情况下限流，按最后一次取值返回，避免死循环。
	return value % bound

## 便捷：闭区间 [a, b]。原版常见写法是 `452AC0(b - a + 1) + a`。
func range_int(a: int, b: int) -> int:
	if b < a:
		var swap := a
		a = b
		b = swap
	return a + next_mod(b - a + 1)

## 便捷：百分比判定，`452AC0(1000) < permille` 等价写法。
func percent(permille: int) -> bool:
	return next_mod(1000) < permille

## 调试/测试用：导出当前内部状态，便于和运行中的原版比对。
func snapshot() -> Dictionary:
	return {"seed": _seed, "idx": _idx, "buf": _buf.duplicate()}

func restore(state: Dictionary) -> void:
	_seed = int(state.get("seed", 0))
	_idx = int(state.get("idx", 0))
	_buf = (state.get("buf", PackedInt32Array()) as PackedInt32Array).duplicate()
	if _buf.size() != BUF_SIZE:
		_buf.resize(BUF_SIZE)
