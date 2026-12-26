extends "res://tests/run.gd"

const R = preload("res://training/flash_rules.gd")
const Tuning = preload("res://core/tuning.gd")
const Packs = preload("res://core/packs.gd")

# Detonation time and outcome of one kite while the player does `action` each frame.
func kite_run(fps: int, action: Callable) -> Vector3:
	var a = app.arena
	seed(77)
	app.start_round()
	var f = a.lane
	f.launch(0,a.camera,R.KITE,1)
	var frame := 0
	while f.phase!=0 and frame<fps*5:
		action.call(a,f,frame)
		a.tick(1.0/fps)
		frame += 1
	return Vector3(f.score.resolved,f.next,f.result)

func kite():
	var idle := kite_run(120,func(_a,_f,_i): pass)
	var fire := kite_run(120,func(a,f,_i):
		a.camera.look_at(f.source)
		a.manual_fire()
		check(not f.can_destroy() and not f.detonate(a.elapsed,a.camera),"formal round refuses detonation"))
	var turned := kite_run(120,func(a,_f,_i): a.camera.rotation.y = PI)
	near(idle.x,fire.x,"shooting keeps fuse")
	near(idle.x,turned.x,"turning keeps fuse")
	near(idle.y,fire.y,"shooting keeps next arrival")
	check(turned.z==R.AVOID and idle.z!=R.AVOID,"outcome still follows facing")
	for fps in [60,90,144,165]:
		near(kite_run(fps,func(_a,_f,_i): pass).x,idle.x,"frame rate %d"%fps)
	app.arena.lane.tuning.global.fuse_jitter = 0.3
	var f = app.arena.lane
	var seen := {}
	for i in 12:
		f.launch(0,app.arena.camera,R.KITE,1)
		check(absf(f.fuse-R.timing(R.KITE,app.p.flash_level,false).y)<=0.3001,"jitter bounded")
		seen[snappedf(f.fuse,0.001)] = true
	check(seen.size()>5,"random fuse varies")
	f.tuning.global.fuse_jitter = 0.0

func eye():
	var a = app.arena
	app.start_round()
	var f = a.lane
	f.launch(0,a.camera,R.EYE,3)
	a.camera.rotation.y = PI
	a.tick(f.fuse+0.05)
	check(f.result==R.AVOID and f.eye_live and f.art.forms[R.EYE].visible,"eye survives turned back")
	check(not f.shade.visible,"no effect while unseen")
	a.camera.look_at(f.source)
	a.tick(0.2)
	check(f.shade.visible and f.strength>0.99 and f.effect==2,"looking back re-applies")
	near(f.mask.get_shader_parameter("eye_radius"),0.17,"configured radius")
	a.camera.rotation.y = PI
	a.tick(0.2)
	check(not f.shade.visible and f.eye_live,"look away releases only the effect")
	a.camera.look_at(f.source)
	a.tick(f.eye_until-a.elapsed+0.02)
	check(not f.eye_live and not f.shade.visible,"expiry releases")
	check(f.score.total.attempts==1,"one judgement")
	var code: String = f.mask.shader.code
	check("(UV-0.5)" in code and "eye_color" in code and "SCREEN_TEXTURE" not in code,"crosshair centred solid mask, no blur")

