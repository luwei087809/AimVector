extends SceneTree
# Offline KITE regression suite. Run headless with a fresh XDG_DATA_HOME so
# installed user packs/tuning never take part. Frame clocks below are simulated;
# these tests do not claim device FPS, speaker latency or pixel-perfect matches.
const R = preload("res://training/flash_rules.gd")
const Lane = preload("res://training/flash_lane.gd")
const Profile = preload("res://core/profile.gd")
const MARKS := {"detonate":0.0, "rays":0.040, "feathers":0.100, "core":0.160, "veil_on":0.220}
var checks := 0
var failures := 0
var f
var cam := Camera3D.new()
var settings: Dictionary
var world := Node3D.new()

func _initialize():
	run.call_deferred()

func check(ok: bool, where: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL KITE: "+where)

func near(a: float, b: float, where: String, tolerance := 0.00001):
	check(absf(a-b)<=tolerance, "%s (actual %.6f; reference %.6f)" % [where,a,b])

func event_times() -> Dictionary:
	var times := {}
	var previous := -1.0
	var ordered := true
	for row in f.kite_log:
		ordered = ordered and not times.has(row.name) and row.time>=previous-0.000001
		times[row.name] = row.time
		previous = row.time
	check(ordered, "each event occurs once, in chronological order")
	return times

func assert_event(times: Dictionary, key: String, expected: float, label: String):
	check(times.has(key), "%s: %s exists" % [label,key])
	if times.has(key):
		near(times[key],expected,"%s: %s deadline"%[label,key],0.0001)

func lab(preset: int, manual := false, yaw := 0.0):
	cam.rotation = Vector3(0,deg_to_rad(yaw),0)
	f.kite_lab_start(settings,cam,preset,manual)
	f.sfx.log.clear() # some tests explicitly restart to check cast + fly as well

func clock_run(fps: int) -> Dictionary:
	var label := "%d fps"%fps
	# Off-axis but safely inside the original full-blind cone.
	cam.rotation = Vector3(0,deg_to_rad(13.0),0)
	f.sfx.log.clear()
	f.kite_lab_start(settings,cam,0,false)
	var t: float = f.fuse
	var first_hit := -1.0
	var first_seen := -1.0
	var max_screen := 0.0
	var last_visible := -1.0
	var result_at := Vector3.ZERO
	var uv := Vector2.ZERO
	for i in ceili((t+3.6)*fps)+1:
		var now := float(i)/fps
		f.update(now,cam)
		if f.phase==0 and first_hit<0:
			first_hit = now
			result_at = f.source
			uv = cam.unproject_position(result_at)/cam.get_viewport().get_visible_rect().size
		if f.shade.visible:
			if first_seen<0:
				first_seen = now
			max_screen = maxf(max_screen,f.strength)
			last_visible = now
	check(f.result==R.FULL and f.score.total.attempts==1,label+": one full outcome")
	near(f.score.resolved,t,label+": resolved at analytic trigger")
	check(first_hit>=t-0.00001 and first_hit<t+1.0/fps+0.00001,label+": first frame at/after trigger")
	check(first_seen>=t+0.22-0.00001 and first_seen<=t+0.22+2.0/fps+0.00002,
		label+": screen onset is separate from world burst")
	check(max_screen>0.90 and last_visible>first_seen+2.06 and not f.shade.visible,
		label+": full exposure, green hold, then restored")
	check(uv.distance_to(Vector2(0.5,0.5))>0.01,label+": non-central fixture")
	check(f.kite_origin.distance_to(uv)<0.001,label+": projection frozen at trigger")
	var times := event_times()
	for key in MARKS:
		assert_event(times,key,t+MARKS[key],label)
	assert_event(times,"cast",0,label)
	assert_event(times,"fly",0,label)
	if times.has("recovery") and times.has("veil_on"):
		near(times.recovery-times.veil_on,2.06,label+": green phase duration",0.002)
	else:
		check(false,label+": report green-to-warm transition")
	check(times.has("restored") and times.get("restored",0)>times.get("recovery",0),
		label+": warm afterimage ends after green hold")
	var events: Array = f.sfx.log.map(func(row): return row[0])
	check(events==["cast","fly","charge","burst","recovery"],label+": all five positional cues, once")
	check(times.has("charge") and absf(times.charge-t-0.095)<0.038,
		label+": charge agrees with the two reference offsets")
	check(times.has("burst") and absf(times.burst-t-0.325)<0.04,
		label+": sound burst does not set the blind judgement time")
	return {"source":result_at, "events":times, "t":t, "last_visible":last_visible}

func crossings():
	var base := clock_run(60)
	for fps in [120,165]:
		var got := clock_run(fps)
		near(got.t,base.t,"identical trigger for all FPS")
		check(got.source.distance_to(base.source)<0.0001,
			"identical sampled explosion position at "+str(fps))
		check(got.events==base.events,"identical event clocks at "+str(fps))
		near(got.last_visible,base.last_visible,"recovery frame quantization",1.0/60)
	# One stall can cross every post-trigger milestone. No extra judgement or
	# "start a 220 ms timer now" is allowed on the frame that noticed it.
	lab(0)
	var t: float = f.fuse
	f.update(t-0.023,cam)
	check(f.phase!=0 and not f.shade.visible,"before hitch")
	f.update(t+0.41,cam)
	var first: Vector3 = f.source
	check(first.distance_to(base.source)<0.0001,"hitch samples trigger position, not render-frame position")
	check(f.phase==0 and f.result==R.FULL and f.shade.visible and f.score.total.attempts==1,
		"hitch crosses trigger and veil onset without extra delay")
	var times := event_times()
	for key in MARKS:
		assert_event(times,key,t+MARKS[key],"hitch")
	var origin: Vector2 = f.kite_origin
	cam.rotation.y += 0.15
	f.update(t+0.5,cam)
	var uv: Vector2 = f.mask.get_shader_parameter("kite_origin")
	check(uv.distance_to(origin)<0.001 and f.kite_origin.distance_to(origin)<0.001,
		"screen origin stays frozen while looking away after the explosion")
	near(f.mask.get_shader_parameter("brightness"),R.LOW_LIMIT,"low stimulation cap")
	settings.flash_light = 10
	f.update(t+0.51,cam)
	# Some callers intentionally snapshot settings when a preview starts; open a new one.
	lab(0)
	f.update(f.fuse+0.5,cam)
	near(f.mask.get_shader_parameter("brightness"),0.10,"user brightness below cap still applies")
	settings.flash_light = 45
	settings.quality = 2
	lab(0)
	f.update(f.fuse+0.52,cam)
	check(not f.full_fx and f.result==R.FULL and f.shade.visible,
		"low quality preserves timing and result")
	near(f.mask.get_shader_parameter("brightness"),R.LOW_LIMIT,"low quality obeys dim cap")
	settings.quality = Profile.DEFAULTS.quality

func outcome_boundaries():
	# These constants come from v0.2.1, not the implementation under test.
	var src := Vector3(0,0,-5)
	var facing := Basis.IDENTITY
	near(R.TYPES[R.KITE].angle,103,"default KITE angle unchanged")
	for pair in [[48.40,R.FULL],[48.42,R.PARTIAL],[102.99,R.PARTIAL],[103.01,R.AVOID]]:
		var direction := Basis(Vector3.UP,deg_to_rad(pair[0]))
		check(R.light_result(R.KITE,src,direction,120,1.6)==pair[1],"yaw boundary "+str(pair[0]))
	check(R.light_result(R.KITE,Vector3(0,0,-10.01),facing,120,1.6)==R.PARTIAL,"distance 10 full limit")
	check(R.light_result(R.KITE,Vector3(0,0,-16.01),facing,120,1.6)==R.AVOID,"distance 16 hard limit")
	check(R.light_result(R.KITE,Vector3(5,0,-8),facing,120,1.6)==R.AVOID,"opaque wall")
	for data in [[72.0,R.PARTIAL],[180.0,R.AVOID]]:
		lab(0,false,data[0])
		var t: float = f.fuse
		f.update(t+0.35,cam)
		check(f.result==data[1] and f.score.total.attempts==1,"lane outcome at yaw "+str(data[0]))
		if data[1]==R.PARTIAL:
			check(f.shade.visible and f.strength>0 and f.strength<0.8,"partial veil is weaker")
			f.update(t+1.9,cam)
			check(not f.shade.visible,"partial not held for front 2.06 s")
		else:
			check(not f.shade.visible and f.strength<0.001,"avoid never gets a blind veil")
		f.update(t+3.6,cam)
		if data[1]==R.AVOID:
			check(not event_times().has("veil_on"),"avoid never logs a veil start")
		check(not f.shade.visible and f.score.total.attempts==1,"no duplicate aftermath judgement")

func routes_and_manual():
	check(R.KITE_PRESET_NAMES.size()==8,"eight named pilot presets")
	for preset in range(7):
		lab(preset)
		var t: float = f.fuse
		var tr: float = f.travel
		var start: Vector3 = f.source
		f.update(t*0.43,cam)
		var middle: Vector3 = f.source
		f.update(t-0.0001,cam)
		var last: Vector3 = f.source
		check(start.distance_to(middle)>0.02 and middle.distance_to(last)>0.02,
			"preset %d moves throughout flight"%preset)
		if preset==1:
			check(t<tr,"early preset can detonate before travel")
		if preset==3:
			check(t>tr,"late preset detonates after travel")
		if preset==4:
			check(middle.x>start.x+0.15 and last.x<middle.x-0.2,
				"left-turn preset banks to the left before detonation")
		if preset==5:
			check(middle.x<start.x-0.15 and last.x>middle.x+0.2,
				"right-turn preset banks to the right before detonation")
		if preset==6:
			check(R.blocked(start) and not R.blocked(last),"wall emergence has covered and visible samples")
		f.update(t+0.001,cam)
		check(f.phase==0 and f.score.total.attempts==1,"preset %d detonated"%preset)
		near(f.score.resolved,t,"preset %d exact trigger"%preset)
	# Verify that all late-frame paths keep flying AFTER t_norm=1.
	for preset in [0,3,4,5,6]:
		lab(preset,true)
		f.update(f.travel+0.2,cam)
		var post: Vector3 = f.source
		f.update(f.travel+0.6,cam)
		check(f.phase!=0 and f.source.distance_to(post)>0.06,
			"manual preset %d moves beyond endpoint instead of hovering"%preset)
	lab(1,true)
	var button_time: float = f.travel*0.35
	check(f.kite_lab_detonate(button_time,cam),"lab allows early manual trigger")
	near(f.score.resolved,button_time,"button press uses simulation time")
	check(not f.kite_lab_detonate(button_time+0.02,cam),"second manual press is a no-op")
	var snap: Vector3 = f.source
	f.update(button_time+0.05,cam)
	check(f.source.distance_to(snap)<0.0001 and f.score.total.attempts==1,
		"manual trigger freezes source and scores once")
	# Exercise formal update, not the lab button, at a nonzero origin time.
	f.start(settings)
	f.rng.seed = 240122
	var seen_early := false
	var seen_late := false
	var fuses := {}
	f.kite_rng.seed = 991
	for i in 70:
		var launch_time := 12.5+float(i)*5
		f.launch(launch_time,cam,R.KITE)
		seen_early = seen_early or f.fuse<f.travel
		seen_late = seen_late or f.fuse>f.travel
		fuses[snappedf(f.fuse,0.001)] = true
		var t: float = launch_time+f.fuse
		check(not f.detonate(launch_time+0.01,cam),"formal manual control remains disabled")
		f.update(t+0.013,cam)
		near(f.score.resolved,t,"formal enemy controls absolute detonation time")
	check(seen_early and seen_late and fuses.size()>=4,"seeded enemy samples early and delayed triggers")

# Numeric snapshots from the uploaded, unmodified v0.2.1 implementation.
# Sample a different level/route and cover all eight non-KITE motion models.
func legacy_skills():
	var golden := [
		[0.4000000,0.5500000,Vector3(1.0810006,0.8748189,-4.7379017)],
		[0.6048387,0.7419355,Vector3(-1.2287900,0.4129000,-4.4466696)],
		[0.8341057,1.0648749,Vector3(0.8713500,1.5720937,-5.4180999)],
		[0.6000000,0.8000000,Vector3(-3.1800001,0.3900000,-6.1430402)],
		[0.5824373,0.8001792,Vector3(3.3599999,0.7100000,-5.4000001)],
		[1.0256411,1.4358975,Vector3(-1.1400000,0.5009963,-4.3000002)],
		[0.5833333,0.7033333,Vector3(0.9283600,0.6748030,-4.7029200)],
		[0.8064516,0.8064516,Vector3(0.0,0.0,-2.6900001)]
	]
	for k in range(1,9):
		var row: Array = golden[k-1]
		var route: int = k%4
		var span: Vector2 = R.timing(k,k%3,route==2)
		var pos: Vector3 = R.position(k,0.731,-1 if k%2==0 else 1,route,span.x)
		near(span.x,row[0],"v0.2.1 travel "+str(k))
		near(span.y,row[1],"v0.2.1 fuse "+str(k))
		check(pos.distance_to(row[2])<0.0001,"v0.2.1 trajectory "+str(k))

func projected_width(form: Node3D) -> float:
	var nodes := form.find_children("*","MeshInstance3D",true,false)
	if form is MeshInstance3D:
		nodes.append(form)
	var width := cam.get_viewport().get_visible_rect().size.x
	var left := INF
	var right := -INF
	for instance: MeshInstance3D in nodes:
		if instance.mesh==null or not instance.is_visible_in_tree():
			continue
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX]==null:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var point := instance.to_global(vertex)
				var u := cam.unproject_position(point).x/width
				left = minf(left,u)
				right = maxf(right,u)
	return maxf(right-left,0.0)

