class_name PetCapture
extends RefCounted

static func capture_rate(current_hp: int, maximum_hp: int) -> int:
	if maximum_hp <= 0:
		return 0
	var ratio := clampf(float(current_hp) / float(maximum_hp), 0.0, 1.0)
	var rate := 0
	if ratio >= 0.75:
		rate = roundi(20.0 * (1.0 - ratio))
	elif ratio >= 0.25:
		rate = roundi(5.0 + 40.0 * (0.75 - ratio))
	else:
		rate = roundi(25.0 + 100.0 * (0.25 - ratio))
	return clampi(rate, 0, 50)

static func escape_rate(failed_attempts: int) -> int:
	return mini(50, maxi(0, failed_attempts) * 10)

static func is_eligible_target(unit: Dictionary) -> bool:
	if unit.is_empty() or not bool(unit.get("alive", false)):
		return false
	if bool(unit.get("ally", false)) or bool(unit.get("is_pet", false)):
		return false
	if bool(unit.get("is_summon", false)) or int(unit.get("battle_faction", 0)) >= 10:
		return false
	return not BeastCatalog.from_enemy_id(int(unit.get("id", -1))).is_empty()
