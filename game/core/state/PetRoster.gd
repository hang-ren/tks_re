class_name PetRoster
extends RefCounted

const MAX_PETS := 3
const MAX_LEVEL := 60
const COMBAT_STATS := preload("res://core/data/CombatStats.gd")

static func normalize(raw_pets: Variant, raw_active_uid: Variant, raw_next_uid: Variant) -> Dictionary:
	var normalized: Array[Dictionary] = []
	var used_uids: Dictionary = {}
	var source: Array = raw_pets if raw_pets is Array else []
	for raw_pet in source:
		if normalized.size() >= MAX_PETS:
			break
		if not raw_pet is Dictionary:
			continue
		var species_id := int(raw_pet.get("species_id", -1))
		var pet_uid := int(raw_pet.get("pet_uid", 0))
		if not BeastCatalog.has_species(species_id) or pet_uid <= 0 or used_uids.has(pet_uid):
			continue
		var level := clampi(int(raw_pet.get("level", 1)), 1, MAX_LEVEL)
		var stats := species_stats(species_id, level)
		if stats.is_empty():
			continue
		var equipment_source: Variant = raw_pet.get("equipment", {})
		var equipment: Dictionary = equipment_source if equipment_source is Dictionary else {}
		var learned_skills := PetSkills.normalize_learned_skills(
			species_id, raw_pet.get("learned_skills", [])
		)
		var default_name := String(BeastCatalog.species(species_id).get("name", "灵兽"))
		var display_name := String(raw_pet.get("display_name", default_name)).strip_edges()
		if display_name.is_empty():
			display_name = default_name
		var equipment_data: Dictionary = {}
		for slot in PetEquipment.SLOTS:
			var item_id := int(equipment.get(slot, -1))
			equipment_data[slot] = item_id if PetEquipment.is_valid_for_slot(item_id, slot) else -1
		var pet := {
			"pet_uid": pet_uid,
			"species_id": species_id,
			"display_name": display_name,
			"level": level,
			"hp": int(raw_pet.get("hp", stats.get("max_hp", stats.get("hp", 1)))),
			"mp": int(raw_pet.get("mp", stats.get("max_mp", stats.get("mp", 0)))),
			"learned_skills": learned_skills,
			"equipment": equipment_data,
			"created_from_battle": int(raw_pet.get("created_from_battle", -1)),
		}
		var derived_stats := PetRoster.stats(pet)
		pet["hp"] = clampi(int(pet["hp"]), 0, int(derived_stats["max_hp"]))
		pet["mp"] = clampi(int(pet["mp"]), 0, int(derived_stats["max_mp"]))
		normalized.append(pet)
		used_uids[pet_uid] = true
	var active_uid := int(raw_active_uid)
	if not used_uids.has(active_uid):
		active_uid = -1
	var next_uid := maxi(1, int(raw_next_uid))
	for pet in normalized:
		next_uid = maxi(next_uid, int(pet["pet_uid"]) + 1)
	return {
		"pets": normalized,
		"active_pet_uid": active_uid,
		"next_pet_uid": next_uid,
	}

static func create(pets: Array[Dictionary], next_uid: int, species_id: int,
		battle_id: int, level: int = 1, display_name: String = "") -> Dictionary:
	if pets.size() >= MAX_PETS or not BeastCatalog.has_species(species_id) or next_uid <= 0:
		return {}
	var pet_level := clampi(level, 1, MAX_LEVEL)
	var stats := species_stats(species_id, pet_level)
	if stats.is_empty():
		return {}
	var species_name := String(BeastCatalog.species(species_id).get("name", "灵兽"))
	var resolved_name := display_name.strip_edges()
	if resolved_name.is_empty():
		resolved_name = species_name
	return {
		"pet_uid": next_uid,
		"species_id": species_id,
		"display_name": resolved_name,
		"level": pet_level,
		"hp": maxi(1, int(stats.get("max_hp", stats.get("hp", 1)))),
		"mp": maxi(0, int(stats.get("max_mp", stats.get("mp", 0)))),
		"learned_skills": [],
		"equipment": {"bracelet": -1, "armor": -1, "collar": -1},
		"created_from_battle": battle_id,
	}

static func species_stats(species_id: int, level: int) -> Dictionary:
	var species := BeastCatalog.species(species_id)
	if species.is_empty():
		return {}
	var warpc_id := int(species["warpc_id"])
	var record := GameData.warpc(warpc_id)
	if record.is_empty():
		return {}
	return COMBAT_STATS.scaled_enemy_stats(record, clampi(level, 1, MAX_LEVEL))

