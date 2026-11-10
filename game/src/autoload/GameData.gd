extends Node
## Static game data extracted from the original TKMat / TKD / TKT / TKS data.

var scene_manifest: Array = []
var scenes: Dictionary = {}
var entities: Dictionary = {}
var defines: Dictionary = {}
var defunits: Dictionary = {}
var texts: Dictionary = {}
var entity_scripts: Dictionary = {}
var cha_manifest: Dictionary = {}
var ani_manifest: Dictionary = {}
var item_records: Dictionary = {}
var item_by_index: Array = []
var mu_icon_frames: Array = []
var skill_records: Dictionary = {}
var warpc_records: Dictionary = {}
var tkkon_records: Array = []
var tkact_records: Array = []
var battle_records: Dictionary = {}
var shop_records: Array = []
var warway_records: Dictionary = {}
var entity_to_character: Dictionary = {}
## 原版 byte_755B74[250]：场景 → BGM，取自真实存档 BlockA +0x5C
var scene_bgm_table: Array = []

var speaker_names: Dictionary = {
	0: "我",
	## 实体 20 是 type=20（Ani 特效对象，不是角色），Cha 块映射覆盖不到，只能直接命名。
	## Black 开场三仙里 21/23 是 type=200，由 SAGE_CHA_BLOCKS 按 Cha 块 33/34 自动解析。
	20: "南华老仙",
	309: "？？？",
}

func _ready() -> void:
	_load_all()

func _load_all() -> void:
	scene_manifest = Assets.load_json("grp/sc/manifest.json")
	if scene_manifest == null:
		scene_manifest = []
	for record in scene_manifest:
		if String(record.get("type", "")) == "image":
			scenes[int(record.scene_id)] = record

	var entity_list: Array = Assets.load_json("data/tkmat.json")
	if entity_list == null:
		entity_list = []
	for record in entity_list:
		entities[int(record.index)] = record

	var define_list: Array = Assets.load_json("text/tkd_defines_sc.json")
	if define_list == null:
		define_list = []
	for record in define_list:
		defines[int(record.id)] = record
	_apply_script_patches()

	texts = Assets.load_json("text/tkt_sc_by_id.json")
	if texts == null:
		texts = {}

	var defunit_list: Array = Assets.load_json("data/tkdefunit.json")
	if defunit_list == null:
		defunit_list = []
	for record in defunit_list:
		var define_id := int(record.define_id)
		defunits[int(record.index)] = record
		if define_id == 0:
			continue
		var entity_id := define_id >> 16
		if not entity_scripts.has(entity_id):
			entity_scripts[entity_id] = []
		entity_scripts[entity_id].append(define_id)

	cha_manifest = Assets.load_json("jvg/Cha/manifest.json")
	ani_manifest = Assets.load_json("jvg/Ani/manifest.json")
	if cha_manifest == null:
		cha_manifest = {"blocks": []}
	if ani_manifest == null:
		ani_manifest = {"blocks": []}

	var item_list: Array = Assets.load_json("data/tkitem.json")
	if item_list == null:
		item_list = []
	for record in item_list:
		item_records[int(record.item_id)] = record
		item_by_index.append(record)

	var skill_list: Array = Assets.load_json("data/tkskill.json")
	if skill_list == null:
		skill_list = []
	for record in skill_list:
		skill_records[int(record.index)] = record

	var warpc_list: Array = Assets.load_json("data/warpc.json")
	if warpc_list == null:
		warpc_list = []
	for record in warpc_list:
		warpc_records[int(record.index)] = record
		var linked := int(record.get("entity_link", 0))
		if linked > 0:
			entity_to_character[linked] = int(record.index)

	tkkon_records = Assets.load_json("data/tkkon.json")
	if tkkon_records == null:
		tkkon_records = []
	tkact_records = Assets.load_json("data/tkact.json")
	if tkact_records == null:
		tkact_records = []

	var battle_list: Array = Assets.load_json("data/wardata.json")
	if battle_list == null:
		battle_list = []
	for record in battle_list:
		battle_records[int(record.battle_id)] = record

	shop_records = Assets.load_json("data/tkshop.json")
	if shop_records == null:
		shop_records = []

	var warway_list: Array = Assets.load_json("data/warway.json")
	if warway_list == null:
		warway_list = []
	for record in warway_list:
		warway_records[int(record.map_id)] = record

	var bgm_list: Array = Assets.load_json("data/scene_bgm.json")
	if bgm_list != null:
		scene_bgm_table = bgm_list

func entity(id: int) -> Dictionary:
	return entities.get(id, {})

func scene(id: int) -> Dictionary:
	return scenes.get(id, {})

func scene_name(id: int) -> String:
	return String(scene(id).get("name", ""))

