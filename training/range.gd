extends Node3D

const MathAim = preload("res://core/sensitivity.gd")
const Hall = preload("res://training/hall.gd")
var compass := preload("res://training/compass.gd").new()
var integrator := MathAim.new()
var camera := Camera3D.new()
var balls: Array[MeshInstance3D] = []
var born := [0.0,0.0,0.0,0.0,0.0,0.0]
var p: Dictionary
var view := Vector2.ZERO
var elapsed := 0.0
var hits := 0
var shots := 0
var tracking := 0.0
var acquisition := 0.0
var flash := 0.0
var on_target := false
var phase := 0.0
const Grid = preload("res://training/grid.gd")
const HitSound = preload("res://training/hit_sound.gd")
const COLORS := [Color("ff453a"),Color("12e0ff"),Color("ffe14e"),Color("97ff48"),Color("df75ff")]
var grid := Grid.new()
var sound := HitSound.new()
var mat := StandardMaterial3D.new()
var round_config := {}
var diameter := 10.0
var count := 0
var hit_position := Vector2.ZERO
var fire_bounds := Rect2()
var debug_bounds := Rect2()


const PathLog = preload("res://core/trajectory.gd")
const Profile = preload("res://core/profile.gd")
var path := PathLog.new()
var fx := true
var sparks := 0
var directions := PackedVector2Array()
var next_shot := 0.0
var reveal := 0.0
var premature := 0
var overshoots := 0
var returns := 0
var errors := 0.0
var attempts := PackedFloat64Array()
var distribution := PackedInt32Array([0,0,0,0,0])
var changed := {}
var entry := [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var crossed := [false,false,false,false,false,false]
var moves := PackedVector3Array()
var last_us := 0
var track_step := 0.0
var track_index := 0
var track_from := Vector2.ZERO

func flag_changes():
	for key in Profile.RANK_FIELDS:
		if round_config.has(key) and p[key]!=round_config[key] and not changed.has(key):
			changed[key] = elapsed

func mark_spawn(i: int):
	crossed[i] = false
	entry[i] = Vector3.ZERO
	path.add(elapsed,view.y,PathLog.SPAWN,balls[i].position)

func world_target(i: int):
	var ratio := radius_ratio()
	var dir := Vector3.FORWARD
	# Independent azimuth around the origin, never parented to the camera.
	for trial_id in 96:
		var yaw := randf_range(-PI,PI)
		var pitch := randf_range(-0.09,0.27)
		dir = Vector3(sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
		var gap := asin(ratio)*2.15
		if dir.angle_to(-camera.basis.z)<gap:
			continue
		var free := true
		for j in count:
			if j!=i and balls[j].visible and dir.angle_to(balls[j].position)<gap:
				free = false
		if free:
			break
	var distance := minf(randf_range(7,13),1.9/maxf(0.01,ratio-dir.y))
	set_ball(i,dir*distance,ratio*distance)

func single_target():
	var flick: bool = p.mode==6
	var span := float(round_config.angle_range)
	var d: float = round_config.distance if flick else 9.0
	var r := radius_ratio()*(8.0 if flick else d)*0.65
	var half := rad_to_deg(asin(minf(0.99,r/d)))
	if not flick:
		span = minf(span,camera.fov*0.40-half)
		var yaw := randf_range(half*1.1,maxf(half*1.1,span))*(-1 if randf()<0.5 else 1)
		var up := minf(5,span*0.4)
		var local := Vector3(tan(deg_to_rad(yaw)),tan(deg_to_rad(randf_range(-up,up))),-1)
		var ray := camera.basis*local.normalized()
		var ratio := r/d
		var depth := minf(d,1.9/maxf(0.01,ratio-ray.y))
		set_ball(0,ray*depth,ratio*depth)
		return
	var offset := randf_range(maxf(half*1.1,span*0.55),maxf(half*1.2,span))
	var azimuth := deg_to_rad(view.x+offset*(-1 if randf()<0.5 else 1))
	var elevation := deg_to_rad(clampf(view.y+randf_range(-span,span)*0.22,-4.0,16.0))
	var dir := Vector3(sin(azimuth)*cos(elevation),sin(elevation),-cos(azimuth)*cos(elevation))
	set_ball(0,dir*d,r)

func set_ball(i: int, location: Vector3, radius: float):
	balls[i].position = location
	balls[i].scale = Vector3.ONE*radius
	balls[i].visible = true
	born[i] = elapsed
	mark_spawn(i)

func direction(a: Vector2) -> Vector3:
	var x := deg_to_rad(a.x)
	var y := deg_to_rad(a.y)
	return Vector3(sin(x)*cos(y),sin(y),-cos(x)*cos(y))

func event_time() -> float:
	return elapsed+clampf((Time.get_ticks_usec()-last_us)*0.000001,0,0.1)

# Sweep small angular arcs instead of testing only the rendered endpoints.
func sweep(a: Vector3,b: Vector3,at: float) -> bool:
	var chord := b-a
	var distance := chord.length_squared()
	if distance<1e-14:
		return false
	var best := INF
	var first := -1
	for i in count:
		var ball := balls[i]
		if not ball.visible:
			continue
		var n := ball.position.normalized()
		var t := clampf((n-a).dot(chord)/distance,0,1)
		var mid := (a+chord*t).normalized()
		var r2 := ball.scale.x*ball.scale.x
		if mid.dot(n)<=0 or mid.cross(ball.position).length_squared()>r2:
			continue
		if p.mode!=7 and p.auto and at>=next_shot and t<best:
			best = t
			first = i
		if entry[i]==Vector3.ZERO:
			entry[i] = a-n
			if crossed[i]:
				returns += 1
				crossed[i] = false
		if b.cross(ball.position).length_squared()>r2:
			if (b-n).dot(entry[i])<0 and (p.mode==7 or not p.auto):
				overshoots += 1
				crossed[i] = true
				path.add(at,view.y,PathLog.OVER,b)
			entry[i] = Vector3.ZERO
	if first>=0:
		shoot(first,at,true)
		return true
	return false

func reset_clock():
	last_us = Time.get_ticks_usec()
	moves.clear()
	track_from = Vector2(path.yaw,view.y)

const FlashLane = preload("res://training/flash_lane.gd")
var lane: FlashLane
var hall := Hall.new()
var light := DirectionalLight3D.new()
var fill := DirectionalLight3D.new()

func configure_visuals(settings: Dictionary):
	var c := settings
	var custom: bool = c.quality==3
	var level: int = int(c.lights) if custom else [1,2,0][c.quality]
	var compatible := RenderingServer.get_current_rendering_method()=="gl_compatibility"
	hall.build(c.theme,level)
	light.visible = level>0
	fill.visible = level==2
	light.shadow_enabled = not compatible and level>0 and (c.shadows if custom else c.quality==1)
	for b in balls:
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if light.shadow_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.environment.ambient_light_energy = 1.0 if level==0 else 0.74
	fx = c.effects and c.quality!=2
	sparks = int(c.particles) if custom else [5,14,0][c.quality]

func _ready():
	add_child(hall)
	for j in 24:
		directions.append(Vector2.RIGHT.rotated(j*2.39996))
	add_child(compass)
	compass.hide()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.near = 0.01
	camera.far = 50
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f4f8ff")
	env.ambient_light_energy = 0.72
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("253141")
	camera.environment = env
	add_child(camera)
	camera.make_current()
	light.rotation_degrees = Vector3(-50,-30,0)
	light.light_energy = 0.66
	light.shadow_opacity = 0.38
	light.directional_shadow_max_distance = 27
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(light)
	fill.rotation_degrees = Vector3(-29,128,0)
	fill.light_energy = 0.26
	fill.light_color = Color("b8d9ff")
	add_child(fill)
	var sphere := SphereMesh.new()
	sphere.radius = 1
	sphere.height = 2
	sphere.radial_segments = 32
	sphere.rings = 16
	add_child(sound)
	mat.albedo_color = Color("ff453a")
	mat.emission_enabled = true
	mat.emission = Color("ff2219")
	mat.emission_energy_multiplier = 0.38
	mat.roughness = 0.36
	sphere.material = mat
	for i in range(6):
		var ball := MeshInstance3D.new()
		ball.mesh = sphere
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ball)
		balls.append(ball)

func stop_lane():
	if lane:
		lane.stop()
		sound.volume_db = 0.0

func start_lab(settings: Dictionary):
	stop_lane()
	p = settings
	configure_visuals(p)
	reset_view()
	compass.show()
	count = 0
	mat.albedo_color = COLORS[p.ball_color]
	mat.emission = mat.albedo_color
	for i in balls.size():
		var b := balls[i]
		b.visible = i<4
		b.position = Vector3(0,0,-8).rotated(Vector3.UP,-i*PI/2)
		b.scale = Vector3.ONE*0.17

func start(settings: Dictionary, sequence := -1) -> bool:
	stop_lane()
	compass.hide()
	p = settings
	configure_visuals(p)
	round_config = settings.duplicate()
	diameter = p.diameter
	path.start(p.sample)
	next_shot = 0
	changed.clear()
	attempts.clear()
	distribution.fill(0)
	premature = 0
	overshoots = 0
	returns = 0
	errors = 0
	if sequence>=0:
		grid.rng.seed = sequence
	else:
		grid.rng.randomize()
	mat.albedo_color = COLORS[p.ball_color] if p.mode==3 else COLORS[0]
	mat.emission = mat.albedo_color if p.mode==3 else Color("ff2219")
	hits = 0
	shots = 0
	elapsed = 0
	tracking = 0
	acquisition = 0
	flash = 0
	on_target = false
	reset_view()
	reset_clock()
	path.sample(0,0)
	track_index = 0
	track_step = 1.0/clampi(ceili(0.2*float(p.track_speed)/radius_ratio()),480,4800)
	phase = randf_range(0,TAU)
	for b in balls:
		b.visible = false
	count = 0
	if p.mode==7:
		if not lane:
			lane = FlashLane.new()
			add_child(lane)
		lane.start(round_config)
		count = 2 if p.flash_mode==2 else 1
		for i in count:
			spawn(i)
	elif p.mode == 3:
		if not grid.prepare(p,get_viewport().get_visible_rect().size):
			return false
		count = int(p.grid_count)
		for i in count:
			place_grid(i)
	elif p.mode == 2:
		count = 1
		move_target()
		balls[0].visible = true
		mark_spawn(0)
	elif p.mode==5:
		count = 1
		reveal = randf_range(0.65,2.2)
	else:
		count = 3 if p.mode in [0,4] else 1
		for i in count:
			spawn(i)
	return true

func reset_view():
	integrator.yaw = 0
	integrator.pitch = 0
	view = Vector2.ZERO
	camera.rotation = Vector3.ZERO
	camera.fov = p.horizontal_fov

func place_grid(index: int):
	var b := balls[index]
	b.position = grid.place(index,-camera.basis.z)
	b.scale = Vector3.ONE * grid.radius
	b.visible = true
	born[index] = elapsed
	mark_spawn(index)

func aim(raw: Vector2, stamp := -1.0):
	var before := view
	view = integrator.rotate_view(raw, p)
	camera.rotation = Vector3(deg_to_rad(view.y), -deg_to_rad(view.x), 0.0)

	if count==0 or raw==Vector2.ZERO:
		return
	var dx := MathAim.horizontal(raw.x,p)
	path.yaw += dx
	var at := event_time() if stamp<0 else stamp
	if p.mode==7:
		lane.score.observe(at,-camera.basis.z)
	if p.mode==2:
		if moves.size()<256:
			moves.append(Vector3(at-elapsed,path.yaw,view.y))
		return
	var segments := clampi(ceili(maxf(absf(dx),absf(view.y-before.y))/2),1,720)
	var a := direction(before)
	for i in segments:
		var b := direction(before.lerp(Vector2(before.x+dx,view.y),float(i+1)/segments))
		if sweep(a,b,at):
			break
		a = b

# For a sphere on the optical axis its projected radius is f*tan(asin(r/d)).
# Compute its 3D radius from the desired diameter as a fraction of view height.
func radius_ratio() -> float:
	var screen := get_viewport().get_visible_rect().size
	var half_angle := atan(0.01 * diameter * screen.y / screen.x * tan(deg_to_rad(camera.fov * 0.5)))
	return sin(half_angle)

# Keep a fixed world radius after spawn, including while the player turns.
func spawn(i: int):
	if p.mode==7:
		# Keep each silhouette inside the central opening, including at large FOV.
		var d := 9.0
		var radius := minf(0.84,d*radius_ratio())
		var w := minf(3.33,d*tan(deg_to_rad(camera.fov*0.5))*0.84)
		var h := minf(1.42,d*tan(deg_to_rad(camera.fov*0.5))/get_viewport().get_visible_rect().size.aspect()*0.60)
		var pos := Vector3.ZERO
		var best := -INF
		for attempt in 24:
			var candidate := Vector3(randf_range(radius-w,w-radius),randf_range(radius-h,h-radius),-d)
			var gap := candidate.angle_to(-camera.basis.z)-1.3*asin(radius/d)
			if count==2 and balls[1-i].visible:
				gap = minf(gap,candidate.angle_to(balls[1-i].position)-2.2*asin(radius/d))
			if gap>best:
				best = gap
				pos = candidate
			if gap>0:
				break
		set_ball(i,pos,radius)
		return
	if p.mode==4:
		world_target(i)
		return
	if p.mode in [5,6]:
		single_target()
		return
	if p.mode == 3:
		place_grid(i)
		return
	var screen := get_viewport().get_visible_rect().size
	var focal := screen.x * 0.5 / tan(deg_to_rad(camera.fov * 0.5))
	var micro: bool = p.mode == 1
	var base := 0.014 * minf(1.0,460.0/focal)*diameter/10.0*float(round_config.micro_scale)/100.0 if micro else radius_ratio()
	var size_ratio := base
	var pad := maxf(0,screen.y*diameter/200.0-16.0) if not micro else 0.0
	var avoid_fire := fire_bounds.grow(pad) if fire_bounds.has_area() else Rect2()
	var avoid_debug := debug_bounds.grow(pad) if debug_bounds.has_area() else Rect2()
	var ray := camera.project_ray_normal(screen * 0.5 + Vector2(0.0,screen.y*0.1))
	var best := -INF
	for attempt in range(72):
		var offset := Vector2(randf_range(-0.255,0.255),randf_range(-0.255,0.28)) * screen
		if micro:
			offset = Vector2.RIGHT.rotated(randf_range(0,TAU)) * randf_range(0.045,0.135) * screen.y * float(round_config.micro_space)/100.0
		var point := screen * 0.5 + offset
		if avoid_fire.has_point(point) or avoid_debug.has_point(point):
			continue
		var candidate := camera.project_ray_normal(point)
		var ratio := base if micro else base * candidate.dot(-camera.basis.z)
		var half_angle := asin(ratio)
		var separation := candidate.angle_to(-camera.basis.z) - 1.55 * half_angle
		for j in range(3):
			if j != i and balls[j].visible:
				var other_angle := asin(balls[j].scale.x/balls[j].position.length())
				separation = minf(separation, candidate.angle_to(balls[j].position) - 1.15*(half_angle+other_angle))
		if separation > best:
			best = separation
			ray = candidate
			size_ratio = ratio
		if best > 0.0:
			break
	var distance := randf_range(7,14)
	if ray.y < 0:
		distance = minf(distance, 1.90 / (size_ratio-ray.y))
	elif ray.y > 0:
		distance = minf(distance, 9.0 / (size_ratio+ray.y))
	balls[i].position = ray * distance
	balls[i].scale = Vector3.ONE * distance * size_ratio
	balls[i].visible = true
	born[i] = elapsed
	mark_spawn(i)

func track_position(at: float) -> Vector3:
	var t: float = at*round_config.track_speed/100.0 + phase
	match int(round_config.motion):
		1: return Vector3(3.4*sin(t*1.15),0,-10)
		2: return Vector3(0,0.55+1.5*sin(t*1.87),-10)
		3:
			# Smooth pseudorandom waypoints with deterministic interpolation between frames.
			var n := floori(t)
			var a := track_waypoint(n)
			var b := track_waypoint(n+1)
			return a.lerp(b,smoothstep(0,1,t-n))
	return Vector3(3.4*sin(t*1.15),0.55+sin(t*1.87)*0.84,-10+1.3*cos(t*0.8))

func track_waypoint(n: int) -> Vector3:
	var seed_value := int(phase*1e6)+n
	return Vector3(3.2*sin(hash(seed_value)),0.5+1.4*sin(hash(-seed_value)),-10)

func sample_tracking(dt: float):
	# The integration grid is anchored to the round, not to render frames.
	var ratio := radius_ratio()
	var ray := -camera.basis.z
	var i := 0
	var start := elapsed-dt
	var a := Vector3(0,track_from.x,track_from.y)
	var stamp := (track_index+0.5)*track_step
	while stamp<elapsed:
		if not moves.is_empty():
			var local := stamp-start
			while i<moves.size() and moves[i].x<=local:
				a = moves[i]
				i += 1
			var next := moves[i] if i<moves.size() else a
			var axis := a.lerp(next,clampf((local-a.x)/maxf(0.000001,next.x-a.x),0,1))
			ray = direction(Vector2(axis.y,axis.z))
		var pos := track_position(stamp)
		var radius := -pos.z*ratio
		if ray.dot(pos)>0 and ray.cross(pos).length_squared()<=radius*radius:
			tracking += track_step
		track_index += 1
		stamp = (track_index+0.5)*track_step
	moves.clear()
	track_from = Vector2(path.yaw,view.y)

func move_target():
	balls[0].position = track_position(elapsed)
	balls[0].scale = Vector3.ONE * (-balls[0].position.z * radius_ratio())

# Ray/sphere intersection, nearest positive entry along the optical axis.
func target() -> int:
	var ray := -camera.basis.z
	var nearest := INF
	var index := -1
	for i in count:
		var b := balls[i]
		if not b.visible:
			continue
		var along := ray.dot(b.position)
		var d := b.scale.x * b.scale.x - ray.cross(b.position).length_squared()
		if along > 0 and d >= 0:
			var entry := along - sqrt(d)
			if entry < nearest:
				index = i
				nearest = entry
	return index

func shoot(index: int, at := -1.0, swept := false):
	if at<0:
		at = elapsed
	if p.duration and at>=p.duration:
		return
	if p.mode==7:
		var nearest := INF
		if index>=0:
			var b := balls[index]
			var ray := -camera.basis.z
			nearest = ray.dot(b.position)-sqrt(maxf(0,b.scale.x*b.scale.x-ray.cross(b.position).length_squared()))
		if lane.shoot_device(camera,at,nearest):
			path.add(at,view.y,PathLog.FIRE)
			path.add(at,view.y,PathLog.HIT)
			if p.sound and DisplayServer.get_name()!="headless":
				sound.play()
			return
		lane.score.observe(at,-camera.basis.z)
		lane.score.shot(at,index>=0)
	shots += 1
	var point := balls[index].position if swept and index>=0 else Vector3.ZERO
	path.add(at,view.y,PathLog.FIRE,point)
	if index<0:
		if p.mode==5 and not balls[0].visible:
			premature += 1
		return
	hits += 1
	next_shot = at+round_config.interval*0.001
	flash = 0.16
	var delay := maxf(0,at-born[index])
	acquisition += delay
	path.add(at,view.y,PathLog.HIT,point)
	hit_position = camera.unproject_position(balls[index].position)
	if p.sound and DisplayServer.get_name()!="headless":
		sound.play()
	if p.mode in [5,6]:
		if attempts.size()<8192:
			attempts.append(delay*1000)
		var bin := 0 if delay<0.25 else (1 if delay<0.4 else (2 if delay<0.6 else (3 if delay<1 else 4)))
		distribution[bin] += 1
		errors += rad_to_deg((-camera.basis.z).angle_to(balls[index].position))
		if p.mode==5:
			balls[0].hide()
			reveal = at+randf_range(0.65,2.2)
			return
	spawn(index)
	born[index] = at

func points() -> int:
	return maxi(0,100*hits-25*(shots-hits))

func manual_fire(at := -1.0):
	if p.mode != 2 and (p.mode==7 or not p.auto):
		shoot(target(),at)

func tick(dt: float) -> bool:
	if p.duration > 0:
		dt = minf(dt, p.duration - elapsed)
	elapsed += dt
	last_us = Time.get_ticks_usec()
	path.sample(elapsed,view.y)
	flash = maxf(0, flash-dt)
	if p.mode==7:
		lane.update(elapsed,camera)
		sound.volume_db = lane.muffle
	if p.mode==5 and not balls[0].visible and elapsed>=reveal:
		single_target()
	if p.mode == 2:
		move_target()
		on_target = target() >= 0
		sample_tracking(dt)
	elif p.mode!=7 and p.auto and elapsed>=next_shot:
		var index := target()
		if index >= 0:
			shoot(index,maxf(next_shot,elapsed-dt))
	return p.duration > 0 and elapsed >= p.duration

func stats() -> Dictionary:
	var rate := hits / maxf(elapsed, 0.001)
	var percent := 100.0 * minf(tracking,elapsed) / maxf(elapsed, 0.001)
	var c := round_config
	flag_changes()
	var ms := Array(attempts)
	ms.sort()
	var row := {"rules":4,"aspect":snappedf(get_viewport().get_visible_rect().size.aspect(),0.001),"end_settings":p.duplicate(),"modified":not changed.is_empty(),"changed":changed.duplicate(),
		"overshoots":overshoots,"returns":returns,"error":errors/maxi(hits,1),"premature":premature,
		"median":MathAim.median(ms) if ms else 0,"fastest":ms[0] if ms else 0,"bins":distribution.duplicate(), "motion":c.motion, "track_speed":c.track_speed,
		"micro_scale":c.micro_scale,"micro_space":c.micro_space,"settings":c.duplicate(),
		"vertical_percent":p.vertical_percent,"calibration":p.calibration,"ball_color":c.ball_color if c.mode==3 else 0,"fov":c.horizontal_fov,
		"grid_count":int(c.grid_count),"grid_x":c.grid_x,"grid_y":c.grid_y,
		"grid_extent":grid.extent.snapped(Vector2.ONE*0.0001),"points":points(),
		"date":Time.get_datetime_string_from_system(false,true), "mode":p.mode,
		"duration":p.duration, "auto":p.auto and p.mode not in [2,7], "sensitivity":p.sensitivity,
		"diameter":diameter, "elapsed":elapsed, "hits":hits, "shots":shots, "accuracy":100.0*hits/maxi(1,shots),
		"acquisition":acquisition/maxi(1,hits), "rate":rate, "tracking":percent,
		"score":percent if p.mode == 2 else (float(points()) if p.mode == 3 else rate)}
	if p.mode==7:
		row.flash_stats = lane.score.snapshot()
		row.score = row.flash_stats.success
		row.flash_config = lane.tuning.signature(lane.packs.active)
	return row
