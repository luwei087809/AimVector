extends RefCounted

# Original training rules. All times, angles and distances are estimates.
# speed = nominal path units/s, fuse = additional seconds, blind = recovery seconds.
enum { KITE, EMBER, SHARD, GRENADE, RIFT, BLOOM, RAY, EYE, WAVE }
enum { AVOID, PARTIAL, FULL }
const NAMES := ["风翎","烬弧","折晶","脉冲弹","裂墙","钢花","巡游鳐","凝视","暮潮"]
const INSTRUCTIONS := ["留意飞行轨迹，施放者可随时引爆","识别左右弧线，快速背身","反弹后背身","辨别高低抛和延时","观察墙面聚能","花瓣展开前转身","射毁或在锁定前转开","射毁或避开视线","波面无法靠转身躲避"]
const MODES := ["单项训练","随机训练","综合训练","连续闪光"]
const BASE_TYPES := [
	{speed=7.6, path=6.6, fuse=0.19, blind=2.72, partial=0.899, angle=103.0, tint=Color("59edab"), tone=810},
	{speed=10.0, path=4.0, fuse=0.15, blind=1.35, angle=97.0, tint=Color("ff802f"), tone=540},
	{speed=9.2, path=6.9, fuse=0.17, blind=1.65, angle=106.0, tint=Color("35baff"), tone=1060},
	{speed=8.3, path=5.4, fuse=0.18, blind=1.7, angle=108.0, tint=Color("77fef7"), tone=410},
	{speed=4.0, path=2.4, fuse=0.20, blind=1.55, angle=100.0, tint=Color("ffb856"), tone=245},
	{speed=3.6, path=2.6, fuse=0.27, blind=1.8, angle=100.0, tint=Color("ff9bc1"), tone=970},
	{speed=5.0, path=4.0, fuse=0.32, blind=1.45, angle=62.0, tint=Color("54efff"), tone=735},
	{speed=4.8, path=2.8, fuse=0.12, blind=1.9, angle=54.0, tint=Color("cf75ff"), tone=620},
	{speed=10.0, path=10.0, fuse=0.17, blind=1.75, angle=56.0, tint=Color("9880fa"), tone=170}
]
# Working copy; core/tuning.gd writes the adjustable fields.
static var TYPES: Array = fresh()
static func fresh() -> Array:
	var out := []
	for c in BASE_TYPES:
		var one: Dictionary = c.duplicate()
		one.partial = c.get("partial",c.blind*0.58)
		out.append(one)
	return out
const PACE := [0.78,1.0,1.24]
const WALLS := [AABB(Vector3(-7.45,-2,-6.2),Vector3(4.8,4.1,0.6)),
	AABB(Vector3(2.65,-2,-6.2),Vector3(4.8,4.1,0.6))]
const HIGH_EXTRA := 0.48
static var GRAVITY := 10.8
const BOUNCE := 0.43
static var BOUNCE_LOSS := 0.79
const REACT_DEG := 6.0
const RETURN_DEG := 10.0
const SAMPLE_AFTER := 0.6
const RAY_RADIUS := 0.43
const EYE_RADIUS := 0.40
const MAX_RANGE := 16.0
const CHAIN_GAP := 0.82
const CHAIN_COUNT := 3
const MUFFLE_DB := -18.0
const LOW_LIMIT := 0.20

static func blocked(to: Vector3, origin := Vector3.ZERO) -> bool:
	for wall in WALLS:
		if wall.intersects_segment(origin,to)!=null:
			return true
	return false

static func in_view(v: Vector3, basis: Basis, fov: float, aspect: float) -> bool:
	var local := v*basis
	var half := -local.z*tan(deg_to_rad(fov*0.5))
	return local.z<0 and absf(local.x)<=half and absf(local.y)<=half/aspect