func scene_entities(scene_id: int) -> Array:
	var result: Array = []
	for record in entities.values():
		var type_id := int(record.type)
		if type_id == 0:
			continue
		var owner_scene := int(record.scene)
		var override: Dictionary = GameState.entity_overrides.get(int(record.index), {})
		var is_here := override.has("scene") and int(override["scene"]) == scene_id
		if owner_scene == -1 or owner_scene == scene_id or is_here:
			result.append(record.duplicate(true))
	result.sort_custom(func(a, b): return int(a.index) < int(b.index))
	return result

func cha_frames(block: int) -> Array:
	var blocks: Array = cha_manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return []
	return blocks[block].get("frames", [])

func ani_frames(block: int) -> Array:
	var blocks: Array = ani_manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return []
	return blocks[block].get("frames", [])

## TKMat 的 d14（帧索引）对 type=200 存的是 **Cha.JVG 全局帧号**：跨块累加计数。
## 例：南华老仙 #305 cha=32 frame=929 -> 全局第 929 帧落在块 32 的第 14 帧。
## 直接当作块内下标会让 973 个 type=200 实体全部越界。
func cha_local_frame(block: int, global_frame: int) -> int:
	var blocks: Array = cha_manifest.get("blocks", [])
	if block < 0 or block >= blocks.size() or global_frame < 0:
		return global_frame
	return global_frame - cha_block_base(block)

## 块在整张 Cha.JVG 中的全局首帧号（跨块累加），即原版 SetChaPic 写入的 d52。
func cha_block_base(block: int) -> int:
	var blocks: Array = cha_manifest.get("blocks", [])
	if block <= 0 or blocks.is_empty():
		return 0
	var base := 0
	for i in mini(block, blocks.size()):
		base += (blocks[i].get("frames", []) as Array).size()
	return base

var _cursor_manifest: Dictionary = {}

## Cur.JVG：鼠标/行走光标精灵（22 块）。SetCursor(1,3,*) 用块 1 的帧。
func cursor_frames(block: int) -> Array:
	if _cursor_manifest.is_empty():
		var manifest = Assets.load_json("jvg/Cur/manifest.json")
		_cursor_manifest = manifest if manifest != null else {"blocks": []}
	var blocks: Array = _cursor_manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return []
	return blocks[block].get("frames", [])

func script_for_entity(id: int) -> int:
	if not entity_scripts.has(id):
		return -1
	var list: Array = entity_scripts[id]
	var fallback := -1
	for define_id in list:
		var block := int(define_id) & 0xFFFF
		if block == 0:
			return int(define_id)
		if fallback == -1:
			fallback = int(define_id)
	return fallback

func entity_raw_value(id: int, index: int, fallback: int = 0) -> int:
	var record: Dictionary = entities.get(id, {})
	var raw: Array = record.get("raw", [])
	if index < 0 or index >= raw.size():
		return fallback
	return int(raw[index])

func entity_max_stage(id: int, chain: int) -> int:
	return entity_raw_value(id, 30 + chain)

func entity_chain_head(id: int, chain: int) -> int:
	return entity_raw_value(id, 39 + chain)

func chain_define_id(head_index: int, stage: int) -> int:
	if head_index <= 0 or stage <= 0 or not defunits.has(head_index):
		return -1
	var index := head_index
	var step := 1
	while step < stage:
		var record: Dictionary = defunits.get(index, {})
		var next_index := int(record.get("next", 0))
		if next_index == 0 or not defunits.has(next_index):
			return -1
		index = next_index
		step += 1
	var target: Dictionary = defunits.get(index, {})
	return int(target.get("define_id", -1))

## 重制版对原版脚本的数值补丁（资产文件本身不改，只改内存里的脚本文本）。
## 94109954 = 司礼监交回蜀国回信的结算段：原版仅 GetItem(10000,300)。
const SCRIPT_PATCHES := {
	94109954: [
		["GetItem(10000,300)", "GetItem(10000,600)\n  AddTeamJP(50)"],
	],
}

func _apply_script_patches() -> void:
	for define_id in SCRIPT_PATCHES:
		var record: Dictionary = defines.get(define_id, {})
		if record.is_empty():
			continue
		var body := String(record.get("body", ""))
		var original := body
		for patch in SCRIPT_PATCHES[define_id]:
			body = body.replace(String(patch[0]), String(patch[1]))
		if body != original:
			record["body"] = body

func entity_stage_define(id: int, chain: int, stage: int) -> int:
	var head := entity_chain_head(id, chain)
	if head <= 0:
		return -1
	return chain_define_id(head, stage)

func define_body(define_id: int) -> String:
	var record: Dictionary = defines.get(define_id, {})
	return String(record.get("body", ""))

func display_text(text_id: int) -> String:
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

