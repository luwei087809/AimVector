extends "res://tests/run.gd"

func modes():
	var a = app.arena
	app.p.sound = false
	app.p.mode = 4
	app.p.duration = 0
	app.start_round()
	var behind := 0
	var quadrants := {}
	for i in 360:
		a.spawn(0)
		var target: Vector3 = a.balls[0].position
		quadrants[Vector2(signf(target.x),signf(target.z))] = true
		if target.z>0:
			behind += 1
		check(target.angle_to(a.balls[1].position)>0.08,"angular gap")
		a.aim(Vector2(33,0))
		check(target==a.balls[0].position,"fixed world")
	check(behind>85 and quadrants.size()==4,"full azimuth")
	for fps in [60,90,120,144,165]:
		app.p.fps = fps
		app.p.auto = true
		app.p.mode = 3
		app.p.grid_count = 1.0
		app.p.interval = 200.0
		app.start_round()
		a.balls[0].position = Vector3(0,0,-10).rotated(Vector3.UP,-deg_to_rad(20))
		a.balls[0].scale = Vector3.ONE*0.09
		a.aim(Vector2(350,0),0.0)
		check(a.hits==1,"swept auto hit "+str(fps))
		for frame in fps-1:
			a.balls[0].position = -a.camera.basis.z*10
			a.tick(1.0/fps)
		check(a.hits==5,"cooldown boundary "+str(fps))
		app.start_round()
		a.balls[0].position = Vector3(0,0,-10).rotated(Vector3.UP,-deg_to_rad(20))
		a.balls[0].scale = Vector3.ONE*0.045
		for frame in fps:
			a.aim(Vector2(350.0/fps,0),float(frame+1)/fps)
			a.tick(1.0/fps)
			if a.hits>0:
				break
		check(a.hits==1,"split swept auto hit "+str(fps))
		app.p.mode = 2
		app.p.auto = false
		app.p.motion = 1
		app.p.diameter = 2.5
		app.p.track_speed = 300.0
		app.start_round()
		a.phase = -0.15
		for frame in fps:
			a.tick(1.0/fps)
		if fps==60:
			set_meta("baseline",a.tracking)
		near(a.tracking,get_meta("baseline"),"same tracking "+str(fps),0.00001)
		app.start_round()
		a.phase = 0
		a.track_from = Vector2(-20,0)
		a.path.yaw = -20
		a.integrator.yaw = -20
		for frame in fps:
			a.aim(Vector2(400.0/fps,0),float(frame+1)/fps)
			a.tick(1.0/fps)
		if fps==60:
			set_meta("moving",a.tracking)
		check(a.tracking>0,"moving aim time")
		near(a.tracking,get_meta("moving"),"moving aim consistent",0.001)
		app.start_round()
		a.phase = -0.15
		a.track_from = Vector2(-15,0)
		a.moves.append(Vector3(0.1,15,0))
		a.tick(0.1)
		check(a.tracking>0 and a.tracking<0.1,"moving ray crossing")
	app.p.diameter = 10.0
	app.p.mode = 5
	app.start_round()
	a.manual_fire()
	check(a.premature==1 and a.hits==0,"early")
	for delay in [0.251,0.15,0.71,0.51]:
		a.tick(a.reveal-a.elapsed+0.01)
		check(a.balls[0].visible,"random reveal")
		a.camera.look_at(a.balls[0].position)
		a.tick(delay)
		a.manual_fire()
		check(not a.balls[0].visible,"first hit hides target")
	var row: Dictionary = a.stats()
	near(row.fastest,150,"fastest")
	near(row.median,380.5,"median")
	near(row.acquisition,0.40525,"average")
	check(row.bins==PackedInt32Array([1,1,1,1,0]),"histogram")
	app.p.mode = 6
	app.p.distance = 13.0
	app.start_round()
	near(a.balls[0].position.length(),13.0,"flick distance")
	a.set_ball(0,Vector3(0,0,-10).rotated(Vector3.UP,-deg_to_rad(12)),0.2)
	a.aim(Vector2(200,0))
	a.aim(Vector2(-100,0))
	a.manual_fire()
	check(a.hits==1 and a.overshoots==1 and a.returns==1,"overshoot and correction")
	near(a.stats().error,0,"final angular error",0.0001)
	var markers := {}
	for pt in a.path.snapshot():
		markers[int(pt.w)] = true
	check(markers.size()==5,"all trajectory events")
	a.tick(0.4)
	app.conclude()
	await frames()
	await press("playback")
	check(app.page=="playback","open replay")
	app.seek(0.22)
	check(app.play_time>0,"seek")
	await press("speed0")
	near(app.play_speed,0.25,"speed")
	await press("back")
	await press("home")