static func light_result(k: int, source: Vector3, basis: Basis, fov: float, aspect: float) -> int:
	var d := source.length()
	if d<0.001 or d>MAX_RANGE or blocked(source):
		return AVOID
	var theta := rad_to_deg((-basis.z).angle_to(source))
	var limit: float = TYPES[k].angle
	if theta>=limit:
		return AVOID
	if in_view(source,basis,fov,aspect) and theta<=limit*0.47 and d<=10:
		return FULL
	return PARTIAL

static func sight(k: int, source: Vector3, basis: Basis, fov: float, aspect: float) -> bool:
	return not blocked(source) and source.length()<=MAX_RANGE and in_view(source,basis,fov,aspect) and rad_to_deg((-basis.z).angle_to(source))<=TYPES[k].angle

# The wave is a slab with a half width, moving along +Z at a lateral offset.
# The camera direction is deliberately not an input: turning cannot dodge it.
const WAVE_START := 10.0
const PLAYER_RADIUS := 0.35
static func wave_hits(offset: float, half_width: float) -> bool:
	return absf(offset)<=half_width+PLAYER_RADIUS

static func timing(k: int, level: int, high: bool) -> Vector2:
	if k==KITE:
		return kite_span(KITE_NEAR,level)
	var c: Dictionary = TYPES[k]
	var extra := HIGH_EXTRA if k==GRENADE and high else 0.0
	var travel: float = (c.path/c.speed+extra)/PACE[level]
	return Vector2(travel,travel if k==WAVE else travel+c.fuse/PACE[level])

# travel denotes a landmark, not a detonation gate. The caster chooses a deadline
# independently of player input and the bird continues banking past that landmark.
enum { KITE_FRONT, KITE_EARLY, KITE_NEAR, KITE_LATE, KITE_LEFT, KITE_RIGHT, KITE_WALL, KITE_RANDOM }
const KITE_PRESET_NAMES := ["正面快速","途中提前","贴近即爆","延迟飞越","左转引爆","右转引爆","墙后飞出","随机引爆"]
const KITE_BLIND_ON := 0.220
const KITE_FULL_HOLD := 2.060
const KITE_CHARGE := 0.095
const KITE_IMPACT := 0.324
# Points are in the training room, in metres. -Z is forward for the observer.
const KITE_FRONT_PATH := [Vector3(0.06,0.58,-9.0),Vector3(0.05,0.45,-6.55),
	Vector3(0.0,0.15,-4.15),Vector3(0.0,0.15,-3.15)]
const KITE_SWEEP_PATH := [Vector3(2.30,0.75,-8.30),Vector3(2.32,1.06,-6.45),
	Vector3(0.96,0.29,-4.59),Vector3(0.64,0.29,-3.48)]
const KITE_TURN_PATH := [Vector3(0.10,0.72,-9.05),Vector3(2.55,1.40,-7.70),
	Vector3(2.05,0.40,-4.63),Vector3(0.15,0.40,-3.95)]
# Travels *around* the inner edge of the right-hand wall; the opposite side is mirrored.
const KITE_WALL_PATH := [Vector3(5.50,0.65,-8.45),Vector3(3.18,0.80,-8.75),
	Vector3(1.56,0.32,-6.50),Vector3(1.10,0.32,-4.95)]

static func kite_span(preset: int, level: int, variation := 0.5) -> Vector2:
	var pace := float(PACE[clampi(level,0,PACE.size()-1)])
	var speed_scale := float(BASE_TYPES[KITE].speed)/float(TYPES[KITE].speed)
	var nominal := 0.43 if preset==KITE_FRONT else 0.90
	var travel_time := nominal*speed_scale/pace
	var ratio := 1.0
	match preset:
		KITE_EARLY: ratio = 0.52
		KITE_LATE: ratio = 1.46
		KITE_LEFT,KITE_RIGHT: ratio = 0.94
		KITE_WALL: ratio = 0.83
		KITE_RANDOM: ratio = lerpf(0.40,1.58,clampf(variation,0,1))
	# Preserve pack/user adjustments without imposing the legacy travel-time minimum.
	var custom_offset := (float(TYPES[KITE].fuse)-float(BASE_TYPES[KITE].fuse))/pace
	return Vector2(travel_time,maxf(0.035,travel_time*ratio+custom_offset))