## 原版 dword_A2C524[32]（RGB565）：FCOLOR 控制码与 SysTalk 的 color 参数都查这张表。
## 只收录数据里实际出现的索引，其余按调色板原值补全。
const FCOLOR_TABLE := {
	1: 0x0000, 2: 0x8410, 3: 0x8000, 4: 0x8400, 5: 0x0400, 6: 0x0410, 7: 0x0010,
	8: 0x8010, 9: 0x8200, 10: 0x8008, 11: 0x4400, 12: 0x0408, 13: 0x4010, 14: 0x0210,
	15: 0x0000, 16: 0x0000, 17: 0xF79B, 18: 0xC618, 19: 0xF800, 20: 0xFFE0,
	21: 0x07E0, 22: 0x07FF, 23: 0x001F, 24: 0xF81F, 25: 0xFC08, 26: 0xFA10,
	27: 0x87E8, 28: 0x47F0, 29: 0x821F, 30: 0x441F, 31: 0x31EA, 32: 0xFFFF,
}

static func fcolor(index: int) -> Color:
	var v: int = int(FCOLOR_TABLE.get(index, 0xF79B))
	var r := (v >> 11) & 0x1F
	var g := (v >> 5) & 0x3F
	var b := v & 0x1F
	return Color(((r << 3) | (r >> 2)) / 255.0, ((g << 2) | (g >> 4)) / 255.0, ((b << 3) | (b >> 2)) / 255.0)

## 原版 sub_409C60 + sub_44E49C：把 TKT 文本流按控制码展开成「文字 + 颜色」分段，
## 供对话框/提示条按原版配色渲染。返回 [{ "text": String, "color": int }]，
## color 为 FCOLOR 调色板索引（17=米白, 19=纯红, 20=纯黄, 23=纯蓝, 26=玫红）。
func display_segments(text_id: int, default_color: int = 17) -> Array:
	return _expand_segments(String(texts.get(str(text_id), "")), default_color, 0)

func _expand_segments(raw: String, default_color: int, depth: int) -> Array:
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
					segments.append_array(_expand_segments(String(texts.get(str(sub_id), "")), color, depth + 1))
				consumed = 3
			0x15:  # VARNUM：变量值；255 是 word_75607E（last_acq）的内存别名
				if i + 1 < n:
					buf += str(_ctrl_value(_ctrl_param(raw.unicode_at(i + 1))))
			0x16:  # VARTXT：变量值当 TKT ID
				segments.append_array(_flush_segment(buf, color))
				buf = ""
				if i + 1 < n and depth < 4:
					var vid := _ctrl_value(_ctrl_param(raw.unicode_at(i + 1)))
					segments.append_array(_expand_segments(String(texts.get(str(vid), "")), color, depth + 1))
			0x1D:  # NAME：1=姓 2=名
				if i + 1 < n:
					var who := GameState.player_name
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

## 槽 255 是 word_75607E（最近获得的物品 TKT ID / 金钱数量），其余走事件变量表。
static func _ctrl_value(slot: int) -> int:
	if slot == 255:
		return GameState.last_acquired
	return GameState.get_var(slot)

## 分段转 BBCode（RichTextLabel 用）；纯文本场景仍走 display_text。
func segments_to_bbcode(segments: Array) -> String:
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
func display_text_raw(text_id: int) -> String:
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

func skill_display_name(skill_id: int) -> String:
	var record := skill(skill_id)
	if record.is_empty():
		return "未知技能"
	var raw := display_text_raw(int(record.skill_text_id))
	var line := raw.split("\n")[0] if raw.contains("\n") else raw
	return line.strip_edges(true, false)

func speaker_name(id: int) -> String:
	if speaker_names.has(id):
		return String(speaker_names[id])
	var character_id := character_for_entity(id)
	if character_id >= 0:
		return character_name(character_id)
	# 原版 TalkA/TalkB 的说话人名取自实体造型：type=200 查 Cha.JVG 块对应的角色。
	var sage := sage_name_for_entity(id)
	if not sage.is_empty():
		return sage
	var by_cha := character_for_cha_block(id)
	if by_cha >= 0:
		return character_name(by_cha)
	return "？？？"

## Cha.JVG 块 -> 角色 id。块 1..30 与 WarPC 1..30 一一对应（用 30 条 entity_link
## 交叉验证）；32/33/34 是南华老仙/左慈/于吉，全游戏有 23 个实体复用这三块
## （场景 1/2/3/4/5/7/180/209），三位散仙不在 WarPC 内，用 speaker_names 兜底。
## 块 0 与 147 是“通用/玩家默认造型”，上百个角色共用，不能据此判定身份。
func character_for_cha_block(entity_id: int) -> int:
	var record := entity(entity_id)
	if record.is_empty():
		return -1
	if int(record.get("type", 0)) != 200:
		return -1
	var raw: Array = record.get("raw", [])
	if raw.size() <= 51:
		return -1
	var cha_block := int(raw[51])
	if cha_block < 1 or cha_block > 30:
		return -1
	return cha_block - 1

