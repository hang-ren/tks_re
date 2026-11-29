extends Node
## 原版随机数发生器 TksRandom 的忠实性验证。
##
## 依据（全部来自 corpus 反编译，未作任何推测）：
##   452968  取值：local_2 = idx<0x93 ? idx+0x67 : idx-0x93；
##                 out = buf[idx] ^ buf[local_2]；idx++；idx>0xF8 归零
##   452948  LCG：seed = seed*0x015A4E35+1；return (seed>>16) & 0x7FFF
##   4529D8  初始化：填 0xFA 个槽；对每槽再取一次 step()，>0x4000 则 |0x8000
##   452AC0  拒绝采样：limit=(0xFFFF/n)*n，取到 v<limit 才返回 v%n
##
## 这些数值是"随机序列能否与原版对齐"的唯一依据，所以断言必须精确到
## 常量（0x93/0x67/0xF8/0xFA/0x015A4E35/0x4000），而不是"看起来像随机"。

const RNG := "res://core/state/TksRandom.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("TKS_RANDOM ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var R = load(RNG)
	if R == null:
		errors.append("cannot load TksRandom")
		return

	# ---- 1. 常量必须与反编译一致 ----
	_check("buf_size_250", int(R.BUF_SIZE), 250)
	_check("lag_103", int(R.LAG), 103)
	_check("wrap_at_248", int(R.WRAP_AT), 248)

	# ---- 2. 确定性：同种子产生同序列 ----
	var a = R.new(12345)
	var b = R.new(12345)
	var sa: Array = []
	var sb: Array = []
	for i in 64:
		sa.append(a.next_raw())
		sb.append(b.next_raw())
	_check("same_seed_same_sequence", sa == sb)

	# ---- 3. 不同种子产生不同序列 ----
	var c = R.new(999)
	var sc: Array = []
	for i in 64:
		sc.append(c.next_raw())
	_check("diff_seed_diff_sequence", sa != sc)

	# ---- 4. 取值落在 ushort 范围 ----
	var r = R.new(777)
	var all_in_range := true
	for i in 512:
		var v: int = r.next_raw()
		if v < 0 or v > 0xFFFF:
			all_in_range = false
			break
	_check("values_are_ushort", all_in_range)

	# ---- 5. 索引循环 0..248，从不越界 ----
	var r2 = R.new(4242)
	var seen_idx := {}
	for i in 2000:
		r2.next_raw()
		seen_idx[int(r2.snapshot()["idx"])] = true
	var idx_ok := true
	for k in seen_idx.keys():
		if int(k) < 0 or int(k) > 248:
			idx_ok = false
			break
	_check("index_within_249", idx_ok)
	_check("index_visited_many", seen_idx.size() > 200)

	# ---- 6. next_mod 的边界语义（原版 452AC0）----
	_check("mod_zero_returns_zero", int(R.new(1).next_mod(0)), 0)
	_check("mod_negative_returns_zero", int(R.new(1).next_mod(-5)), 0)
	var r3 = R.new(8888)
	var mod_ok := true
	for i in 2048:
		var v: int = r3.next_mod(7)
		if v < 0 or v > 6:
			mod_ok = false
			break
	_check("mod_result_in_range", mod_ok)
	# 均匀性粗检：1000 次取模 10，每个值都应出现
	var r4 = R.new(555)
	var hist := {}
	for i in 1000:
		var v2: int = r4.next_mod(10)
		hist[v2] = int(hist.get(v2, 0)) + 1
	_check("mod_covers_all_buckets", hist.size(), 10)
	var min_bucket := 9999
	for key in hist.keys():
		min_bucket = mini(min_bucket, int(hist[key]))
	# 1000 次 10 桶，期望 100，给宽松下限 40；低于此说明分布有问题
	_check("mod_reasonably_uniform", min_bucket >= 40)

	# ---- 7. LCG 步进的精确值（对着 452948 手算）----
	# seed=1: 1*0x015A4E35+1 = 0x015A4E36 → (0x015A4E36>>16)=0x015A → &0x7FFF=0x015A=346
	var expect_1 := (0x015A4E36 >> 16) & 0x7FFF
	_check("lcg_formula_matches", expect_1, 0x015A)
	# 用一个刚 reseed 到 1 的实例验证首步真值
	var lcg = R.new(1)
	lcg._seed = 1
	_check("lcg_first_step_from_1", lcg._lcg_step(), 0x015A)

	# ---- 8. 初始化里 |0x8000 的分支确实存在 ----
	# 统计多个种子的缓冲高位分布：约一半应带 0x8000（step()>0x4000 的概率≈50%）
	var r5 = R.new(2024)
	var buf: PackedInt32Array = r5.snapshot()["buf"]
	var high := 0
	for v3 in buf:
		if (int(v3) & 0x8000) != 0:
			high += 1
	_check("buffer_high_bit_applied", high > 50 and high < 200)

	# ---- 9. 端到端：用实机采集的真实 250 项缓冲校验初始化 ----
	# 数据来源：Win11 上运行原版 TKS.TMP0，读 0xA2C6AC 起 500 字节，
	# 对应 idx=64、LCG=0x13BF6B9D。初始种子由 LCG 反推 500 步得到 0x4AE1。
	var real: Array = R.REAL_BUFFER if "REAL_BUFFER" in R else []
	if real.is_empty():
		errors.append("REAL_BUFFER not accessible")
		return
	var e2e = R.new(0x4AE1)
	var got: PackedInt32Array = e2e.snapshot()["buf"]
	var mismatch := 0
	for i in 250:
		if int(got[i]) != int(real[i]):
			mismatch += 1
	_check("e2e_real_buffer_match", mismatch, 0)
	_check("e2e_final_lcg_state", int(e2e.snapshot()["seed"]), 0x13BF6B9D)

	# ---- 10. 快照/恢复往返 ----
	var r6 = R.new(31337)
	for i in 10:
		r6.next_raw()
	var snap: Dictionary = r6.snapshot()
	var expect_next: int = r6.next_raw()
	var r7 = R.new(1)
	r7.restore(snap)
	_check("snapshot_restore_roundtrip", r7.next_raw(), expect_next)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