func wave():
	var a = app.arena
	app.start_round()
	var f = a.lane
	for offset in [0.0,1.9,2.1,-3.0]:
		var results := []
		for yaw in [0.0,PI/2,PI]:
			f.launch(a.elapsed,a.camera,R.WAVE,0)
			f.wave_offset = offset
			a.camera.rotation.y = yaw
			a.tick(f.fuse-0.01)
			check(f.phase==1,"not before arrival")
			a.tick(0.02)
			results.append(f.result)
		var want := R.FULL if absf(offset)<=1.95 else R.AVOID
		check(results==[want,want,want],"wave geometry only %s"%offset)
	check(f.score.total.attempts==0 and f.score.groups[R.WAVE].attempts==12,"wave excluded from dodge rate")
	f.launch(a.elapsed,a.camera,R.WAVE,0)
	f.wave_offset = 0
	a.tick(f.fuse+0.2)
	check(f.muffle< -10 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Skill"))< -10,"hearing muffled")
	f.stop()
	near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Skill")),0,"bus restored")

func events(f) -> Array:
	return f.sfx.log.map(func(e): return e[0])

func sound():
	var a = app.arena
	app.p.flash_audio = true
	app.start_round()
	var f = a.lane
	# v0.2.2 KITE uses five local cues; the other eight skills retain all eight slots.
	var legacy_events := ["cast","fly","bounce","charge","burst","sustain","destroy","hit"]
	var kite_events := ["cast","fly","charge","burst","recovery"]
	check(f.sfx.players.size()==8*legacy_events.size()+kite_events.size(),"all streams preloaded")
	for kind in 9:
		for cue in (kite_events if kind==R.KITE else legacy_events):
			var key := str(kind)+str(cue)
			var player := f.sfx.players.get(key) as AudioStreamPlayer3D
			check(player!=null and player.stream!=null,"preloaded positional cue "+key)
	f.sfx.log.clear()
	f.launch(0,a.camera,R.SHARD,0)
	check(events(f)==["cast","fly"],"cast on launch")
	check(f.sfx.log[0][2].x<0,"left source is left")
	a.tick(f.travel*R.BOUNCE+0.01)
	check(events(f).count("bounce")==1,"bounce on contact")
	a.tick(f.fuse-a.elapsed-0.02)
	check("burst" not in events(f),"no early burst")
	a.tick(0.03)
	check(events(f).count("burst")==1,"burst on trigger")
	f.sfx.log.clear()
	f.launch(a.elapsed,a.camera,R.EMBER,1)
	check(f.sfx.log[0][2].x>0,"right source is right")
	var player: AudioStreamPlayer3D = f.sfx.players["1cast"]
	f.sfx.place(player,1,Vector3(5,0,-8),f.tuning)
	check(player.bus=="SkillWall","occluded")
	f.sfx.place(player,1,Vector3(0,0,-4),f.tuning)
	check(player.bus=="Skill","clear")
	f.tuning.global.perception = 1.0
	f.sfx.log.clear()
	f.launch(a.elapsed,a.camera,R.KITE,1)
	check(f.sfx.log.is_empty(),"vision only is silent")
	f.tuning.global.perception = 2.0
	f.launch(a.elapsed,a.camera,R.KITE,1)
	a.tick(0.1)
	check(not f.art.forms[R.KITE].visible and events(f).has("cast"),"audio only hides the model")
	f.tuning.global.perception = 0.0

func lab_isolation():
	var a = app.arena
	app.start_round()
	a.tick(0.5)
	var formal: float = a.elapsed
	app.go("flash_setup")
	app.activate("sk_lab")
	var f = a.lane
	check(app.page=="skill_lab" and f.preview,"lab opens")
	app.lab_speed = 0.25
	app.advance_lab(0.4)
	near(app.lab_time,0.1,"slow motion")
	near(a.elapsed,formal,"formal clock untouched")
	app.activate("sk_pause")
	app.advance_lab(1)
	near(app.lab_time,0.1,"paused")
	app.activate("sk_step")
	near(app.lab_time,0.1+1.0/60,"single step")
	app.activate("sk_boom")
	check(f.phase==0,"lab may detonate")
	app.activate("sk_auto")
	app.lab_paused = false
	app.lab_speed = 1.0
	app.advance_lab(5)
	check(f.phase==1,"manual mode waits")
	for i in 9:
		app.activate("sk_pick%d"%i)
		app.advance_lab(0.2)
		check(f.kind==i,"preview %d"%i)
	app.go("flash_setup")
	app.start_round()
	check(not a.lane.preview and a.lane.phase==0,"formal round is not a preview")

func tuning_files():
	var t := Tuning.new()
	t.set_skill(0,"fuse",0.5)
	t.status["0.fuse"] = 1
	t.set_global("eye_radius",0.25)
	var text := t.export_json()
	var u := Tuning.new()
	check(u.import_json(text) and u.value(0,"fuse")==0.5 and u.status["0.fuse"]==1,"round trip")
	near(R.TYPES[0].fuse,0.5,"applied")
	check(not u.import_json('{"format":"aimbridge-tuning/1","skills":{"0":{"fuse":99}}}'),"range checked")
	check(not u.import_json("{bad"),"bad json")
	u.reset()
	near(R.TYPES[0].fuse,R.BASE_TYPES[0].fuse,"reset")

func zipped(files: Dictionary) -> String:
	var path := "user://t_pack.zip"
	var z := ZIPPacker.new()
	z.open(path)
	for name in files:
		z.start_file(name)
		z.write_file(files[name])
		z.close_file()
	z.close()
	return path

func packs():
	var lib := Packs.new()
	lib.root = "user://t_packs"
	Packs.erase_tree(lib.root)
	lib.scan()
	check(lib.install("res://packs/example-pack.zip"),"sample installs: "+lib.error)
	check(lib.installed.has("aimbridge-example") and lib.active.kite=="aimbridge-example","enabled")
	var node := lib.model(R.KITE)
	check(node!=null,"glb loads")
	if node:
		check(node.find_child("Skeleton3D",true,false)!=null,"skeleton")
		var player := node.find_child("AnimationPlayer",true,false) as AnimationPlayer
		check(player!=null and not player.get_animation_list().is_empty(),"animation")
		node.free()
	check(lib.sound(R.KITE,"cast")!=null and lib.sound(R.KITE,"burst")!=null,"pack audio")
	check(lib.sound(R.EMBER,"cast")==null and lib.model(R.EMBER)==null,"fallback")
	var good: Variant = {"format":Packs.FORMAT,"id":"x","name":"x","version":"1","author":"a","source":"s","license":"l","skills":{"kite":{"trail":"#ffffff"}}}
	var man := func(d: Dictionary) -> PackedByteArray: return JSON.stringify(d).to_utf8_buffer()
	var cases := {"no manifest":{"a.txt":PackedByteArray([1])},"script":{"pack.json":man.call(good),"x.gd":PackedByteArray([1])},
		"traversal":{"pack.json":man.call(good),"../x.txt":PackedByteArray([1])},"bad model":{"pack.json":man.call(good),"m.glb":"nope".to_utf8_buffer()},
		"escaping uri":{"pack.json":man.call(good),"m.gltf":'{"buffers":[{"uri":"../../a.bin"}]}'.to_utf8_buffer()},
		"oversized":{"pack.json":man.call(good),"big.txt":PackedByteArray()}}
	cases.oversized["big.txt"].resize(Packs.MAX_FILE+1)
	var wrong: Dictionary = good.duplicate(true)
	wrong.format = "aimbridge-pack/9"
	cases["version"] = {"pack.json":man.call(wrong)}
	var missing: Dictionary = good.duplicate(true)
	missing.skills.kite.model = "none.glb"
	cases["missing file"] = {"pack.json":man.call(missing)}
	for name in cases:
		check(not lib.install(zipped(cases[name])),"rejects "+name)
	check(lib.installed.size()==1,"rejections leave nothing")
	lib.restore()
	check(lib.model(R.KITE)==null,"restore default")
	lib.remove("aimbridge-example")
	check(lib.installed.is_empty(),"delete")
	Packs.erase_tree(lib.root)
	DirAccess.remove_absolute("user://t_pack.zip")

func run():
	seed(21)
	DirAccess.remove_absolute(Tuning.PATH)
	app = App.instantiate()
	app.profile.location = temp
	root.add_child(app)
	await frames()
	app.p.mode = 7
	app.p.flash_mode = 0
	app.p.countdown = false
	app.p.duration = 0
	app.start_round()
	kite()
	eye()
	wave()
	sound()
	lab_isolation()
	tuning_files()
	packs()
	DirAccess.remove_absolute(Tuning.PATH)
	DirAccess.remove_absolute(temp)
	print("Release: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