static func stats(pet: Dictionary) -> Dictionary:
	var species_id := int(pet.get("species_id", -1))
	var level := clampi(int(pet.get("level", 1)), 1, MAX_LEVEL)
	var derived := species_stats(species_id, level)
	if derived.is_empty():
		return {}
	var base_max_hp := maxi(1, int(derived.get("max_hp", derived.get("hp", 1))))
	var max_hp := base_max_hp
	var max_mp := maxi(0, int(derived.get("max_mp", derived.get("mp", 0))))
	var defense := int(derived.get("def", 1))
	var attack := int(derived.get("atk", 1))
	var hit := int(derived.get("hit", 1))
	var speed := int(derived.get("spd", 1))
	var movement := int(derived.get("mov", 1))
	var equipment: Dictionary = pet.get("equipment", {})
	for skill_id in pet.get("learned_skills", []):
		var passive_stats: Dictionary = PetSkills.get_skill(int(skill_id)).get(
			"passive_stats", {})
		max_hp += base_max_hp * int(passive_stats.get("max_hp_pct", 0)) / 100
		defense += int(passive_stats.get("def", 0))
		movement += int(passive_stats.get("mov", 0))
		speed += int(passive_stats.get("spd", 0))
	for slot in PetEquipment.SLOTS:
		var item_record := PetEquipment.item(int(equipment.get(slot, -1)))
		if item_record.is_empty():
			continue
		attack += int(item_record.get("atk", 0))
		defense += int(item_record.get("def", 0))
		hit += int(item_record.get("hit", 0))
		movement += int(item_record.get("move_up", 0))
		var hp_bonus := base_max_hp * int(item_record.get("max_hp_pct", 0)) / 100
		max_hp += hp_bonus
		speed += int(derived.get("spd", 0)) * int(item_record.get("spd_pct", 0)) / 100
	derived["max_hp"] = max_hp
	derived["max_mp"] = max_mp
	derived["hp"] = clampi(int(pet.get("hp", max_hp)), 0, max_hp)
	derived["mp"] = clampi(int(pet.get("mp", max_mp)), 0, max_mp)
	derived["atk"] = attack
	derived["def"] = defense
	derived["hit"] = hit
	derived["spd"] = speed
	derived["mov"] = movement
	derived["bracelet_double_chance"] = 0
	derived["bracelet_reduced_damage_chance"] = 0
	derived["lethal_guard_once"] = false
	derived["first_strike"] = false
	for slot in PetEquipment.SLOTS:
		var item_record := PetEquipment.item(int(equipment.get(slot, -1)))
		if item_record.is_empty():
			continue
		derived["bracelet_double_chance"] = maxi(
			int(derived["bracelet_double_chance"]),
			int(item_record.get("double_damage_chance", 0)))
		derived["bracelet_reduced_damage_chance"] = maxi(
			int(derived["bracelet_reduced_damage_chance"]),
			int(item_record.get("reduced_damage_chance", 0)))
		derived["lethal_guard_once"] = bool(derived["lethal_guard_once"]) \
			or bool(item_record.get("lethal_guard_once", false))
		derived["first_strike"] = bool(derived["first_strike"]) \
			or bool(item_record.get("first_strike", false))
	return derived

static func find_index(pets: Array[Dictionary], pet_uid: int) -> int:
	for index in pets.size():
		if int(pets[index].get("pet_uid", -1)) == pet_uid:
			return index
	return -1

static func active_pet(pets: Array[Dictionary], active_uid: int) -> Dictionary:
	var index := find_index(pets, active_uid)
	return pets[index] if index >= 0 else {}

static func release(pets: Array[Dictionary], pet_uid: int, active_uid: int) -> Dictionary:
	var index := find_index(pets, pet_uid)
	if index < 0:
		return {"released": false, "active_pet_uid": active_uid, "pet": {}}
	var pet: Dictionary = pets[index]
	pets.remove_at(index)
	return {
		"released": true,
		"active_pet_uid": -1 if active_uid == pet_uid else active_uid,
		"pet": pet,
	}

static func upgrade(pets: Array[Dictionary], pet_uid: int, beasts_available: int) -> Dictionary:
	var index := find_index(pets, pet_uid)
	if index < 0:
		return {}
	var pet: Dictionary = pets[index]
	var level := int(pet.get("level", 1))
	if level >= MAX_LEVEL:
		return {}
	var cost := 3 + level / 5
	if beasts_available < cost:
		return {}
	var before := stats(pet)
	var hp_ratio := float(int(pet.get("hp", 0))) / float(maxi(1, int(before.get("max_hp", 1))))
	var mp_ratio := float(int(pet.get("mp", 0))) / float(maxi(1, int(before.get("max_mp", 1))))
	pet["level"] = level + 1
	var after := stats(pet)
	pet["hp"] = maxi(1, roundi(float(after["max_hp"]) * hp_ratio))
	pet["mp"] = clampi(roundi(float(after["max_mp"]) * mp_ratio), 0, int(after["max_mp"]))
	return {"pet": pet, "cost": cost}

static func learn_skill(pets: Array[Dictionary], pet_uid: int, skill_id: int,
		beasts_available: int) -> Dictionary:
	var index := find_index(pets, pet_uid)
	if index < 0:
		return {}
	var pet: Dictionary = pets[index]
	var learned: Array = pet.get("learned_skills", [])
	var cost := PetSkills.learn_cost(learned, int(pet["species_id"]), skill_id)
	if cost < 0 or beasts_available < cost:
		return {}
	learned.append(skill_id)
	pet["learned_skills"] = PetSkills.normalize_learned_skills(int(pet["species_id"]), learned)
	return {"pet": pet, "cost": cost}
