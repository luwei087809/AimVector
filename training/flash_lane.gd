extends Node3D

const R = preload("res://training/flash_rules.gd")
const Score = preload("res://training/flash_score.gd")
var score := Score.new()
var art := preload("res://training/flash_art.gd").new()
var sfx := preload("res://training/flash_sound.gd").new()
var tuning := preload("res://core/tuning.gd").new()
var packs := preload("res://core/packs.gd").new()
var rng := RandomNumberGenerator.new() # player actions never consume this stream
var models := {}
var preview := false
var preview_auto := true
var eye_until := -1.0
var last_now := 0.0
var wave_offset := 0.0
var charged := false
var shade := ColorRect.new()
var mask := ShaderMaterial.new()
var p := {}
var kind := -1
var side := 1.0
var route := 0
var phase := 0
var launched := 0.0
var travel := 0.0
var fuse := 0.0
var next := 0.0
var chain := 0
var source := Vector3.ZERO
var locked := false
var result := -1
var status := ""
var burst_at := -5.0
var bounce_count := 0
var touched := false
var effect_at := -5.0
var duration := 0.0
var intensity := 0.0
var strength := 0.0
var effect := 0
var muffle := 0.0
var eye_live := false
var launch_dir := Vector3.FORWARD
var full_fx := false

# KITE: motion, the caster's trigger, exposure and visual recovery have separate clocks.
var kite_rng := RandomNumberGenerator.new()
var kite_preview_seed := 1
var kite_preset := R.KITE_FRONT
var kite_round_preset := -1  # optional single-round shortcut, never persisted
var kite_log: Array[Dictionary] = []  # lab only, exact seconds from launch
var kite_origin := Vector2(0.5,0.5)
var kite_trigger_at := -INF
var kite_anchor := Vector3.ZERO
var kite_veil_hold := 0.0
var kite_draw_burst := false
var kite_pending_duration := 0.0
var kite_pending_hold := 0.0
var kite_pending_intensity := 0.0
var kite_queue: Array = []
var kite_cursor := 0
var kite_log_start := 0.0

func _ready():
	add_child(art)
	add_child(sfx)
	reload()
	mask.shader = preload("res://training/flash_veil.gdshader")
	shade.material = mask
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.z_index = -1
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()

# Re-read tuning and packs, then build every model and stream ahead of play.
func reload():
	tuning.read()
	packs.scan()
	refresh()

func refresh():
	tuning.pack_layer = packs.params()
	tuning.apply()
	for node in models.values():
		node.queue_free()
	models.clear()
	for k in R.TYPES.size():
		var scene: Node3D = packs.model(k)
		if scene:
			add_child(scene)
			scene.hide()
			models[k] = scene
			var player := scene.find_child("AnimationPlayer",true,false) as AnimationPlayer
			if player and not player.get_animation_list().is_empty():
				var clip := player.get_animation_list()[0]
				player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
				player.play(clip)
				player.pause()
	sfx.preload_streams(packs,range(R.TYPES.size()))

func visible_cues() -> bool:
	return preview or tuning.global.perception!=2

func show_form(pos: Vector3, age: float):
	var node: Node3D = models.get(kind)
	if node:
		art.forms[kind].hide()
		node.show()
		node.position = pos
		if kind==R.KITE:
			node.basis = art.forms[kind].basis*Basis(Vector3.UP,deg_to_rad(tuning.value(kind,"yaw")))
		else:
			node.rotation.y = deg_to_rad(tuning.value(kind,"yaw"))
		node.scale = Vector3.ONE*tuning.value(kind,"scale")
		var player := node.find_child("AnimationPlayer",true,false) as AnimationPlayer
		if player and player.assigned_animation!="":
			var length := player.get_animation(player.assigned_animation).length
			if length>0:
				player.seek(fposmod(age*tuning.value(kind,"anim"),length),true)
	else:
		art.forms[kind].scale *= tuning.value(kind,"scale")
		art.forms[kind].rotation.y += deg_to_rad(tuning.value(kind,"yaw"))

func hide_forms():
	art.clear()
	for node in models.values():
		node.hide()

func stop():
	hide()
	sfx.stop_all()
	sfx.set_kite_rate(1.0)
	sfx.muffle(0)
	kite_round_preset = -1
	kite_trigger_at = -INF
	kite_draw_burst = false
	kite_queue.clear()
	kite_cursor = 0
	kite_log.clear()
	hide_forms()
	preview = false
	eye_until = -1
	shade.hide()
	muffle = 0
	phase = 0
	eye_live = false
	duration = 0
	strength = 0
	kind = -1

