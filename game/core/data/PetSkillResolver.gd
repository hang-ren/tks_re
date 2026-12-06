class_name PetSkillResolver
extends RefCounted
## 宠物主动技能的纯结算计划。
## 随机、伤害和命中由调用方提供，保证战斗场景保留原时序与随机源。

static func effect_cell(skill_id: int, caster_cell: Vector2i,
		target_cell: Vector2i, enemy_cells: Array[Vector2i]) -> Vector2i:
	match PetSkills.effect_anchor(skill_id):
		"target":
			return target_cell if target_cell.x >= 0 and target_cell.y >= 0 else caster_cell
		"enemy_center":
			if enemy_cells.is_empty():
				return caster_cell
			var total := Vector2.ZERO
			for cell in enemy_cells:
				total += Vector2(cell)
			var center := total / float(enemy_cells.size())
			return Vector2i(roundi(center.x), roundi(center.y))
		_:
			return caster_cell

static func resolve(skill: Dictionary, caster: Dictionary, target: Dictionary,
		living_enemies: Array, element: String, attack_range: int,
		roll_damage: Callable, normal_attack_lands: Callable,
		random_roll: Callable) -> Dictionary:
	var plan := {
		"damage_targets": [],
		"animation_target": target if target.has("cell") else caster,
		"animation_cell": Vector2i(-1, -1),
		"extra_move": false,
		"after_action": String(skill.get("after_action", "")),
	}
	var damage_targets: Array = plan["damage_targets"]
	match String(skill.get("handler", "")):
		"claw_rend":
			damage_targets.append({
				"unit": target,
				"damage": roll_damage.call(caster, target, 1.2, element, attack_range, 0.0),
				"status": 0,
				"turns": 0,
			})
		"dread_roar":
			var roar_landed := bool(normal_attack_lands.call(caster, target))
			damage_targets.append({
				"unit": target,
				"damage": 0 if roar_landed else -1,
				"status": 0,
				"turns": 0,
				"attack_down": roar_landed,
			})
		"pack_hunt":
			var remaining_hp := int(target.get("hp", 0))
			var multiplier := 1.0
			for hit in 32:
				if remaining_hp <= 0:
					break
				var damage := roll_damage.call(
					caster, target, multiplier, element, attack_range, 0.0)
				damage_targets.append({
					"unit": target,
					"damage": damage,
					"status": 0,
					"turns": 0,
				})
				if damage > 0:
					remaining_hp = maxi(0, remaining_hp - damage)
				if remaining_hp <= 0 or int(random_roll.call(1, 100)) > 15:
					break
				multiplier *= 0.7
		"tiger_pounce":
			damage_targets.append({
				"unit": target,
				"damage": roll_damage.call(
					caster, target, 1.0, element, attack_range, 0.3),
				"status": 1 << 1,
				"turns": 2,
			})
		"last_stand":
			caster["pet_last_stand_active"] = true
		"gale_spiral":
			plan["extra_move"] = true
			damage_targets.append({
				"unit": target,
				"damage": roll_damage.call(caster, target, 1.0, element, attack_range, 0.0),
				"status": 0,
				"turns": 0,
			})
		"dew_blessing":
			pass
		"silken_web":
			var center: Vector2i = target.get("cell", caster["cell"])
			for foe: Dictionary in living_enemies:
				if _grid_dist(center, foe["cell"]) > 3:
					continue
				damage_targets.append({
					"unit": foe,
					"damage": roll_damage.call(caster, foe, 0.8, element, 10, 0.0),
					"status": (1 << 4) | (1 << 27),
					"turns": 3,
				})
			plan["animation_cell"] = center
		"dragon_advance":
			pass
		"great_wings":
			var first_damage := roll_damage.call(caster, target, 1.5, element, 10, 0.0)
			damage_targets.append({
				"unit": target,
				"damage": first_damage,
				"status": 0,
				"turns": 0,
			})
			var remaining_hp := int(target.get("hp", 0))
			if first_damage > 0:
				remaining_hp = maxi(0, remaining_hp - first_damage)
			if remaining_hp > 0:
				damage_targets.append({
					"unit": target,
					"damage": roll_damage.call(caster, target, 1.5, element, 10, 0.0),
					"status": 0,
					"turns": 0,
				})
		"tidal_fury":
			for foe: Dictionary in living_enemies:
				var damage := roll_damage.call(caster, foe, 1.0, element, 10, 0.0)
				damage_targets.append({
					"unit": foe,
					"damage": damage,
					"status": 0,
					"turns": 0,
					"mp_loss": int(foe.get("mp", 0)) / 10,
				})
	return plan

static func _grid_dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)