static func kite_position(t: float, side_sign: float, preset: int) -> Vector3:
	var points := KITE_SWEEP_PATH
	var mirror := side_sign
	match preset:
		KITE_FRONT:
			points = KITE_FRONT_PATH
		KITE_LEFT,KITE_RIGHT:
			points = KITE_TURN_PATH
			mirror = 1.0 if preset==KITE_LEFT else -1.0
		KITE_WALL:
			points = KITE_WALL_PATH
	var c: Vector3 = points[2]
	var finish: Vector3 = points[3]
	var pos: Vector3
	if t<=1.0:
		pos = (points[0] as Vector3).bezier_interpolate(points[1],c,finish,maxf(0.0,t))
	else:
		# C1-continuous circular fly-by (the derivative at t=1 is 3*(p3-p2)).
		# Bounded, nonzero speed even when the lab user waits indefinitely.
		var tangent := (finish-c)*3.0
		var across := Vector3(tangent.z,0,-tangent.x)
		var turn := 2.55
		if preset==KITE_WALL or preset==KITE_LEFT or preset==KITE_RIGHT:
			# Bank back into the open lane, never loop through either wall/camera.
			turn = -3.80
		var theta := (t-1.0)*turn
		pos = finish+(sin(theta)*tangent+(1.0-cos(theta))*across)/turn
		pos.y += 0.15*(1.0-cos(theta))
	pos.x *= mirror
	return pos

# Piecewise analytic time lets a long frame straddle the exact wall contact.
static func shard(t: float, side: float) -> Vector3:
	var start := Vector3(0.08*side,1.5,-8.5)
	var contact := Vector3(2.65*side,0.80,-5.89)
	if t<=BOUNCE:
		return start.lerp(contact,t/BOUNCE)
	var reflected := ((contact-start)/BOUNCE).bounce(Vector3.LEFT*side)
	return contact+reflected*BOUNCE_LOSS*(t-BOUNCE)

static func position(k: int, t: float, side: float, route: int, travel: float) -> Vector3:
	var high := route==2
	var src := Vector3(side*4.7,0.57,-7.25)
	if high:
		src = Vector3(side*2.5,3.4,-7.8)
	if route==3:
		src = Vector3(side*0.25,1.25,-9)
	var end := Vector3(side*1.10,0.68,-4.1)
	match k:
		KITE:
			return kite_position(t,side,KITE_FRONT if route==3 else KITE_NEAR)
		EMBER:
			return src.lerp(end,t)+Vector3(-side*1.32,0.3,0.28)*sin(PI*t)
		SHARD:
			return shard(t,side)
		GRENADE:
			if high:
				src = Vector3(side*2.4,1.75,-8.7)
			if route<2:
				src = Vector3(side*2.38,0.78,-8.9)
			var seconds := travel*t
			var gravity := Vector3.DOWN*GRAVITY
			var vel := (end-src)/travel-gravity*travel*0.5
			return src+vel*seconds+gravity*seconds*seconds*0.5
		RIFT:
			return Vector3(3.18*side,0.39,-6.48+smoothstep(0.62,0.99,t)*1.56)
		BLOOM:
			return Vector3(3.36*side,0.71,-5.40) if route<2 else Vector3(1.15*side,1.04,-4.95)
		RAY:
			return src.lerp(Vector3(side*1.14,0.64,-4.3),smoothstep(0,0.73,t))+Vector3.UP*0.14*sin(t*TAU)
		EYE:
			return Vector3(side*(1.25-0.44*t),0.60+0.10*sin(PI*t),-5.2+0.68*t)
		WAVE:
			return Vector3(0,0,-WAVE_START*(1.0-t))
	return end