func assets_and_pools():
	lab(0)
	var node_ids: Array = f.art.find_children("*","",true,false).map(func(n): return n.get_instance_id())
	var audio_ids := {}
	var cues := ["cast","fly","charge","burst","recovery"]
	for cue in cues:
		var player: AudioStreamPlayer3D = f.sfx.players.get(str(R.KITE)+cue)
		if player==null or player.stream==null:
			check(false,"preloaded local "+cue)
			continue
		audio_ids[cue] = [player.get_instance_id(),player.stream.get_instance_id()]
	# Measure the actual vertices of the neutral front preset through the camera,
	# not a hard-coded world span or a bounding box expanded for the trail.
	var t: float = f.fuse
	f.update(0.001,cam)
	var distant := projected_width(f.art.forms[R.KITE])
	var scale0: Vector3 = f.art.forms[R.KITE].scale
	var greatest := 0.0
	var scale_error := 0.0
	for i in 8:
		f.update(t-0.036+float(i)*0.005,cam)
		greatest = maxf(greatest,projected_width(f.art.forms[R.KITE]))
		scale_error = maxf(scale_error,f.art.forms[R.KITE].scale.distance_to(scale0))
	check(scale_error<0.0008,"full bird scale is stable before trigger; wings move separately")
	check(greatest>distant*1.35,"front approach enlarges in perspective")
	check(greatest>=0.095 and greatest<=0.125,"front projected span near 11%%: %.2f%%"%(greatest*100))
	print("Front span: %.2f%% initial, %.2f%% near burst (96 deg horizontal FOV)"%[100*distant,100*greatest])
	for i in 24:
		lab(i%8)
		f.update(f.fuse+0.14,cam)
		f.update(f.fuse+0.37,cam)
		f.update(f.fuse+3.6,cam)
	check(node_ids==f.art.find_children("*","",true,false).map(func(n): return n.get_instance_id()),
		"all pooled nodes keep identity across repeated launches/explosions")
	for cue in audio_ids:
		var player: AudioStreamPlayer3D = f.sfx.players[str(R.KITE)+cue]
		check(audio_ids[cue]==[player.get_instance_id(),player.stream.get_instance_id()],
			"preloaded "+cue+" player and stream stay resident")
	var fly: AudioStreamPlayer3D = f.sfx.players["0fly"]
	f.sfx.place(fly,0,Vector3(5,0,-8),f.tuning)
	var blocked_gain := fly.volume_db
	check(fly.bus=="SkillWall","KITE sound behind wall uses occlusion bus")
	f.sfx.place(fly,0,Vector3(0,0,-4),f.tuning)
	check(fly.bus=="Skill" and fly.volume_db>blocked_gain,"KITE sound in clear restores gain")
	near(fly.max_distance,f.tuning.value(0,"range"),"KITE sound respects distance setting")
	near(fly.volume_db,f.tuning.value(0,"volume"),"KITE sound respects volume setting")

