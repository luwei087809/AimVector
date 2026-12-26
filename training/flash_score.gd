extends RefCounted

const R = preload("res://training/flash_rules.gd")
var groups := {}
var total := {}
var kind := -1
var origin := Vector3.FORWARD
var began := 0.0
var resolved := -1.0
var turn := 0.0
var reaction := -1.0
var returned := -1.0
var measured := false
var hit_done := false
var counted := true # false: kept per type, left out of the overall figures

func blank() -> Dictionary:
	return {attempts=0,avoided=0,partial=0,destroyed=0,turn=0.0,reaction=0.0,reactions=0,
		error=0.0,errors=0,post=0.0,posts=0,shots=0,hits=0}

func reset():
	total = blank()
	groups.clear()
	kind = -1

func begin(k: int, at: float, forward: Vector3):
	kind = k
	if not groups.has(k):
		groups[k] = blank()
	origin = forward
	began = at
	resolved = -1
	reaction = -1
	turn = 0
	returned = -1
	measured = false
	hit_done = false
	counted = k!=R.WAVE

func add(key: String, amount: Variant):
	if counted:
		total[key] += amount
	groups[kind][key] += amount

func observe(at: float, forward: Vector3):
	if kind<0:
		return
	var angle := rad_to_deg(origin.angle_to(forward))
	if resolved<0:
		turn = maxf(turn,angle)
		if reaction<0 and angle>=R.REACT_DEG:
			reaction = maxf(0,at-began)
	elif at>=resolved and turn>R.RETURN_DEG:
		if returned<0 and angle<=R.RETURN_DEG:
			returned = at
		if not measured and at>=resolved+R.SAMPLE_AFTER:
			add("error",angle)
			add("errors",1)
			measured = true

func resolve(at: float, outcome: int, destroyed := false):
	if resolved>=0:
		return
	resolved = at
	add("attempts",1)
	add("avoided",int(outcome==R.AVOID))
	add("partial",int(outcome==R.PARTIAL))
	add("turn",turn)
	if destroyed:
		add("destroyed",1)
		if reaction<0:
			reaction = at-began
	if reaction>=0:
		add("reaction",reaction)
		add("reactions",1)

func shot(at: float, hit: bool):
	if kind<0:
		return
	add("shots",1)
	add("hits",int(hit))
	if hit and returned>=0 and at>=returned and not hit_done:
		add("post",at-returned)
		add("posts",1)
		hit_done = true

static func metrics(c: Dictionary) -> Dictionary:
	return {"attempts":c.attempts,"avoided":c.avoided,"partial":c.partial,"destroyed":c.destroyed,
		"success":100.0*c.avoided/maxi(1,c.attempts),
		"reaction":1000.0*c.reaction/c.reactions if c.reactions else -1.0,
		"turn":c.turn/c.attempts if c.attempts else -1.0,
		"error":c.error/c.errors if c.errors else -1.0,
		"post":1000.0*c.post/c.posts if c.posts else -1.0,
		"accuracy":100.0*c.hits/c.shots if c.shots else -1.0,
		"raw":c.duplicate()}

func snapshot() -> Dictionary:
	var result := metrics(total)
	result.types = {}
	for k in groups:
		result.types[k] = metrics(groups[k])
	return result
