extends "res://tests/run.gd"

var origin := Vector2(680,340)

func gesture(delta: Vector2, cancelled := false):
	touch(4,origin,true)
	move(4,origin+delta/5,delta)
	touch(4,origin,false,cancelled)

func config_tests():
	var old := ConfigFile.new()
	old.set_value("settings","sensitivity",100)
	old.set_value("settings","fire_x",14.0)
	old.set_value("settings","fps",165)
	old.set_value("settings","vertical_gain",999)
	old.set_value("settings","horizontal_gain",0.0015)
	old.set_value("settings","vertical_percent",73.5)
	old.set_value("stats","recent",[{"mode":3,"rules":2,"score":600}])
	old.save(temp)
	var model := Profile.new()
	model.location = temp
	model.read()
	check(model.p.sensitivity==100.0 and typeof(model.p.sensitivity)==TYPE_FLOAT,"v2 integer becomes float")
	check(model.recovered and model.p.vertical_gain==0.0017,"recover invalid config")
	check(model.p.fps==165 and model.history[0].score==600,"old preference and history")
	near(model.p.fire_x,14*(1280*0.47-156)/1124,"legacy left zone")
	model.save()
	var copy := Profile.new()
	copy.location = temp
	copy.read()
	check(copy.p==model.p,"no double migration")
	var encoded := model.export_json()
	copy.p.sensitivity = 10.0
	check(copy.import_json(encoded) and copy.p==model.p,"JSON typed roundtrip")
	for pair in [["sensitivity",1e12],["vertical_percent",false],["motion",1.5],["fps",123],["calibration",0],["grid_count",2.5],["fire_x",101],["sound",0],["mode",-1],["rogue",1]]:
		var doc: Dictionary = JSON.parse_string(encoded)
		doc.settings[pair[0]] = pair[1]
		check(not copy.import_json(JSON.stringify(doc)) and copy.p==model.p,"atomic rejection "+pair[0])
	for text in ["","[]","{bad","null","1","true",'{"format":"AimBridge/3","settings":{}}'," ".repeat(65537)]:
		check(not copy.import_json(text),"bad envelope")
	check(not Profile.accepts(model.p,"sensitivity",NAN) and not Profile.accepts(model.p,"sensitivity",INF),"finite checks")
	model.p.calibration = 4.0
	check(not Profile.accepts(model.p,"sensitivity",800),"unsafe combination")
	DirAccess.remove_absolute(temp)

func lab_tests():
	await press("lab")
	check(app.arena.compass.visible and app.arena.compass.get_child_count()==8,"eight world labels")
	check(app.arena.balls[0].visible and app.arena.visible,"lab ball")
	await press("inspect")
	await press("monitor")
	for i in 3:
		await press("turn"+str(i))
		var goal: float = [90.0,180.0,360.0][i]
		gesture(Vector2(-goal/0.12,0))
		near(app.trial.angle,-goal,"lab goal",0.0001)
		near(app.trial.recommended,80,"same sensitivity",0.0001)
	await press("turn1")
	gesture(Vector2(1250,0))
	near(app.trial.angle,150,"150 degree swipe",0.0001)
	near(app.trial.recommended,96,"recommend 96",0.0001)
	await frames()
	await press("adopt")
	near(app.p.sensitivity,96,"draft applied",0.0001)
	near(app.profile.p.sensitivity,80,"draft not persisted")
	await press("keep")
	near(app.profile.p.sensitivity,96,"explicit save",0.0001)
	app.change("sensitivity",80.0)
	await press("neutral")
	touch(4,origin,true)
	for i in 80:
		move(4,origin,Vector2(100,-1))
	touch(4,origin,false)
	near(app.trace.yaw,960.0,"unwrapped across revolutions",0.001)
	near(app.trace.pitch,8.704,"up sign",0.0001)
	near(app.trace.net_x,8000,"unscaled displacement")
	near(app.trace.yaw-app.trace.expected_yaw,0,"camera readback",0.001)
	var path := temp+".csv"
	app.transfer = "csv"
	app.file_chosen(true,PackedStringArray([path]),0)
	var csv := FileAccess.open(path,FileAccess.READ)
	var header := csv.get_csv_line()
	var first := csv.get_csv_line()
	check(first[header.find("axis")]=="yaw" and first[header.find("goal")].to_float()==180,"experiment context")
	check(header.size()==first.size() and first[3].to_float()==100 and first[4].to_float()==-1 and first[-1]=="up","csv metadata")
	csv.close()
	DirAccess.remove_absolute(path)
	await press("axis1")
	gesture(Vector2(0,-250))
	near(app.trial.angle,27.2,"pitch",0.0001)
	near(app.trial.recommended,30.0/(250*80*0.0017)*100,"vertical recommendation",0.001)
	gesture(Vector2(0,-800))
	check(app.trial.clipped and app.trial.recommended==0 and app.trace.pitch<app.trace.expected_pitch,"pitch limit")
	await press("neutral")
	gesture(Vector2.ZERO)
	check(app.trial.recommended==0 and app.trial.reason!="","zero ignored")
	gesture(Vector2(0,50),true)
	check(app.trace.rows[-1][-1]=="cancel" and app.trial.recommended==0,"cancel ignored")
	await press("turn4")
	gesture(Vector2(0,70))
	check(app.trial.goal==0 and app.trial.recommended==0,"free")
	await press("turn3")
	for k in ["key2","key5","ok"]:
		await press(k)
	near(app.trial.goal,25,"custom")
	await press("enter")
	check(not app.arena.compass.visible and app.page=="run","apply starts range")
	app.p.debug = true
	for fps in [60,90,120,144,165]:
		await replay_at(fps)
		near(app.trace.yaw,120,"observed FPS independence",0.001)
		near(app.trace.pitch,10.88,"pitch FPS independence",0.001)
		check(app.trace.rows.size()==fps,"raw events retained")
	app.go("home")
	await frames()

