class_name GameTextParser
extends RefCounted
## TKT 文字与控制码解析。运行时变量与姓名由调用方提供。

const FCOLOR_TABLE := {
	1: 0x0000, 2: 0x8410, 3: 0x8000, 4: 0x8400, 5: 0x0400, 6: 0x0410, 7: 0x0010,
	8: 0x8010, 9: 0x8200, 10: 0x8008, 11: 0x4400, 12: 0x0408, 13: 0x4010, 14: 0x0210,
	15: 0x0000, 16: 0x0000, 17: 0xF79B, 18: 0xC618, 19: 0xF800, 20: 0xFFE0,
	21: 0x07E0, 22: 0x07FF, 23: 0x001F, 24: 0xF81F, 25: 0xFC08, 26: 0xFA10,
	27: 0x87E8, 28: 0x47F0, 29: 0x821F, 30: 0x441F, 31: 0x31EA, 32: 0xFFFF,
}

static func display_text(texts: Dictionary, text_id: int) -> String:
	var raw := String(texts.get(str(text_id), ""))
	raw = raw.replace("\r", "")
	var out := ""
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code == 10:
			out += "\n"
		elif code >= 32:
			out += raw.substr(i, 1)
	return out.strip_edges()

static func fcolor(index: int) -> Color:
	var v: int = int(FCOLOR_TABLE.get(index, 0xF79B))
	var r := (v >> 11) & 0x1F
	var g := (v >> 5) & 0x3F
	var b := v & 0x1F
	return Color(((r << 3) | (r >> 2)) / 255.0, ((g << 2) | (g >> 4)) / 255.0, ((b << 3) | (b >> 2)) / 255.0)

## 原版 sub_409C60 + sub_44E49C：把 TKT 文本流按控制码展开成「文字 + 颜色」分段，
## 供对话框/提示条按原版配色渲染。返回 [{ "text": String, "color": int }]，
## color 为 FCOLOR 调色板索引（17=米白, 19=纯红, 20=纯黄, 23=纯蓝, 26=玫红）。
static func display_segments(texts: Dictionary, text_id: int, default_color: int, variable_value: Callable, player_name: Callable) -> Array:
	return _expand_segments(String(texts.get(str(text_id), "")), default_color, 0, texts, variable_value, player_name)

static func _expand_segments(raw: String, default_color: int, depth: int, texts: Dictionary, variable_value: Callable, player_name: Callable) -> Array:
	var segments: Array = []
	var color := default_color
	var buf := ""
	var i := 0
	var n := raw.length()
	while i < n:
		var code := raw.unicode_at(i)
		if code == 10:
			buf += "\n"
			i += 1
			continue
		if code >= 32:
			buf += raw.substr(i, 1)
			i += 1
			continue
		# 控制码：单字节参数（0x14 为双字节）
		var param := 0
		var consumed := 2
		match code:
			0x01:  # FRESET
				segments.append_array(_flush_segment(buf, color))
				buf = ""
				param = raw.unicode_at(i + 1) if i + 1 < n else 1
				# 1 全部恢复 / 2 恢复颜色：颜色回默认；3/4 只动字号字体，对话框不区分
				if param == 1 or param == 2:
					color = default_color
			0x02:  # FCOLOR
				segments.append_array(_flush_segment(buf, color))
				buf = ""
				color = raw.unicode_at(i + 1) if i + 1 < n else default_color
			0x03:  # FCOLORD(r,g,b)：编码器不产生（sub_4019D0 从 0x02 直接跳到 0x04），仅跳过
				consumed = 4
			0x04, 0x05:  # FSIZE / FTYPE：对话框固定字号字体，忽略
				consumed = 2
			0x14:  # TEXT：展开另一条 TKT
				segments.append_array(_flush_segment(buf, color))
				buf = ""
				if i + 2 < n and depth < 4:
					var sub_id := raw.unicode_at(i + 1) | (raw.unicode_at(i + 2) << 8)
					segments.append_array(_expand_segments(String(texts.get(str(sub_id), "")), color, depth + 1, texts, variable_value, player_name))
				consumed = 3
			0x15:  # VARNUM：变量值；255 是 word_75607E（last_acq）的内存别名
				if i + 1 < n:
					buf += str(int(variable_value.call(_ctrl_param(raw.unicode_at(i + 1)))))
			0x16:  # VARTXT：变量值当 TKT ID
				segments.append_array(_flush_segment(buf, color))
				buf = ""
				if i + 1 < n and depth < 4:
					var vid := int(variable_value.call(_ctrl_param(raw.unicode_at(i + 1))))
					segments.append_array(_expand_segments(String(texts.get(str(vid), "")), color, depth + 1, texts, variable_value, player_name))
			0x1D:  # NAME：1=姓 2=名
				if i + 1 < n:
					var who: String = player_name.call()
					buf += who.substr(0, 1) if raw.unicode_at(i + 1) == 1 else who.substr(1)
			_:
				consumed = 2
		i += consumed
	segments.append_array(_flush_segment(buf, color))
	return segments

static func _flush_segment(buf: String, color: int) -> Array:
	if buf.is_empty():
		return []
	return [{"text": buf, "color": color}]

## 控制码参数是 0x01..0xFF 的原始字节；提取脚本按 Big5 解码时 0xFF 落在替换符 U+FFFD，
## 这里折回字节值。VARNUM/VARTXT 用 255 指向 word_75607E（last_acq）。
static func _ctrl_param(value: int) -> int:
	if value == 0xFFFD:
		return 0xFF
	return value

## 分段转 BBCode（RichTextLabel 用）；纯文本场景仍走 display_text。
static func segments_to_bbcode(segments: Array) -> String:
	var out := ""
	for seg in segments:
		var text := String(seg["text"])
		if text.is_empty():
			continue
		var hex := fcolor(int(seg["color"])).to_html(false)
		out += "[color=#%s]%s[/color]" % [hex, text.replace("[", "[lb]")]
	return out

static func segments_plain_text(segments: Array) -> String:
	var out := ""
	for seg in segments:
		out += String(seg["text"])
	return out

## 原版 sub_418C90 用 "%-10.10s%4d" 直接打印 TKT 原始字节，
## 292/350 个技能名带前导 ASCII 空格，必须原样保留（只去换行与控制符）。
static func display_text_raw(texts: Dictionary, text_id: int) -> String:
	var raw := String(texts.get(str(text_id), ""))
	raw = raw.replace("\r", "")
	var out := ""
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code == 10:
			out += "\n"
		elif code >= 32:
			out += raw.substr(i, 1)
	return out
