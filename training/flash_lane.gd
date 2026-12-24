extends Node3D

const R = preload("res://training/flash_rules.gd")
const Score = preload("res://training/flash_score.gd")
var score := Score.new()
var art := preload("res://training/flash_art.gd").new()
var shade := ColorRect.new()
var mask := ShaderMaterial.new()
var audio := AudioStreamPlayer.new()
var tones: Array[AudioStreamWAV] = []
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

func _ready():
	add_child(art)
	add_child(audio)
	for k in R.TYPES.size():
		tones.append(make_chirp(k))
	mask.shader = preload("res://training/flash_veil.gdshader")
	shade.material = mask
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.z_index = -1
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()

func make_chirp(k: int) -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 22050
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var pcm := PackedByteArray()
	var frames := 4100
	pcm.resize(frames*2)
	for i in frames:
		var t := i/22050.0
		var f: float = R.TYPES[k].tone
		var a := TAU*f*(t+(1 if k%2 else -1)*t*t)
		var sample := (sin(a)+0.34*sin(2.03*a))*sin(PI*i/frames)*exp(-8*t)
		pcm.encode_s16(i*2,roundi(7300*sample))
	wave.data = pcm
	return wave

func stop():
	hide()
	audio.stop()
	art.clear()
	shade.hide()
	muffle = 0
	phase = 0
	eye_live = false
	duration = 0
	strength = 0
	kind = -1

func start(settings: Dictionary):
	stop()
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
	art.clear()
	kind = type_id if type_id>=0 else (int(p.flash_type) if p.flash_mode==0 else randi_range(0,8))
	route = direction_id if direction_id>=0 else randi_range(0,3)
	side = (-1.0 if route==0 else 1.0) if route<2 else (-1.0 if randi()%2==0 else 1.0)
	launched = at
	var span := R.timing(kind,p.flash_level,route==2)
	travel = span.x
	fuse = span.y
	launch_dir = R.position(kind,0,side,route,travel).normalized()
	source = R.position(kind,0,side,route,travel)
	phase = 1
	locked = false
	eye_live = false
	touched = false
	bounce_count = 0
	result = -1
	status = R.NAMES[kind]+"    /    "+R.INSTRUCTIONS[kind] if p.flash_level<2 else "观察来袭轨迹"
	score.begin(kind,at,-cam.basis.z)
	if p.flash_audio and DisplayServer.get_name()!="headless":
		audio.stream = tones[kind]
		audio.volume_db = -7+muffle
		audio.play()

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
	if eye_live:
		eye_live = false
		art.clear()
		score.add("destroyed",1)
		duration = minf(duration,maxf(0,at-effect_at)+0.12)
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
	art.clear()
	eye_live = kind==R.EYE and result!=R.AVOID
	if eye_live:
		art.forms[kind].show()
	if full_fx and kind<R.RAY:
		art.blast.position = source
		burst_at = at
	status = R.NAMES[kind]+"    /    "+("已击毁" if destroyed else ["成功躲避","部分受影响","完全受影响"][result])
	if result!=R.AVOID:
		effect = maxi(0,kind-5)
		effect_at = at
		intensity = 1.0 if result==R.FULL else 0.46
		duration = R.TYPES[kind].blind*(1 if result==R.FULL else 0.58)
		mask.set_shader_parameter("hue",R.TYPES[kind].tint)
		mask.set_shader_parameter("effect",effect)
	chain += 1
	var burst: bool = p.flash_mode==3 and chain%R.CHAIN_COUNT!=0
	next = at+(R.CHAIN_GAP if burst else float(p.flash_gap))

func update_effect(now: float,cam: Camera3D,aspect: float):
	var age := now-effect_at
	var live := age>=0 and age<duration
	var goal := 0.0
	if live:
		goal = intensity*smoothstep(0,0.105,age)*(1.0-smoothstep(duration*0.32,duration,age))
		if effect==2 and (not eye_live or not R.sight(R.EYE,source,cam.basis,cam.fov,aspect)):
			goal = 0
	if eye_live and not live:
		eye_live = false
		art.forms[R.EYE].hide()
	strength = goal
	muffle = R.MUFFLE_DB*strength if effect==3 else 0.0
	shade.visible = strength>0.001
	if shade.visible:
		var brightness: float = p.flash_light/100.0
		if p.flash_dim:
			brightness = minf(R.LOW_LIMIT,brightness)
		mask.set_shader_parameter("brightness",brightness)
		mask.set_shader_parameter("amount",strength*0.98)
		mask.set_shader_parameter("aspect",aspect)
	var burst := now-burst_at
	art.blast.visible = burst>=0 and burst<0.18
	if art.blast.visible:
		art.blast.scale = Vector3.ONE*(0.34+burst*4.7)
		art.blast.rotation.z = burst*2.4

func update(now: float,cam: Camera3D):
	var aspect := cam.get_viewport().get_visible_rect().size.aspect()
	var ray := -cam.basis.z
	score.observe(now,ray)
	if phase==0 and now>=next:
		launch(next,cam)
	if phase!=0:
		var age := now-launched
		var t := clampf(age/travel,0,1)
		source = R.position(kind,t,side,route,travel)
		if kind==R.SHARD and not touched and t>=R.BOUNCE:
			touched = true
			bounce_count += 1
		art.pose(kind,source,t,age,side,route,travel,full_fx)
		if kind==R.RAY and age>=travel:
			if phase==1:
				locked = R.sight(kind,source,cam.basis,cam.fov,aspect)
				phase = 2
				status = "电浆来袭" if locked else "脱离探测"
			art.scan.hide()
			if locked:
				art.plasma.show()
				art.plasma.position = source.lerp(Vector3.ZERO,clampf((age-travel)/(fuse-travel),0,0.93))
		if age+0.000001>=fuse:
			var outcome := R.AVOID
			match kind:
				R.RAY:
					outcome = R.FULL if locked and not R.blocked(source) else R.AVOID
				R.EYE:
					outcome = R.FULL if R.sight(kind,source,cam.basis,cam.fov,aspect) else R.AVOID
				R.WAVE:
					outcome = R.wave_result(launch_dir,ray)
				_:
					outcome = R.light_result(kind,source,cam.basis,cam.fov,aspect)
			resolve(launched+fuse,outcome)
			score.observe(now,ray)
	update_effect(now,cam,aspect)