func tuning_compatibility():
	# Persist a custom v0.2.1-format tuning file in an isolated test location.
	# Verify the same settings are read back, not rewritten by the new default.
	var original: Dictionary = settings.duplicate(true)
	f.tuning.set_skill(R.KITE,"blind",0.8)
	f.tuning.set_skill(R.KITE,"partial",0.35)
	f.tuning.set_skill(R.KITE,"angle",85.0)
	f.tuning.set_skill(R.KITE,"volume",-17.0)
	f.tuning.set_skill(R.KITE,"range",13.0)
	f.tuning.set_skill(R.KITE,"glow",1.8)
	f.tuning.apply()
	check(f.tuning.save(),"fixture: save custom v0.2.1-compatible settings")
	var before := FileAccess.get_file_as_bytes(f.tuning.location)
	f.start(settings)
	settings.flash_audio = false
	f.sfx.log.clear()
	cam.rotation=Vector3.ZERO
	f.kite_lab_start(settings,cam,R.KITE_FRONT,false)
	f.update(f.fuse+0.221,cam)
	near(f.duration,0.8,"explicit full blind tuning remains authoritative")
	near(f.mask.get_shader_parameter("brightness"),0.2,"custom glow still respects low-stimulus cap")
	f.update(f.fuse+1.04,cam)
	check(not f.shade.visible,"custom full duration actually finishes early")
	check(f.sfx.log.is_empty(),"muted KITE lab plays no cues")
	settings.flash_audio = true
	lab(0,false,70.0)
	f.update(f.fuse+0.25,cam)
	check(f.result==R.PARTIAL,"custom angle applies in a real KITE run")
	near(f.duration,0.35,"custom partial duration stays independent")
	f.update(f.fuse+0.75,cam)
	check(not f.shade.visible,"custom partial duration finishes on schedule")
	lab(0,false,90.0)
	f.update(f.fuse+0.25,cam)
	check(f.result==R.AVOID,"outside custom cone: avoid rather than partial")
	var fly: AudioStreamPlayer3D = f.sfx.players["0fly"]
	f.sfx.place(fly,0,Vector3(0,0,-4),f.tuning)
	near(fly.volume_db,-17.0,"custom KITE spatial volume preserved")
	near(fly.max_distance,13.0,"custom KITE spatial range preserved")
	check(before==FileAccess.get_file_as_bytes(f.tuning.location),"training/lab don't rewrite existing user file")
	check(original==settings,"lab doesn't overwrite profile settings")
	f.tuning.reset()
	DirAccess.remove_absolute(f.tuning.location)