func hud_tests():
	await press("settings")
	await press("tab1")
	await press("hud_edit")
	await press("hand1")
	await press("-fire_opacity")
	await press("+fire_size")
	var start: Vector2 = app.fire_rect().get_center()
	var end := Vector2(1024,438)
	touch(7,start,true)
	move(7,end,Vector2(840,40))
	gesture(Vector2(-530,10))
	touch(7,end,false)
	check(app.fire_rect().get_center().distance_to(end)<0.01 and app.arena.shots==0,"drag isolated")
	await press("keep")
	var saved := Profile.new()
	saved.location = temp
	saved.read()
	check(saved.p.left_handed and saved.p.fire_opacity==65 and saved.p.fire_size==120 and saved.p.fire_x==app.p.fire_x,"HUD save")
	await press("hud_edit")
	await press("default_hud")
	await press("back")
	check(app.p.left_handed,"discard layout change")
	await press("back")
	await press("setup")
	await press("countdown")
	await press("presets")
	await press("store0")
	app.p.sensitivity = 300
	await press("load0")
	near(app.p.sensitivity,80,"preset")
	saved.read()
	check(saved.slots[0].sensitivity==80,"preset reload")
	app.transfer = "export"
	app.file_chosen(true,PackedStringArray([temp+".json"]),0)
	app.p.sensitivity = 200
	app.transfer = "import"
	app.file_chosen(true,PackedStringArray([temp+".json"]),0)
	near(app.p.sensitivity,80,"file import")
	DirAccess.remove_absolute(temp+".json")
	await press("back")
	await press("mode3")
	await press("start")
	touch(3,end,true)
	touch(3,end,false)
	check(app.arena.elapsed==0 and app.arena.shots==0 and app.countdown>0,"countdown blocks")
	app._process(3.0)
	touch(2,Vector2(120,380),true)
	touch(3,end,true)
	move(2,end,Vector2(100,-10))
	touch(2,end,false)
	touch(3,end,false)
	check(app.arena.shots==1 and app.arena.view.x==12,"left handed concurrent")
	app.p.countdown = false

func drills_tests():
	var a = app.arena
	app.p.sound = false
	app.p.duration = 0
	app.start_round()
	for i in 100:
		a.camera.look_at(a.balls[0].position)
		a.manual_fire()
		check(a.target()==-1 and a.hits==i+1,"rapid replacement")
	a.tick(3.0)
	app.conclude()
	await frames()
	await press("trend")
	await press("metric3")
	await press("back")
	check(app.page=="result","trend returns")
	await press("home")
	await press("setup")
	await press("mode2")
	await press("drills")
	await press("motion1")
	await press("+track_speed")
	await press("setup")
	await press("start")
	check(a.track_position(0).y==0 and a.track_position(1).y==0,"horizontal")
	var config: Dictionary = a.stats()
	app.p.motion = 2
	app.start_round()
	check(a.track_position(0).x==0 and a.track_position(1).x==0,"vertical")
	check(Profile.group(config)!=Profile.group(a.stats()),"separate paths")
	app.p.motion = 3
	app.start_round()
	check(a.track_position(1).distance_to(a.track_position(1.001))<0.05,"continuous random")
	app.p.motion = 1
	app.p.track_speed = 300.0
	app.p.diameter = 2.5
	app.start_round()
	a.phase = -0.15
	a.tick(0.1)
	check(not a.on_target and a.tracking>0 and a.tracking<0.1,"crossing between frames")
	app.p.mode = 1
	app.p.diameter = 10.0
	app.start_round()
	var ratio: float = a.balls[0].scale.x/a.balls[0].position.length()
	var baseline: Dictionary = a.stats()
	app.p.micro_scale = 25.0
	app.p.micro_space = 200.0
	app.start_round()
	near(a.balls[0].scale.x/a.balls[0].position.length(),ratio/4,"micro radius")
	check(Profile.group(baseline)!=Profile.group(a.stats()),"separate micro settings")
	var screen: Vector2 = app.get_viewport().get_visible_rect().size
	var offset: float = a.camera.unproject_position(a.balls[0].position).distance_to(screen*0.5)
	check(offset>=screen.y*0.089,"micro spacing")
	var stats = app.monitor
	stats.reset()
	var t: int = stats.since
	stats.frame(true,t)
	for i in 100:
		t += 30000 if i==0 else 10000
		stats.frame(true,t)
	stats.summarize()
	near(stats.low,1000.0/30,"low fps")
	near(stats.average,100000.0/1020,"average")
	app.p.perf = false
	app.p.debug = false
	stats.reset()
	app._process(0.02)
	check(stats.samples.is_empty() and stats.last==0,"inactive panel")

func run():
	seed(130)
	config_tests()
	app = App.instantiate()
	app.profile.location = temp
	root.add_child(app)
	await frames()
	await lab_tests()
	await hud_tests()
	await drills_tests()
	DirAccess.remove_absolute(temp)
	print("Workshop: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
