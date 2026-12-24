extends RefCounted

# Each pointer owns its original action until release/cancel, even across UI edges.
var owners := {}
var last_pos := Vector2.ZERO
var total := 0.0

func claim(id: int, action: String, pos: Vector2) -> String:
	last_pos = pos
	if action in ["look", "measure", "fire", "drag_fire"] and action in owners.values():
		action = "blocked"
	owners[id] = action
	return action

func drag(id: int, pos: Vector2, raw: Vector2) -> String:
	last_pos = pos
	var role: String = owners.get(id, "")
	if role in ["measure", "look"]:
		total += raw.length()
	return role

func release(id: int) -> String:
	var action: String = owners.get(id, "")
	owners.erase(id)
	return action

func clear():
	owners.clear()
	total = 0