func start(settings: Dictionary):
	stop()
	reload()
	rng.seed = randi() # follows seed() in tests, random otherwise
	kite_rng.seed = rng.seed ^ 0x4B495445
	last_now = 0
	show()
	p = settings
	chain = 0
	score.reset()
	next = 1.15
	result = -1
	status = "保持瞄准，留意来袭方向"
	burst_at = -5
	full_fx = p.quality!=2 and p.effects

func launch(at: float, cam: Camera3D, type_id := -1, direction_id := -1):
	sfx.stop_all()
	hide_forms()
	kind = type_id if type_id>=0 else (int(p.flash_type) if p.flash_mode==0 else rng.randi_range(0,8))
	route = direction_id if direction_id>=0 else rng.randi_range(0,3)
	side = (-1.0 if route==0 else 1.0) if route<2 else (-1.0 if rng.randi()%2==0 else 1.0)
	launched = at
	var span := R.timing(kind,p.flash_level,route==2)
	travel = span.x
	fuse = span.y
	var jitter: float = tuning.global.fuse_jitter
	if kind==R.KITE:
		if preview:
			kite_preset = clampi(direction_id,0,R.KITE_RANDOM)
		elif kite_round_preset>=0:
			kite_preset = kite_round_preset
		elif direction_id>=0:
			# Legacy explicit direction launch: keep fixed timings reproducible.
			kite_preset = R.KITE_FRONT if route==3 else R.KITE_NEAR
		else:
			kite_preset = kite_rng.randi_range(R.KITE_FRONT,R.KITE_RANDOM)
		span = R.kite_span(kite_preset,p.flash_level,kite_rng.randf())
		travel = span.x
		fuse = maxf(0.035,span.y+(rng.randf_range(-jitter,jitter) if jitter>0 else 0.0))
	elif jitter>0 and kind!=R.WAVE:
		fuse = maxf(travel+(0.05 if kind==R.RAY else 0.0),fuse+rng.randf_range(-jitter,jitter))
	wave_offset = 0.0
	if kind==R.WAVE:
		var reach: float = tuning.global.wave_half+R.PLAYER_RADIUS
		wave_offset = rng.randf_range(-0.6,0.6) if rng.randf()<0.65 else side*(reach+rng.randf_range(0.3,1.2))
	source = place_at(0)
	launch_dir = source.normalized()
	phase = 1
	locked = false
	eye_live = false
	touched = false
	charged = false
	bounce_count = 0
	result = -1
	status = R.NAMES[kind]+"    /    "+R.INSTRUCTIONS[kind] if p.flash_level<2 else "观察来袭轨迹"
	score.begin(kind,at,-cam.basis.z)
	sfx.enabled = p.flash_audio and (preview or tuning.global.perception!=1)
	sfx.play(kind,"cast",source,tuning)
	sfx.play(kind,"fly",source,tuning)
	if kind==R.KITE and preview:
		kite_log_start = at
		kite_log.clear()
		kite_note("cast",at)
		kite_note("fly",at)

func place_at(t: float) -> Vector3:
	if kind==R.KITE:
		return R.kite_position(t,side,kite_preset)
	var pos := R.position(kind,t,side,route,travel)
	if kind==R.WAVE:
		pos.x += wave_offset
	return pos

func preview_start(settings: Dictionary, type_id: int, direction_id: int, cam: Camera3D = null):
	stop()
	show()
	preview = true
	p = settings.duplicate()
	p.flash_audio = bool(settings.flash_audio) if type_id==R.KITE else true
	p.flash_mode = 0
	p.flash_type = type_id
	rng.seed = kite_preview_seed if type_id==R.KITE and direction_id==R.KITE_RANDOM else 1
	kite_rng.seed = rng.seed ^ 0x4B495445
	chain = 0
	last_now = 0
	burst_at = -5
	effect_at = -5
	duration = 0
	score.reset()
	full_fx = p.quality!=2 and p.effects
	launch(0,cam if cam else get_viewport().get_camera_3d(),type_id,direction_id)

# Lab only. A formal round can never be detonated by any player action.
func detonate(now: float, cam: Camera3D) -> bool:
	if not preview or phase==0:
		return false
	fuse = maxf(0,now-launched)
	if kind==R.KITE:
		# Manual mode deliberately bypasses the auto deadline gate, not geometry.
		kite_detonate_at(launched+fuse,cam)
	update(now,cam)
	return true

func kite_lab_start(settings: Dictionary, cam: Camera3D, preset_id: int, manual := true):
	preview_auto = not manual
	preview_start(settings,R.KITE,preset_id,cam)

func kite_lab_detonate(now: float, cam: Camera3D) -> bool:
	return kind==R.KITE and detonate(now,cam)

