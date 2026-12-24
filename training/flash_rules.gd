extends RefCounted

# Original training rules. All times, angles and distances are estimates.
# speed = nominal path units/s, fuse = additional seconds, blind = recovery seconds.
enum { KITE, EMBER, SHARD, GRENADE, RIFT, BLOOM, RAY, EYE, WAVE }
enum { AVOID, PARTIAL, FULL }
const NAMES := ["风翎","烬弧","折晶","脉冲弹","裂墙","钢花","巡游鳐","凝视","暮潮"]
const INSTRUCTIONS := ["翅膀收拢前转向","识别左右弧线，快速背身","反弹后背身","辨别高低抛和延时","观察墙面聚能","花瓣展开前转身","射毁或在锁定前转开","射毁或避开视线","斜向侧转避开波面"]
const MODES := ["单项训练","随机训练","综合训练","连续闪光"]
const TYPES := [
	{speed=7.6, path=6.6, fuse=0.19, blind=1.55, angle=103.0, tint=Color("59edab"), tone=810},
	{speed=10.0, path=4.0, fuse=0.15, blind=1.35, angle=97.0, tint=Color("ff802f"), tone=540},
	{speed=9.2, path=6.9, fuse=0.17, blind=1.65, angle=106.0, tint=Color("35baff"), tone=1060},
	{speed=8.3, path=5.4, fuse=0.18, blind=1.7, angle=108.0, tint=Color("77fef7"), tone=410},
	{speed=4.0, path=2.4, fuse=0.20, blind=1.55, angle=100.0, tint=Color("ffb856"), tone=245},
	{speed=3.6, path=2.6, fuse=0.27, blind=1.8, angle=100.0, tint=Color("ff9bc1"), tone=970},
	{speed=5.0, path=4.0, fuse=0.32, blind=1.45, angle=62.0, tint=Color("54efff"), tone=735},
	{speed=4.8, path=2.8, fuse=0.12, blind=1.9, angle=54.0, tint=Color("cf75ff"), tone=620},
	{speed=10.0, path=10.0, fuse=0.17, blind=1.75, angle=56.0, tint=Color("9880fa"), tone=170}
]
const PACE := [0.78,1.0,1.24]
const WALLS := [AABB(Vector3(-7.45,-2,-6.2),Vector3(4.8,4.1,0.6)),
	AABB(Vector3(2.65,-2,-6.2),Vector3(4.8,4.1,0.6))]
const HIGH_EXTRA := 0.48
const GRAVITY := 10.8
const BOUNCE := 0.43
const BOUNCE_LOSS := 0.79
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

# A wave crosses the player's position. Lateral alignment exposes the smallest profile.
static func wave_result(origin: Vector3, forward: Vector3) -> int:
	var theta := rad_to_deg(forward.angle_to(origin))
	var edge := minf(theta,180-theta)
	if edge>=TYPES[WAVE].angle:
		return AVOID
	return PARTIAL if edge>32 else FULL

static func timing(k: int, level: int, high: bool) -> Vector2:
	var c: Dictionary = TYPES[k]
	var extra := HIGH_EXTRA if k==GRENADE and high else 0.0
	var travel: float = (c.path/c.speed+extra)/PACE[level]
	return Vector2(travel,travel+c.fuse/PACE[level])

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
			var ctrl := Vector3(-side*2.3,2.35,-5.7)
			return src.bezier_interpolate(ctrl,Vector3(-side*1.8,0.3,-4.6),end,t)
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
			return Vector3(side*0.18,0,-1).normalized()*(10.0-9.55*t)
	return end