## 三仙的 Cha 块是固定的三块，散仙身份只由造型决定，与具体实体编号无关。
const SAGE_CHA_BLOCKS := {32: "南华老仙", 33: "左慈", 34: "于吉"}
## 三仙的 Ani 块（type=20 特效体，场景 2 召唤时是 38/39/40）：
## 27=南华老仙、26=左慈、25=于吉（逐帧看图确认）。
const SAGE_ANI_BLOCKS := {27: "南华老仙", 26: "左慈", 25: "于吉"}

func sage_name_for_entity(entity_id: int) -> String:
	var record := entity(entity_id)
	if record.is_empty():
		return ""
	var raw: Array = record.get("raw", [])
	if raw.size() <= 64:
		return ""
	if int(record.get("type", 0)) == 200:
		return String(SAGE_CHA_BLOCKS.get(int(raw[51]), ""))
	# type=20 的实体没有 Cha 造型，只能按 Ani 块判定（三仙施法体）。
	return String(SAGE_ANI_BLOCKS.get(int(raw[64]), ""))

func item_icon_texture(icon_value: int) -> Texture2D:
	return mu_frame_texture(icon_value + 130)

## 原版 sub_4188D4：状态图标精灵索引 = 状态 ID + 241（Mu.jvg 帧号）。
func status_icon_texture(status_id: int) -> Texture2D:
	return mu_frame_texture(status_id + 242)

func mu_frame_texture(index: int) -> Texture2D:
	if mu_icon_frames.is_empty():
		var manifest = Assets.load_json("jvg/Mu/manifest.json")
		if manifest == null:
			return null
		for block in manifest.get("blocks", []):
			for frame in block.get("frames", []):
				mu_icon_frames.append(String(frame.get("png", "")))
	if index < 0 or index >= mu_icon_frames.size():
		return null
	var png := String(mu_icon_frames[index])
	if png.is_empty():
		return null
	return Assets.load_texture("jvg/Mu/" + png)

func item(item_id: int) -> Dictionary:
	return item_records.get(item_id, {})

func item_at_index(index: int) -> Dictionary:
	if index < 0 or index >= item_by_index.size():
		return {}
	return item_by_index[index]

func item_name(item_id: int) -> String:
	if item_id == 10000:
		return "银两"
	var record := item(item_id)
	if record.is_empty():
		return "未知物品"
	return display_text(int(record.name_id))

func item_description(item_id: int) -> String:
	var record := item(item_id)
	if record.is_empty():
		return ""
	return display_text(int(record.desc_id))

## 物品附加属性（「隐藏属性」）的展示文本：只保留原版描述里没写到的项，
## 由菜单在独立的「附加属性」格里显示，不挤占原版描述框。
func item_extra_description(item_id: int) -> String:
	var record := item(item_id)
	if record.is_empty():
		return ""
	var base := display_text(int(record.desc_id))
	var merged: Array = []
	for line in item_bonus_lines(item_id):
		var parts: String = _bonus_items_covered(base, String(line))
		if parts.is_empty():
			continue
		merged.append(parts)
	return "\n".join(merged)

## 把一条加成文案（「属性：防御+8　闪避+8　体质+1」）逐项和原版描述比对，
## 只返回描述里没写到的那些项（保持原格式）；全部写过则返回空串。
func _bonus_items_covered(desc: String, line: String) -> String:
	var normalized := desc.replace("＋", "+").replace("　", " ").replace("、", " ").replace("，", " ")
	var start := line.find("：")
	if start < 0:
		return line
	var prefix := line.substr(0, start + 1)
	var body := line.substr(start + 1)
	var items := body.split("　", false)
	var missing: Array = []
	for raw_item in items:
		var token := String(raw_item).strip_edges()
		var digits := ""
		for i in range(token.length() - 1, -1, -1):
			var ch := token[i]
			if ch == "+" or ch == "-" or (ch >= "0" and ch <= "9"):
				digits = ch + digits
			else:
				break
		var label := token.substr(0, token.length() - digits.length()).strip_edges()
		if label.is_empty() or digits.is_empty() or not normalized.contains(label + digits):
			missing.append(token)
	if missing.is_empty():
		return ""
	return prefix + "　".join(missing)

