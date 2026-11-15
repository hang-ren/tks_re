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
	# 第三段（容易被漏掉的一段）：再对 16 个固定槽位做一次位掩码改写。
	#   i' = i * 0x0B + 3            （步长 11，从 3 开始，共 16 个）
	#   mask_and 从 0xFFFF 起每步右移 1，mask_or 从 0x8000 起每步右移 1
	#   即 buf[i'] = (buf[i'] & mask_and) | mask_or
	# 这一段用实机的 250 项缓冲做过校验：漏掉它会有 16 项（恰好间隔 11）不符。
	var mask_and := 0xFFFF
	var mask_or := 0x8000
	for i in 16:
		var slot := i * 11 + 3
		if slot < BUF_SIZE:
			_buf[slot] = (_buf[slot] & mask_and) | mask_or
		mask_and = mask_and >> 1
		mask_or = mask_or >> 1

## 原版 `452948`：32 位 LCG，返回高 16 位的低 15 位。
func _lcg_step() -> int:
	_seed = (_seed * 0x015A4E35 + 1) & 0xFFFFFFFF
	return (_seed >> 16) & 0x7FFF

## 实机采集的真实初始化结果（Win11 原版 TKS.TMP0，0xA2C6AC 起 250 项），
## 用于端到端校验 seed()。对应 LCG 终态 0x13BF6B9D、初始种子 0x4AE1。
const REAL_BUFFER := [
19194,27890,41192,57075,30771,1681,23628,39273,3414,49401,
29196,15607,62217,44022,20350,24373,41661,16106,65318,8815,
1613,11286,3962,17039,36052,14888,17621,46666,28879,20486,
29369,45195,27508,7898,6217,3613,4434,38494,7174,64411,
21546,36713,49865,24477,58892,55482,32258,3356,31158,37381,
60719,16934,7209,33084,11935,22217,41869,19999,1897,32825,
61255,20487,19111,40003,62808,23023,30712,63735,39161,707,
10549,60562,34421,6125,12147,4521,36934,8222,57145,62365,
371,42074,7171,14139,55593,41287,4855,35762,17304,21174,
32998,186,9233,50034,8070,5890,5213,15177,5614,31707,
48480,14169,83,59684,52463,22685,8961,2165,52462,62648,
48285,16527,6062,32,27545,61444,58758,61390,11000,20515,
44976,43013,59972,35878,21,24288,9421,55455,43068,9217,
23587,5920,8384,36792,4566,10,1105,37776,7277,7512,
27453,19744,29604,9676,7710,50960,7,65242,56695,21610,
47387,30452,24202,29219,24699,32982,31100,3,57843,64754,
50348,47407,51343,28446,39248,41847,29239,27772,1,20191,
44717,52650,44650,41967,13768,28971,51836,41377,20719,39446,
53556,15026,54232,14077,64223,6440,49282,40224,8333,62500,
45681,33747,45413,25578,27945,52269,29000,57390,10734,24818,
15530,21665,32954,15043,19885,30652,34943,54404,15999,20428,
2718,7182,50421,4671,58791,43799,25448,51501,64339,21598,
35536,27434,50623,53530,59936,53579,61419,39589,59105,46967,
36211,48229,64274,13039,52620,10747,29758,19232,50497,58800,
53215,41129,44272,796,45299,20136,11520,53784,10973,29258]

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

## 内部状态摘要（覆盖 seed/idx/缓冲）。每次取值都会变，
## 便于探针判断"这一轮有没有掷过骰子"（等价于内置 `rng.state` 的用途）。
func state_value() -> int:
	var acc := _seed ^ (_idx * 0x9E3779B1)
	for i in _buf.size():
		acc = (acc * 31 + _buf[i]) & 0x7FFFFFFF
	return acc

## 与 `RandomNumberGenerator.randi_range` 同名的兼容接口（闭区间 [from, to]）。
## 让既有调用点可以只换参数类型、不用改方法名；底层走原版 `452AC0`。
## **注意**：这只是同名，序列与原版一致而**不与 Godot 内置一致**——
## 这正是本类的目的。
func randi_range(from: int, to: int) -> int:
	return range_int(from, to)

## Fisher-Yates 洗牌，用**本类的原版流**而不是 Godot 内置流。
## 原版不需要洗牌函数：它用 452AC0 抽下标来做同样的事，
## 这里保持"从同一条流取数"的语义，不引入第二个随机源。
func shuffle_array(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := next_mod(i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

## 与 `RandomNumberGenerator.randomize` 同名：用当前时间重新播种。
## 原版每次进战斗都会初始化一次 PRNG（4529D8），对应这里。
func randomize() -> void:
	reseed(int(Time.get_ticks_usec()) & 0x7FFFFFFF)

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