func blind_tests():
	app.p.duration = 30
	app.p.sensitivity = 83.0
	app.p.debug = true
	app.p.grid_count = 3.0
	await press("compare")
	await press("ab_begin")
	var previous_sequence := []
	for i in 6:
		var a = app.arena
		check(app.page=="run" and app.ab.active and not app.p.debug and not app.zones.has("=sensitivity"),"hide parameter")
		check(app.p.duration==30 and app.p.grid_count==1 and not app.p.auto,"paired constraints")
		if i==0:
			await press("pause")
			check(not app.zones.has("tune") and not app.zones.has("=sensitivity"),"no pause disclosure")
			await press("resume")
		var seq := []
		for j in 20:
			seq.append(a.balls[0].position)
			a.camera.look_at(a.balls[0].position)
			a.tick(0.5)
			a.manual_fire()
		if i%2:
			check(seq==previous_sequence,"paired sequence")
		previous_sequence = seq
		a.tick(21)
		app.conclude()
		await frames()
		if i!=5:
			await press("ab_next")
	check(app.page=="ab_report" and not app.ab.active,"report")
	for group in 2:
		check(app.ab.results[group].size()==3,"balanced order")
		var report: Dictionary = app.ab.report(group)
		near(report.ms,500,"acquisition")
		near(report.sd,0,"spread")
		near(report.accuracy,100,"accuracy")
	check(app.p.sensitivity==83.0 and app.p.grid_count==3,"restore settings")
	await press("select_b")
	near(app.p.sensitivity,85,"select B")
	await press("compare")
	await press("ab_begin")
	await press("pause")
	await press("home")
	check(not app.ab.active and app.p.sensitivity==85,"abort restores baseline")

func history_checks():
	var model := Profile.new()
	var cfg := Profile.DEFAULTS.duplicate()
	for key in Profile.NEW_FIELDS:
		cfg.erase(key)
	cfg.sensitivity = 70
	check(model.import_json(JSON.stringify({"format":"AimBridge/3","settings":cfg})) and model.p.sensitivity==70,"legacy profile")
	var old := ConfigFile.new()
	old.set_value("settings","interval_old",false)
	old.set_value("presets","1",cfg)
	old.save(temp+".old")
	model.location = temp+".old"
	model.read()
	check(model.slots[1].sensitivity==70,"legacy slot")
	DirAccess.remove_absolute(model.location)
	app.p.mode = 6
	app.start_round()
	var initial: Dictionary = app.arena.stats()
	app.change("sensitivity",90)
	app.change("sensitivity",85)
	app.p.horizontal_fov = 101
	var edited: Dictionary = app.arena.stats()
	check(edited.modified and edited.changed.has("sensitivity") and edited.changed.has("horizontal_fov"),"sticky edit flags")
	check(not model.record(edited) and model.records.is_empty(),"exclude altered")
	for i in 507:
		var r := initial.duplicate()
		r.index = i
		model.record(r)
	check(model.history.size()==500 and model.history[-1].index==7,"capacity")
	var other := initial.duplicate(true)
	other.settings.distance += 1
	check(Profile.group(other)!=Profile.group(initial),"depth groups")
	other = initial.duplicate(true)
	other.duration = 0
	check(Profile.group(other)!=Profile.group(initial),"duration groups")
	app.go("home")

func layout_and_graphics():
	app.p.merge(Profile.DEFAULTS,true)
	await frames()
	await press("settings")
	await press("tab3")
	await press("graphics")
	await press("quality3")
	await press("theme2")
	await press("-render_pct")
	near(root.scaling_3d_scale,0.80,"custom scale")
	await press("finish_graphics")
	await press("tab6")
	await press("sample3")
	await press("back")
	var radius := 0.0
	for quality in [0,1,2,3]:
		app.p.quality = quality
		app.start_round()
		var a = app.arena
		if quality==0:
			radius = a.balls[0].scale.x
		near(a.balls[0].scale.x,radius,"quality preserves hit radius")
		a.aim(Vector2(200,-100))
		near(a.view.x,24,"quality yaw")
		near(a.view.y,10.88,"quality pitch")
		if quality==2:
			check(not a.fx and not a.light.shadow_enabled and root.msaa_3d==0,"competitive")
	for screen in [Vector2(1280,720),Vector2(1584,720),Vector2(2400,1080),Vector2(1024,768)]:
		app.size = screen
		app.layout()
		for page in ["home","setup","compare","settings","graphics","lab","hud_edit"]:
			app.go(page)
			await frames()
			var safe := Rect2(Vector2.ZERO,app.area)
			var ok := true
			for id in app.zones:
				if not safe.encloses(app.zones[id]):
					printerr(page," ",id," ",app.zones[id])
					ok = false
			check(ok,"safe "+page)
	app.go("home")

func long_run():
	app.p.mode = 2
	app.p.duration = 0
	app.p.sample = 3
	app.p.quality = 2
	app.start_round()
	var a = app.arena
	for i in 2000:
		a.tick(1.0/60)
	var before := OS.get_static_memory_usage()
	for i in 108000:
		a.tick(1.0/60)
	var growth := OS.get_static_memory_usage()-before
	print("Simulated 1800 s after warm-up, static memory delta ",growth," bytes")
	check(growth<1024*1024 and a.path.used==16384 and a.balls.size()==6,"bounded memory")
	var log: PackedVector4Array = a.path.snapshot()
	check(log[0].x<log[-1].x and log[-1].x>1800,"ring chronology")
	app.p.sample = 0
	app.start_round()
	a.tick(1)
	check(a.path.used==0,"recording disabled")

func run():
	seed(1414)
	app = App.instantiate()
	app.profile.location = temp
	root.add_child(app)
	await frames()
	await modes()
	await blind_tests()
	history_checks()
	await layout_and_graphics()
	long_run()
	DirAccess.remove_absolute(temp)
	print("Studio: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