func kite_lab_set_rate(rate: float):
	if preview and kind==R.KITE:
		sfx.set_kite_rate(clampf(rate,0.1,2.0))

func kite_note(event: String, at: float):
	if preview:
		kite_log.append({"name":event,"time":at-kite_log_start})

func kite_brightness() -> float:
	var requested: float = p.flash_light/100.0
	if p.flash_dim:
		return minf(R.LOW_LIMIT,requested)
	return minf(requested,requested*tuning.value(R.KITE,"glow"))

# The exposure is sampled once at T, not at onset. A late frame samples the
# exact trajectory at the deadline, never the point reached at the end of the frame.
func kite_detonate_at(at: float, cam: Camera3D):
	if phase==0 or kind!=R.KITE:
		return
	source = place_at(maxf(0.0,(at-launched)/travel))
	var vp := cam.get_viewport().get_visible_rect()
	var result_at_t := R.light_result(R.KITE,source,cam.basis,cam.fov,vp.size.aspect())
	var local := cam.to_local(source)
	if local.z<-0.001:
		kite_origin = (cam.unproject_position(source)-vp.position)/vp.size
	else:
		# Points beside/behind the eye have no finite front projection. Preserve
		# the side for the edge-only partial effect instead of mirroring its light.
		var d := Vector2(local.x,-local.y).normalized()
		kite_origin = Vector2(0.5,0.5)+d*1.5
	kite_trigger_at = at
	kite_anchor = source
	kite_draw_burst = visible_cues()
	kite_note("detonate",at)
	burst_at = -5 # never show the generic explosion on top of KITE
	resolve(at,result_at_t)

func kite_set_timeline(at: float, outcome: int):
	# A new burst replaces the previous bird's audio/particles; a successful turn
	# never introduces its own veil. A prior independent veil may finish normally.
	var recovery_delay := 0.46
	kite_queue.clear()
	kite_cursor = 0
	kite_queue.append([0.040,"rays"])
	kite_queue.append([0.100,"feathers"])
	kite_queue.append([0.160,"core"])
	var offset := tuning.value(R.KITE,"sound_offset")
	kite_queue.append([maxf(0.0,R.KITE_CHARGE+offset),"charge"])
	kite_queue.append([maxf(0.0,R.KITE_IMPACT+offset),"burst"])
	if outcome!=R.AVOID:
		kite_pending_intensity = 1.0 if outcome==R.FULL else 0.42
		kite_pending_duration = R.TYPES[R.KITE].blind if outcome==R.FULL else R.TYPES[R.KITE].partial
		kite_pending_hold = kite_pending_duration*(R.KITE_FULL_HOLD/float(R.BASE_TYPES[R.KITE].blind) if outcome==R.FULL else 0.39)
		recovery_delay = R.KITE_BLIND_ON+kite_pending_hold
		kite_queue.append([R.KITE_BLIND_ON,"veil_on"])
		kite_queue.append([R.KITE_BLIND_ON+kite_pending_duration,"restored"])
	kite_queue.append([maxf(recovery_delay,R.KITE_IMPACT+offset+0.035),"recovery"])
	kite_queue.sort_custom(func(a,b): return a[0]<b[0])

func kite_events_until(now: float):
	# Dispatch every crossed boundary once. Stored stamps use simulation time,
	# not the quantised render tick or AudioServer output latency.
	if kite_trigger_at==-INF:
		return
	var age := now-kite_trigger_at
	while kite_cursor<kite_queue.size() and age+0.0000001>=float(kite_queue[kite_cursor][0]):
		var mark: Array = kite_queue[kite_cursor]
		kite_cursor += 1
		var event: String = mark[1]
		kite_note(event,kite_trigger_at+float(mark[0]))
		if event=="veil_on":
			# Do not truncate a preceding effect at shatter; take ownership only at onset.
			effect = 4
			effect_at = kite_trigger_at+R.KITE_BLIND_ON
			intensity = kite_pending_intensity
			duration = kite_pending_duration
			kite_veil_hold = kite_pending_hold
			mask.set_shader_parameter("effect",4)
			mask.set_shader_parameter("kite_origin",kite_origin)
			mask.set_shader_parameter("kite_detail",full_fx and not p.flash_dim)
		elif event in ["charge","burst","recovery"]:
			sfx.play(R.KITE,event,kite_anchor,tuning)
	if kite_draw_burst and age>=0:
		art.kite_burst(kite_anchor,age,full_fx,kite_brightness())
		if age>=R.KITE_BLIND_ON:
			kite_draw_burst = false
	if not kite_draw_burst and kite_cursor>=kite_queue.size():
		kite_trigger_at = -INF