func visible_stages():
	settings.flash_dim = false
	settings.quality = 0
	lab(0)
	var t: float = f.fuse
	var art = f.art
	f.update(t+0.002,cam)
	check(art.kite_flare.is_visible_in_tree() and art.kite_shatter.visible and not art.kite_lances.visible and not f.shade.visible,"T+2ms: warm fragments only; world remains visible")
	f.update(t+0.048,cam)
	check(art.kite_lances.is_visible_in_tree() and art.kite_ember_core.visible and not art.kite_fronds.visible,"T+48ms: rays and core")
	f.update(t+0.115,cam)
	check(art.kite_fronds.is_visible_in_tree() and art.kite_lances.visible and not f.shade.visible,"T+115ms: feather fragments join")
	f.update(t+0.170,cam)
	check(art.kite_pink_core.is_visible_in_tree() and not f.shade.visible,"T+170ms: pink core before the veil")
	f.update(t+0.223,cam)
	check(not art.kite_flare.visible and f.shade.visible and f.mask.get_shader_parameter("effect")==4,"T+223ms: independent screen shader replaces world burst")
	f.update(t+0.22+2.05,cam)
	near(f.mask.get_shader_parameter("kite_after"),0,"green held immediately before 2.06s")
	f.update(t+0.22+2.48,cam)
	check(f.mask.get_shader_parameter("kite_after")>0.75 and f.strength>0.0 and f.strength<1.0,"warm afterimage fades to the scene")
	settings.flash_dim = true

func run():
	world.add_child(cam)
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 96.0
	root.add_child(world)
	cam.make_current()
	f = Lane.new()
	var prefix := "user://test-kite-%d"%Time.get_ticks_usec()
	f.tuning.location = prefix+".json"
	f.packs.root = prefix+"-packs"
	world.add_child(f)
	await process_frame
	settings = Profile.DEFAULTS.duplicate(true)
	settings.flash_dim = true
	settings.flash_light = 45
	settings.flash_audio = true
	settings.quality = 0
	settings.effects = true
	crossings()
	outcome_boundaries()
	routes_and_manual()
	legacy_skills()
	assets_and_pools()
	visible_stages()
	tuning_compatibility()
	f.stop()
	DirAccess.remove_absolute(f.packs.root)
	print("Kite: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
