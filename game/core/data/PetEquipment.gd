class_name PetEquipment
extends RefCounted

const BRACELET := "bracelet"
const ARMOR := "armor"
const COLLAR := "collar"
const SLOTS := [BRACELET, ARMOR, COLLAR]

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

static func shop_items() -> Array:
	var result: Array = []
	for record: Dictionary in ITEMS.values():
		if int(record.get("cost", 0)) > 0:
			result.append(record)
	return result
