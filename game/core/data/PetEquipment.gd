class_name PetEquipment
extends RefCounted

const BRACELET := "bracelet"
const ARMOR := "armor"
const COLLAR := "collar"
const SLOTS := [BRACELET, ARMOR, COLLAR]
const NAME_TEXT_BASE := 19001
const DESC_TEXT_BASE := 29001
const ALWAYS_STOCK_CONDITION := -999

const ICONS := {
	9001: 14, 9002: 14, 9003: 14,
	9004: 36, 9005: 36, 9006: 36,
	9007: 23, 9008: 23, 9009: 23,
}

const ITEMS := {
	9001: {
		"item_id": 9001, "name": "兽牙护腕", "slot": BRACELET, "tier": 1,
		"cost": 1200, "atk": 8, "hit": 2,
	},
	9002: {
		"item_id": 9002, "name": "玄铁兽腕", "slot": BRACELET, "tier": 2,
		"cost": 3200, "atk": 16, "hit": 4,
	},
	9003: {
		"item_id": 9003, "name": "龙鳞护腕", "slot": BRACELET, "tier": 3,
		"cost": 0, "atk": 24, "hit": 6,
		"double_damage_chance": 30, "reduced_damage_chance": 15,
	},
	9004: {
		"item_id": 9004, "name": "兽皮护甲", "slot": ARMOR, "tier": 1,
		"cost": 1200, "max_hp_pct": 20, "def": 2,
	},
	9005: {
		"item_id": 9005, "name": "玄甲兽铠", "slot": ARMOR, "tier": 2,
		"cost": 3200, "max_hp_pct": 30, "def": 4,
	},
	9006: {
		"item_id": 9006, "name": "麒麟灵甲", "slot": ARMOR, "tier": 3,
		"cost": 0, "max_hp_pct": 40, "def": 6, "lethal_guard_once": true,
	},
	9007: {
		"item_id": 9007, "name": "铜铃项圈", "slot": COLLAR, "tier": 1,
		"cost": 1200, "move_up": 1, "spd_pct": 3,
	},
	9008: {
		"item_id": 9008, "name": "风纹项圈", "slot": COLLAR, "tier": 2,
		"cost": 3200, "move_up": 1, "spd_pct": 6,
	},
	9009: {
		"item_id": 9009, "name": "灵兽项圈", "slot": COLLAR, "tier": 3,
		"cost": 0, "move_up": 1, "spd_pct": 10, "first_strike": true,
	},
}

static func item(item_id: int) -> Dictionary:
	return ITEMS.get(item_id, {})

static func item_ids() -> Array[int]:
	var result: Array[int] = []
	for item_id in ITEMS:
		result.append(int(item_id))
	return result

static func is_valid_for_slot(item_id: int, slot: String) -> bool:
	return String(item(item_id).get("slot", "")) == slot

static func item_for_slot_tier(slot: String, tier: int) -> int:
	for item_id in ITEMS:
		var record: Dictionary = ITEMS[item_id]
		if String(record.get("slot", "")) == slot and int(record.get("tier", 0)) == tier:
			return int(item_id)
	return -1

## 宠物装备同时作为饰品类物品进入背包和饰品商店；人物装备入口会按
## `pet_equipment` 标记排除它们。
static func game_item_record(item_id: int) -> Dictionary:
	var record := item(item_id)
	if record.is_empty():
		return {}
	return {
		"item_id": item_id,
		"name_id": NAME_TEXT_BASE + item_id - 9001,
		"desc_id": DESC_TEXT_BASE + item_id - 9001,
		"icon": int(ICONS.get(item_id, 14)),
		"price": int(record.get("cost", 0)),
		"tab_code": 4,
		"equip_type": 0,
		"pet_equipment": true,
	}

static func game_texts() -> Dictionary:
	var result := {}
	for item_id in item_ids():
		var record := item(item_id)
		var offset := item_id - 9001
		result[str(NAME_TEXT_BASE + offset)] = String(record.get("name", ""))
		result[str(DESC_TEXT_BASE + offset)] = description_text(item_id)
	return result

static func description_text(item_id: int) -> String:
	var record := item(item_id)
	if record.is_empty():
		return ""
	var slot_name: String = {
		BRACELET: "护腕", ARMOR: "护甲", COLLAR: "项圈",
	}.get(String(record.get("slot", "")), "装备")
	var lines := [
		"宠物专用饰品·%s（%d 档）" % [slot_name, int(record.get("tier", 1))],
	]
	match String(record.get("slot", "")):
		BRACELET:
			lines.append("攻击+%d　命中+%d" % [
				int(record.get("atk", 0)), int(record.get("hit", 0))])
		ARMOR:
			lines.append("生命上限+%d%%　防御+%d" % [
				int(record.get("max_hp_pct", 0)),
				int(record.get("def", 0))])
		COLLAR:
			lines.append("移动+%d　速度+%d%%" % [
				int(record.get("move_up", 0)),
				int(record.get("spd_pct", 0))])
	if int(record.get("tier", 1)) >= 3:
		match String(record.get("slot", "")):
			BRACELET:
				lines.append("特效：30% 双倍伤害，未触发时 15% 伤害降为 80%")
			ARMOR:
				lines.append("特效：每场战斗首次致死伤害保留 1 点生命")
			COLLAR:
				lines.append("特效：战斗开始时获得先制")
	lines.append("所有灵兽均可装备；人物不能装备。")
	return "\n".join(lines)