## 物品的「隐藏属性加成」文本：TKItem 的直加字段 + attach_skill 指向的被动技能加成。
## 原版菜单不展示这些数字（只在装备/战斗内部生效），重制版把它们写成文字附在描述后。
func item_bonus_lines(item_id: int) -> Array:
	var record := item(item_id)
	if record.is_empty():
		return []
	var lines: Array = []
	var pairs := [
		["hp_inc", "生命上限"],
		["mp_inc", "内力上限"],
		["atk", "攻击"],
		["def_", "防御"],
		["hit", "命中"],
		["dodge", "闪避"],
		["spd", "速度"],
		["luk", "幸运"],
		# spi/vit 在原版 42234C 里分别加到 wis_base 与 mov_base，不是「精神/体质」。
		["spi", "悟性"],
		["vit", "移动"],
		["medicine", "医术"],
	]
	var flat: Array = []
	for pair in pairs:
		var value := int(record.get(String(pair[0]), 0))
		if value != 0:
			flat.append("%s%+d" % [String(pair[1]), value])
	if not flat.is_empty():
		lines.append("属性：" + "　".join(flat))
	var jp := int(record.get("jp_bonus", 0))
	if jp != 0:
		lines.append("修练加成：技点%+d%%" % jp)
	var skill_id := int(record.get("attach_skill", 0))
	if skill_id > 0:
		var skill_lines := _passive_bonus_lines(skill_id)
		if not skill_lines.is_empty():
			lines.append("特效：" + "　".join(skill_lines))
	var combat := int(record.get("combat_flag", 0))
	if combat != 0:
		lines.append("战斗结算效果：0x%X" % combat)
	return lines

func _passive_bonus_lines(skill_id: int) -> Array:
	var bonus := skill_passive_bonus(skill_id)
	if bonus.is_empty():
		return []
	var lines: Array = []
	var percents := [
		["hp_pct", "生命"], ["mp_pct", "内力"], ["atk_pct", "攻击"],
		["def_pct", "防御"], ["hit_pct", "命中"], ["eva_pct", "闪避"], ["spd_pct", "速度"],
	]
	for pair in percents:
		var value := int(bonus.get(String(pair[0]), 0))
		if value != 0:
			lines.append("%s%+d%%" % [String(pair[1]), value])
	var move := int(bonus.get("move_up", 0))
	if move != 0:
		lines.append("移动%+d" % move)
	var extra := int(bonus.get("atk_count", 0))
	if extra != 0:
		lines.append("攻击次数%+d" % extra)
	var reduce := int(bonus.get("mp_reduce", 0))
	if reduce != 0:
		lines.append("耗气-%d%%" % reduce)
	var magic := int(bonus.get("magic_def", 0))
	if magic != 0:
		lines.append("法防%+d" % magic)
	var exp := int(bonus.get("exp_bonus", 0))
	if exp != 0:
		lines.append("经验%+d%%" % exp)
	var jp_bonus := int(bonus.get("jp_bonus", 0))
	if jp_bonus != 0:
		lines.append("技点%+d%%" % jp_bonus)
	return lines

func skill(skill_id: int) -> Dictionary:
	return skill_records.get(skill_id, {})

func skill_name(skill_id: int) -> String:
	var record := skill(skill_id)
	if record.is_empty():
		return "未知技能"
	return display_text(int(record.skill_text_id))

func skill_description(skill_id: int) -> String:
	var record := skill(skill_id)
	if record.is_empty():
		return ""
	return display_text(int(record.skill_desc_id))

func warpc(character_id: int) -> Dictionary:
	return warpc_records.get(character_id, {})

## 原版 WarPC[273 + skill_id] 存该角色使用该技能时的 TKKon 索引；
## 敌方记录用它决定会哪些技能（sub_435D68 的 AI 技能选择）。
func unit_skills(character_id: int) -> Array:
	var record := warpc(character_id)
	if record.is_empty():
		return []
	var raw: Array = record.get("_raw16", [])
	var result: Array = []
	for skill_id in range(0, 254):
		var idx := 273 + skill_id
		if idx >= raw.size():
			break
		if int(raw[idx]) <= 0:
			continue
		var skill := skill_record(skill_id)
		if skill.is_empty():
			continue
		if int(skill.get("type", 0)) == 1:
			continue
		if int(skill.get("mp_cost", 0)) <= 0:
			continue
		result.append(skill_id)
	return result

func skill_record(skill_id: int) -> Dictionary:
	return skill_records.get(skill_id, {})

## 原版普通攻击动作：WarPC[525] -> TKKon[tkact_id] -> TKAct 中第一个
## type=1 图层的 jvg_block。返回值同时含每方向帧数，供战斗动画计节拍。
func attack_anim(character_id: int) -> Dictionary:
	var record := warpc(character_id)
	if record.is_empty():
		return {}
	var raw: Array = record.get("_raw16", [])
	if raw.size() <= 525:
		return {}
	var kon_idx := int(raw[525])
	if kon_idx <= 0 or kon_idx >= tkkon_records.size():
		return {}
	var tkact_id := int(tkkon_records[kon_idx].get("tkact_id", -1))
	if tkact_id < 0 or tkact_id >= tkact_records.size():
		return {}
	var act: Dictionary = tkact_records[tkact_id]
	for layer in act.get("layers", []):
		if int(layer[0]) == 1:
			return {
				"block": int(layer[1]),
				"dir_mode": int(layer[2]),
				"tkact": tkact_id,
				"total_frames": int(act.get("param16", [0])[2]) if act.get("param16", []).size() > 2 else 0,
			}
	return {}