func kite_update_flight(now: float, cam: Camera3D):
	var age := maxf(0.0,now-launched)
	if (not preview or preview_auto) and age+0.0000001>=fuse:
		kite_detonate_at(launched+fuse,cam)
		score.observe(now,-cam.basis.z)
		return
	var t := age/travel
	source = place_at(t)
	if visible_cues():
		# A centred derivative produces a stable heading and turn rate at all FPS.
		const DT := 0.008
		var before := place_at(maxf(0.0,(age-DT)/travel))
		var after := place_at((age+DT)/travel)
		var velocity := (after-before)/(DT+minf(age,DT))
		var incoming := (source-before).normalized()
		var outgoing := (after-source).normalized()
		var bank := -clampf(0.20*atan2(incoming.cross(outgoing).y,incoming.dot(outgoing))/DT,-0.70,0.70)
		art.pose_kite(source,velocity,age*tuning.value(R.KITE,"anim"),bank,full_fx)
		show_form(source,age)
	else:
		hide_forms()
	sfx.follow(R.KITE,"fly",source,tuning)

func can_destroy() -> bool:
	return (kind==R.RAY and phase==1) or (kind==R.EYE and (phase==1 or eye_live))

func shoot_device(cam: Camera3D, at: float, nearest: float) -> bool:
	if not can_destroy() or R.blocked(source):
		return false
	var radius := R.RAY_RADIUS if kind==R.RAY else R.EYE_RADIUS
	var ray := -cam.basis.z
	var along := ray.dot(source)
	var delta := radius*radius-ray.cross(source).length_squared()
	if along<=0 or delta<0 or along-sqrt(delta)>=nearest:
		return false
	sfx.stop(kind,"sustain")
	sfx.play(kind,"destroy",source,tuning)
	if eye_live:
		eye_live = false
		eye_until = -1
		hide_forms()
		score.add("destroyed",1)
		status = "已击碎凝视，恢复视野"
	else:
		score.observe(at,ray)
		resolve(at,R.AVOID,true)
	return true

func resolve(at: float, outcome: int, destroyed := false):
	if phase==0:
		return
	result = outcome
	score.resolve(at,result,destroyed)
	phase = 0
	hide_forms()
	sfx.stop(kind,"fly")
	sfx.stop(kind,"charge")
	# The eye lives on its own clock: looking away never removes it.
	eye_live = kind==R.EYE and not destroyed
	eye_until = at+tuning.global.eye_life if eye_live else -1.0
	if eye_live:
		art.forms[kind].position = source
		art.forms[kind].show()
		show_form(source,fuse)
		sfx.play(kind,"sustain",source,tuning)
	if not destroyed and kind<R.RAY and kind!=R.KITE:
		sfx.play(kind,"burst",source,tuning)
		if full_fx and visible_cues():
			art.blast.position = source
			burst_at = at
	if not destroyed and kind>=R.EYE:
		sfx.play(kind,"burst" if kind==R.EYE else "hit" if result!=R.AVOID else "burst",source,tuning)
	if kind==R.RAY and result!=R.AVOID:
		sfx.play(kind,"hit",Vector3(0,0,-0.5),tuning)
	status = R.NAMES[kind]+"    /    "+("已击毁" if destroyed else ["成功躲避","部分受影响","完全受影响"][result])
	if kind==R.KITE:
		kite_set_timeline(at,outcome)
	elif kind==R.EYE:
		if eye_live:
			effect = 2
			duration = 0
	elif result!=R.AVOID:
		effect = maxi(0,kind-5)
		effect_at = at
		intensity = 1.0 if result==R.FULL else 0.46
		duration = R.TYPES[kind].blind if result==R.FULL else R.TYPES[kind].partial
		var hue: Color = R.TYPES[kind].tint
		var custom: String = packs.entry(kind).get("burst","")
		mask.set_shader_parameter("hue",Color.html(custom) if custom else hue)
		mask.set_shader_parameter("effect",effect)
	chain += 1
	var burst: bool = p.flash_mode==3 and chain%R.CHAIN_COUNT!=0
	next = at+(R.CHAIN_GAP if burst else float(p.flash_gap)+rng.randf()*tuning.global.gap_jitter)
	if eye_live:
		next = maxf(next,eye_until+R.CHAIN_GAP)

