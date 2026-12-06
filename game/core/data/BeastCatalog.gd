class_name BeastCatalog
extends RefCounted

const COMMON := 0
const RARE := 1

const SPECIES := {
	140: {
		"species_id": 140, "warpc_id": 140, "enemy_id": 105, "name": "野狼",
		"rarity": COMMON, "role": "高速连击", "element": "physical", "sprite_slug": "wolf",
	},
	129: {
		"species_id": 129, "warpc_id": 129, "enemy_id": 94, "name": "猛虎",
		"rarity": COMMON, "role": "近战破甲", "element": "physical", "sprite_slug": "tiger",
	},
	135: {
		"species_id": 135, "warpc_id": 135, "enemy_id": 100, "name": "巨象",
		"rarity": COMMON, "role": "高生命防御", "element": "earth", "sprite_slug": "elephant",
	},
	136: {
		"species_id": 136, "warpc_id": 136, "enemy_id": 101, "name": "翼蛇",
		"rarity": COMMON, "role": "高机动毒攻", "element": "wind", "sprite_slug": "winged_serpent",
	},
	137: {
		"species_id": 137, "warpc_id": 137, "enemy_id": 102, "name": "毒蜘蛛",
		"rarity": COMMON, "role": "中毒牵制", "element": "poison", "sprite_slug": "poison_spider",
	},
	132: {
		"species_id": 132, "warpc_id": 132, "enemy_id": 97, "name": "大鹏金翅鸟",
		"rarity": RARE, "role": "高速远程", "element": "wind", "sprite_slug": "roc",
	},
	133: {
		"species_id": 133, "warpc_id": 133, "enemy_id": 98, "name": "北溟巨鲲",
		"rarity": RARE, "role": "高生命水攻", "element": "water", "sprite_slug": "great_kun",
	},
	134: {
		"species_id": 134, "warpc_id": 134, "enemy_id": 99, "name": "五爪金龙",
		"rarity": RARE, "role": "高防御龙威", "element": "light", "sprite_slug": "five_claw_dragon",
	},
	138: {
		"species_id": 138, "warpc_id": 138, "enemy_id": 103, "name": "麒麟",
		"rarity": RARE, "role": "治疗与守护", "element": "water", "sprite_slug": "qilin",
	},
}

static func species(species_id: int) -> Dictionary:
	return SPECIES.get(species_id, {})

static func all_species() -> Array:
	return SPECIES.values()

static func species_ids() -> Array[int]:
	var result: Array[int] = []
	for species_id in SPECIES:
		result.append(int(species_id))
	return result

static func has_species(species_id: int) -> bool:
	return SPECIES.has(species_id)

static func from_enemy_id(enemy_id: int) -> Dictionary:
	for entry in SPECIES.values():
		if int(entry["enemy_id"]) == enemy_id:
			return entry
	return {}

static func is_rare(species_id: int) -> bool:
	return int(species(species_id).get("rarity", COMMON)) == RARE

static func beast_currency_reward(species_id: int, defeated_by_beast_hunter: bool = false) -> int:
	var entry := species(species_id)
	if entry.is_empty():
		return 0
	var reward := 8 if int(entry["rarity"]) == RARE else 4
	return reward * (2 if defeated_by_beast_hunter else 1)