func character_name(character_id: int) -> String:
	if character_id == 0:
		return GameState.player_name
	var record := warpc(character_id)
	if record.is_empty():
		return "？？？"
	var name := display_text(int(record.name_id))
	return "？？？" if name.is_empty() else name

func character_record(character_id: int) -> Dictionary:
	return warpc(character_id)

func character_for_entity(entity_id: int) -> int:
	return int(entity_to_character.get(entity_id, -1))

## 原版 byte_755B74[250]（存档 BlockA +0x5C）。
## sub_40C044 直接把这个字节当曲目号传给 sub_44AC50 加载 Sound/%04d.mp3，不减一；
## 0xFF(255) 表示该场景无 BGM（sub_44ACE8 停播）。
func scene_default_music(scene_id: int) -> int:
	if scene_id < 0:
		return -1
	if GameState.music_for_scene(scene_id) >= 0:
		return GameState.music_for_scene(scene_id)
	if scene_id < scene_bgm_table.size():
		var music := int(scene_bgm_table[scene_id])
		return music if music >= 0 and music < 255 else -1
	return -1

## 原版 WarPC[527*i + 273 + skill] -> TKKon 记录索引。
func skill_kon(character_id: int, skill_id: int) -> Dictionary:
	var record := warpc(character_id)
	if record.is_empty():
		return {}
	var raw: Array = record.get("_raw16", [])
	var idx := 273 + skill_id
	if idx < 0 or idx >= raw.size():
		return {}
	var kon_index := int(raw[idx])
	if kon_index <= 0 or kon_index >= tkkon_records.size():
		return {}
	return tkkon_records[kon_index]

## TKKon[0..5] 拆解（TKKon_字段语义逆向分析报告 §1-3）：
##   exec_mode 高字节 = 攻击距离（<0 自身、0 单格、1-3 近战、>=6 远程），低字节 0=菱形扩散
##   target_param 高字节 = 效果半径（<0 全场、-1 全场、-2 排除中心），低字节 0=扩散
##   target_filter 高字节 = 格子类型（0 全部/1 仅角色/2 仅空地），低字节 = 阵营（0 敌/1 同/2 任意）
func skill_kon_shape(character_id: int, skill_id: int) -> Dictionary:
	var kon := skill_kon(character_id, skill_id)
	if kon.is_empty():
		return {}
	var exec_mode := int(kon.get("exec_mode", 0))
	var target_param := int(kon.get("target_param", 0))
	var target_filter := int(kon.get("target_filter", 0))
	var range_value := _signed_byte((exec_mode >> 8) & 0xFF)
	var aoe_radius := _signed_byte((target_param >> 8) & 0xFF)
	var cell_type := (target_filter >> 8) & 0xFF
	var faction := target_filter & 0xFF
	return {
		"range": range_value,
		"self_only": range_value < 0,
		"diamond": (exec_mode & 0xFF) == 0,
		"aoe_radius": aoe_radius,
		"whole_field": aoe_radius < 0 and aoe_radius != -2 or aoe_radius == -1,
		"exclude_center": aoe_radius == -2,
		"cell_type": cell_type,
		"faction": faction,
		"hp_damage": int(kon.get("hp_damage", 0)),
		"mp_damage": int(kon.get("mp_damage", 0)),
		"accuracy": int(kon.get("accuracy", 0)),
		"hp_restore": int(kon.get("hp_restore", 0)),
		"mp_restore": int(kon.get("mp_restore", 0)),
		"inflict": (int(kon.get("inflict_status_lo", 0)) & 0xFFFF) | ((int(kon.get("inflict_status_hi", 0)) & 0xFFFF) << 16),
		"cure": (int(kon.get("remove_status_lo", 0)) & 0xFFFF) | ((int(kon.get("remove_status_hi", 0)) & 0xFFFF) << 16),
		"timing_mod": int(kon.get("timing_mod", 0)),
		"exec_flags": int(kon.get("exec_flags", 0)),
	}

func _signed_byte(value: int) -> int:
	return value - 256 if value >= 128 else value

## 技能消耗（金钱/兽元/灵魂/内力）与额外血气代价，原版 TKSkill 78-86 + 136 特判。
func skill_cost(character_id: int, skill_id: int) -> Dictionary:
	var record := skill(skill_id)
	var result := {
		"mp": int(record.get("mp_cost", 0)),
		"gold": int(record.get("cost_gold", 0)),
		"res2": int(record.get("cost_res2", 0)),
		"res3": int(record.get("cost_res3", 0)),
		"hp": 50 if skill_id == 136 else 0,
	}
	return result