func update_effect(now: float,cam: Camera3D,aspect: float):
	var dt := clampf(now-last_now,0,0.25)
	last_now = now
	if eye_live and now>=eye_until:
		eye_live = false
		sfx.stop(R.EYE,"sustain")
		hide_forms()
	var goal := 0.0
	if kind==R.EYE and phase==0:
		var seeing: bool = eye_live and R.sight(R.EYE,source,cam.basis,cam.fov,aspect)
		goal = move_toward(strength,1.0 if seeing else 0.0,dt/0.08)
		effect = 2
		mask.set_shader_parameter("effect",2)
	else:
		var age := now-effect_at
		if age>=0 and age<duration:
			if effect==4:
				var tail := maxf(0.001,duration-kite_veil_hold)
				var warm := smoothstep(kite_veil_hold,kite_veil_hold+tail*0.40,age)
				goal = intensity*(1.0-smoothstep(kite_veil_hold+tail*0.08,duration,age))
				mask.set_shader_parameter("kite_age",age)
				mask.set_shader_parameter("kite_after",warm)
			else:
				goal = intensity*smoothstep(0,0.105,age)*(1.0-smoothstep(duration*0.32,duration,age))
	strength = goal
	muffle = R.MUFFLE_DB*strength if effect==3 else 0.0
	sfx.muffle(muffle)
	shade.visible = strength>0.001
	if shade.visible:
		var brightness: float = p.flash_light/100.0
		if p.flash_dim:
			brightness = minf(R.LOW_LIMIT,brightness)
		var g: Dictionary = tuning.global
		mask.set_shader_parameter("brightness",kite_brightness() if effect==4 else brightness*(tuning.value(kind,"glow") if kind>=0 and not p.flash_dim else 1.0))
		mask.set_shader_parameter("amount",strength if effect==2 else strength*0.98)
		mask.set_shader_parameter("aspect",aspect)
		mask.set_shader_parameter("eye_radius",g.eye_radius)
		mask.set_shader_parameter("eye_soft",g.eye_soft)
		mask.set_shader_parameter("eye_opacity",g.eye_opacity)
		mask.set_shader_parameter("eye_color",Color(g.eye_red,g.eye_green,g.eye_blue))
	var burst := now-burst_at
	art.blast.visible = burst>=0 and burst<0.18
	if art.blast.visible:
		art.blast.scale = Vector3.ONE*(0.34+burst*4.7)
		art.blast.rotation.z = burst*2.4

func update(now: float,cam: Camera3D):
	var aspect := cam.get_viewport().get_visible_rect().size.aspect()
	var ray := -cam.basis.z
	score.observe(now,ray)
	kite_events_until(now)
	if phase==0 and now>=next and not preview:
		launch(next,cam)
	if phase!=0 and kind==R.KITE:
		kite_update_flight(now,cam)
		if phase==0:
			kite_events_until(now)
	elif phase!=0:
		var age := now-launched
		var t := clampf(age/travel,0,1)
		source = place_at(t)
		if kind==R.SHARD and not touched and t>=R.BOUNCE:
			touched = true
			bounce_count += 1
			sfx.play(kind,"bounce",R.shard(R.BOUNCE,side),tuning)
		art.pose(kind,source,t,age*tuning.value(kind,"anim"),side,route,travel,full_fx)
		if kind==R.WAVE:
			art.forms[kind].rotation.y = 0
			art.forms[kind].scale.x = tuning.global.wave_half*2.0/9.0
		show_form(source,age)
		sfx.follow(kind,"fly",source,tuning)
		var lead: float = fuse-0.3+tuning.value(kind,"sound_offset")
		if not charged and age>=lead and kind!=R.WAVE:
			charged = true
			sfx.play(kind,"charge",source,tuning)
		if not visible_cues():
			hide_forms()
		if kind==R.RAY and age>=travel:
			if phase==1:
				locked = R.sight(kind,source,cam.basis,cam.fov,aspect)
				phase = 2
				status = "电浆来袭" if locked else "脱离探测"
			art.scan.hide()
			if locked:
				art.plasma.visible = visible_cues()
				art.plasma.position = source.lerp(Vector3.ZERO,clampf((age-travel)/(fuse-travel),0,0.93))
		if age+0.000001>=fuse and (preview_auto or not preview):
			var outcome := R.AVOID
			match kind:
				R.RAY:
					outcome = R.FULL if locked and not R.blocked(source) else R.AVOID
				R.EYE:
					outcome = R.FULL if R.sight(kind,source,cam.basis,cam.fov,aspect) else R.AVOID
				R.WAVE:
					outcome = R.FULL if R.wave_hits(wave_offset,tuning.global.wave_half) else R.AVOID
				_:
					outcome = R.light_result(kind,source,cam.basis,cam.fov,aspect)
			resolve(launched+fuse,outcome)
			score.observe(now,ray)
	update_effect(now,cam,aspect)