## 原版 sub_43E980 的天候归一：TKSkill 152-157 依次对应天候 1..6。
## byte_95294D 的可用取值 1=烈阳 2=暴雨 3=风云 4=天阴 5=皓月 6=雷霆；
## 只有 1/2/4 参与元素伤害翻倍（43E980 §3.3）。
func weather_state_for_skill(skill_id: int) -> int:
	if skill_id >= 152 and skill_id <= 157:
		return skill_id - 151
	return 0

## 被动/移动技能按技能编号的硬编码行为（TKSkill 303-343，语义见 TKT 说明文本）。
## 303-305 近战反击、307-308 远程反击、310 法术反弹、314 先发制人、
## 316 时序回馈、329 有福同享；334 飘浮、335 飙行、337 解除陷阱、
## 338-340 自愈、341-342 回气。
func skill_passive_effect(skill_id: int) -> Dictionary:
	match skill_id:
		303:
			return {"kind": "melee_counter", "chance": 30}
		304:
			return {"kind": "melee_counter", "chance": 60}
		305:
			return {"kind": "melee_counter", "chance": 90}
		307:
			return {"kind": "ranged_counter", "chance": 60}
		308:
			return {"kind": "ranged_counter", "chance": 90}
		310:
			return {"kind": "spell_reflect", "chance": 50}
		314:
			return {"kind": "first_strike", "range": 6}
		316:
			return {"kind": "timing_gain", "chance": 35, "extra": 1}
		329:
			return {"kind": "share_heal", "pct": 50}
		334:
			return {"kind": "float_move", "eva_pct": 10}
		335:
			return {"kind": "extra_move"}
		337:
			return {"kind": "disarm_trap"}
		338:
			return {"kind": "move_heal", "pct": 2}
		339:
			return {"kind": "move_heal", "pct": 3}
		340:
			return {"kind": "move_heal", "pct": 4}
		341:
			return {"kind": "move_mp", "pct": 2}
		342:
			return {"kind": "move_mp", "pct": 3}
	return {}

## 角色已装备/已学会的所有被动效果（合并 chance 等字段）。
func character_passives(character: Dictionary) -> Array:
	var ids: Array = []
	for slot_skill in character.get("passives", []):
		if int(slot_skill) > 0:
			ids.append(int(slot_skill))
	for skill_id in character.get("skills", []):
		if int(skill(skill_id).get("type", 0)) in [2, 3]:
			ids.append(int(skill_id))
	var effects: Array = []
	for skill_id in ids:
		var effect := skill_passive_effect(skill_id)
		if not effect.is_empty():
			effect["id"] = skill_id
			effects.append(effect)
	return effects

func character_passive_value(character: Dictionary, kind: String, field: String, fallback: int = 0) -> int:
	for effect in character_passives(character):
		if String(effect.get("kind", "")) == kind:
			return int(effect.get(field, fallback))
	return fallback

func character_has_passive(character: Dictionary, kind: String) -> bool:
	for effect in character_passives(character):
		if String(effect.get("kind", "")) == kind:
			return true
	return false
## 0 兵法 / 10 仙术 / 21 方术 / 32 异术，其余组头归到最近的页签。
const SKILL_GROUP_HEADS := [0, 10, 21, 32, 43, 69, 83, 100, 107, 143, 151, 158, 171, 180, 193, 209, 223, 233, 241, 248]
const SKILL_PAGE_BY_HEAD := {
	0: 0, 10: 1, 21: 2, 32: 3,
	43: 0, 69: 0, 83: 2, 100: 0, 107: 0, 143: 2, 151: 3,
	158: 3, 171: 2, 180: 2, 193: 3, 209: 1, 223: 1, 233: 2,
	241: 2, 248: 2,
}

## 返回技能所属页签 0..3。组头自身归其 group；组员归所属组头；其余归最近的前一个组头。
func skill_page(skill_id: int) -> int:
	var head := skill_group_head(skill_id)
	if head >= 0:
		return int(SKILL_PAGE_BY_HEAD.get(head, 0))
	var last := 0
	for group_head in SKILL_GROUP_HEADS:
		if group_head > skill_id:
			break
		last = group_head
	return int(SKILL_PAGE_BY_HEAD.get(last, 0))

func skill_group_head(skill_id: int) -> int:
	for group_head in SKILL_GROUP_HEADS:
		if skill_id == group_head:
			return group_head
		var count := maxi(0, int(skill(group_head).get("sub_count", 0)))
		if skill_id > group_head and skill_id <= group_head + count:
			return group_head
	return -1

## 原版 sub_41E248 学习树：8 组 (ref_skill, ref_type)。
func skill_tree_refs(skill_id: int) -> Array:
	var record := skill(skill_id)
	if record.is_empty():
		return []
	var refs: Array = []
	for i in 8:
		var ref_id := int(record.get("ref_skill%d" % i, 0))
		var weight := int(record.get("ref_type%d" % i, 0))
		if ref_id == 0 and weight == 0:
			continue
		refs.append({"ref": ref_id, "weight": weight})
	return refs

## 返回该技能当前是否满足学习条件；learnable 用状态表计算。
func skill_tree_ready(character: Dictionary, skill_id: int) -> bool:
	var refs := skill_tree_refs(skill_id)
	if refs.is_empty():
		return true
	var states: Dictionary = character.get("skill_states", {})
	var total := 0
	for entry in refs:
		var ref_id := int(entry["ref"])
		var weight := int(entry["weight"])
		var ref_state := int(states.get(ref_id, 0))
		if ref_state >= 20:
			total += maxi(weight, 10)
		elif ref_state >= 1 and ref_state <= 9:
			total += weight
	return total >= 10

## 原版 sub_422BBC：被动/移动技能对属性的加成。type 1=主动(装备加成) 2=被动 3=移动。
## 返回 {atk_pct, def_pct, hit_pct, eva_pct, spd_pct, move_up, atk_count,
##        hp_pct, mp_pct, mp_reduce, special_flags, immunity, magic_def, exp_bonus, jp_bonus}
func skill_passive_bonus(skill_id: int) -> Dictionary:
	var record := skill(skill_id)
	if record.is_empty():
		return {}
	var bonus := {
		"hp_pct": int(record.get("hp_pct", 0)),
		"mp_pct": int(record.get("mp_pct", 0)),
		"atk_pct": int(record.get("atk_pct", 0)),
		"def_pct": int(record.get("def_pct", 0)),
		"hit_pct": int(record.get("hit_pct", 0)),
		"eva_pct": int(record.get("eva_pct", 0)),
		"spd_pct": int(record.get("spd_pct", 0)),
		"move_up": int(record.get("move_up", 0)),
		"atk_count": int(record.get("atk_count", 0)),
		"mp_reduce": int(record.get("mp_reduce", 0)),
		"special_flags": int(record.get("special_flags", 0)),
		"immunity": (int(record.get("immunity1", 0)) & 0xFFFF) | ((int(record.get("immunity2", 0)) & 0xFFFF) << 16),
		"magic_def": int(record.get("magic_def", 0)),
		"exp_bonus": int(record.get("exp_bonus", 0)),
		"jp_bonus": int(record.get("jp_bonus", 0)),
	}
	return bonus

## TKAct 末尾 0x2D0 起 16 组 (sound_id, trigger_frame)。见 tkact_record_structure.md §5。
func tkact_sound_events(tkact_id: int) -> Array:
	if tkact_id < 0 or tkact_id >= tkact_records.size():
		return []
	var act: Dictionary = tkact_records[tkact_id]
	var tail: Array = act.get("tail", [])
	var events: Array = []
	for i in range(0, mini(tail.size(), 32) - 1, 2):
		var sound_id := int(tail[i])
		var frame := int(tail[i + 1])
		if sound_id > 0:
			events.append({"sound": sound_id, "frame": frame})
	return events

## 某角色普通攻击动作（WarPC[525] → TKKon → TKAct）的音效事件。
func attack_sound_events(character_id: int) -> Array:
	var anim := attack_anim(character_id)
	if anim.is_empty():
		return []
	return tkact_sound_events(int(anim.get("tkact", -1)))

## 某角色使用某技能时的音效事件（WarPC[273+skill] → TKKon → TKAct）。
func skill_sound_events(character_id: int, skill_id: int) -> Array:
	var kon := skill_kon(character_id, skill_id)
	if kon.is_empty():
		return []
	return tkact_sound_events(int(kon.get("tkact_id", -1)))

func warway(map_id: int) -> Dictionary:
	return warway_records.get(map_id, {})

func battle(battle_id: int) -> Dictionary:
	return battle_records.get(battle_id, {})

func battle_map_info(map_id: int) -> Dictionary:
	var manifest: Array = Assets.load_json("grp/wsc/manifest.json")
	if manifest == null:
		return {}
	if map_id < 0 or map_id >= manifest.size():
		return {}
	return manifest[map_id]

func item_is_equipment(item_id: int) -> bool:
	var record := item(item_id)
	if record.is_empty():
		return false
	var tab := int(record.get("tab_code", -1))
	return tab >= 2 and tab <= 4

func item_equip_slot(item_id: int) -> int:
	var record := item(item_id)
	if record.is_empty():
		return -1
	match int(record.get("tab_code", -1)):
		2:
			return 0
		3:
			return 1
		4:
			return 2
	return -1