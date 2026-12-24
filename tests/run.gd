extends SceneTree

const Aim = preload("res://core/sensitivity.gd")
const Profile = preload("res://core/profile.gd")
const App = preload("res://main.tscn")
var checks := 0
var failures := 0
var app
var temp := "user://tests-%d.cfg" % Time.get_ticks_usec()

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",description)

func near(value: float, expected: float, description: String, tolerance := 0.00001):
	check(absf(value-expected) < tolerance, "%s   %.9f vs %.9f" % [description,value,expected])

func math_tests():
	var p := Profile.DEFAULTS.duplicate()
	for pair in [[80,3000],[100,2400],[120,2000]]:
		p.sensitivity = float(pair[0])
		near(Aim.horizontal(pair[1],p),360,"360 degrees at "+str(pair[0]))
	p.sensitivity = 80.0
	near(Aim.vertical(100,p),10.88,"vertical 80%")
	p.vertical_percent = 100.0
	near(Aim.vertical(100,p),13.6,"vertical 100%")
	for count in [1,2,10,30,60,90,120,144,165,3000]:
		var view := Aim.new()
		for i in count:
			view.rotate_view(Vector2(3000,-100)/count,p)
		near(view.yaw,0,"split horizontal "+str(count),0.00003)
		near(view.pitch,13.6,"split vertical "+str(count))
	var v := Aim.new()
	v.rotate_view(Vector2(100,-1000),p)
	near(v.yaw,12,"swipe right")
	near(v.pitch,89,"up clamp")
	v.rotate_view(Vector2(-200,2000),p)
	near(v.pitch,-89,"down clamp")
	near(v.yaw,-12,"swipe left")
	p.calibration = 1.5
	near(Aim.horizontal(100,p),18,"raw calibration")
	var rec := Aim.recommend([900,1000,1100,800,1000,5000],180,p)
	near(rec.distance,1000,"median")
	near(rec.spread,10,"relative median absolute deviation")
	near(rec.value,80,"inverse calibration")
	check(Aim.recommend([1],180,p).is_empty(),"requires six samples")
	near(Aim.vertical_fov(96,1),96,"square viewport")

func touch(id: int, pos: Vector2, down: bool, cancel := false):
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = app.offset+pos*app.ui_scale
	event.pressed = down
	event.canceled = cancel
	app._input(event)

func move(id: int, pos: Vector2, raw: Vector2):
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = app.offset+pos*app.ui_scale
	event.relative = raw/4.0
	event.screen_relative = raw
	app._input(event)

func frames():
	await process_frame
	await process_frame

func press(id: String):
	check(id in app.zones,"visible control "+id)
	if id in app.zones:
		var pos: Vector2 = app.zones[id].get_center()
		touch(33,pos,true)
		touch(33,pos,false)
	await frames()

func input_tests():
	await press("measure")
	check(app.page=="measure","open measurement")
	var start := Vector2(650,320)
	for i in 6:
		var dx := -1500 if i%2==0 else 1500
		touch(4,start,true)
		move(4,start+Vector2(dx/4.0,10),Vector2(dx,40))
		touch(4,start,false)
		check(app.swipes.samples.size()==i+1,"count swipe "+str(i+1))
		near(app.swipes.samples[-1],1500,"raw net displacement")
	await frames()
	await press("undo")
	check(app.swipes.samples.size()==5,"undo")
	touch(4,start,true)
	move(4,start,Vector2(0,160))
	touch(4,start,false)
	check(app.swipes.samples.size()==5 and app.swipes.reason!="","explain zero net")
	touch(4,start,true)
	move(4,start,Vector2(60,0))
	touch(4,start,false,true)
	check(not app.swipes.active and app.swipes.samples.size()==5,"swipe cancelled")
	touch(4,start,true)
	move(4,start,Vector2(2000,50))
	move(4,start,Vector2(-500,-50))
	touch(4,start,false)
	await frames()
	await press("apply")
	check(app.page=="run","apply to range")
	near(app.p.sensitivity,80,"applied median")
	var look := Vector2(950,320)
	var fire: Vector2 = app.fire_rect().get_center()
	touch(9,look,true)
	touch(2,fire,true)
	move(9,fire,Vector2(100,-100))
	move(2,look,Vector2(700,500))
	check(app.arena.shots==1 and app.pointers.owners.size()==2,"two finger fire/aim")
	near(app.arena.view.x,12,"raw drag, no scaling")
	near(app.arena.view.y,10.88,"up increases pitch")
	check((-app.arena.camera.basis.z).x>0 and (-app.arena.camera.basis.z).y>0,"camera sign")
	touch(9,fire,false,true)
	move(9,look,Vector2(200,100))
	touch(2,look,false)
	check(app.pointers.owners.is_empty(),"release and cancel clear both")
	near(app.arena.view.x,12,"cancelled drag ignored")
	var ui: Vector2 = app.zones.pause.get_center()
	touch(5,ui,true)
	move(5,look,Vector2(800,-500))
	touch(5,look,false)
	near(app.arena.view.x,12,"UI captures pointer")
	check(app.page=="run" and app.pointers.owners.is_empty(),"drag off UI")
	touch(4,look,true)
	touch(2,fire,true)
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(app.page=="paused" and app.pointers.owners.is_empty(),"background clears IDs")
	move(4,look,Vector2(200,0))
	near(app.arena.view.x,12,"late event ignored")
	await frames()
	await press("resume")
	await press("+sensitivity")
	near(app.p.sensitivity,81,"live tuning")
	await press("=sensitivity")
	for key in ["key9","key2","key.","key5","ok"]:
		await press(key)
	near(app.p.sensitivity,92.5,"keypad")
	app.go("measure")
	await frames()
	touch(1,start,true)
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not app.swipes.active and app.pointers.owners.is_empty(),"focus loss during swipe")

func range_tests():
	var a = app.arena
	app.p.mode = 0
	app.p.duration = 30
	app.start_round()
	for i in 36:
		a.aim(Vector2(i*35,30-i*3))
		for b in a.balls:
			b.visible = false
		for j in 3:
			a.spawn(j)
			var b = a.balls[j]
			check(a.camera.is_position_in_frustum(b.position),"visible in frustum")
			for k in j:
				check(b.position.angle_to(a.balls[k].position)>0.052,"separate spheres")
	a.start(app.p)
	a.tick(0.5)
	a.balls[0].position = Vector3(0,0,-9)
	check(a.target()==0,"centre ray")
	a.manual_fire()
	check(a.hits==1 and a.shots==1,"manual hit")
	near(a.stats().acquisition,0.5,"acquisition time")
	a.manual_fire()
	check(a.hits==1 and a.shots==2,"manual miss")
	near(a.stats().accuracy,50,"accuracy")
	check(a.tick(45),"timed round ends")
	near(a.elapsed,30,"time clipped")
	app.conclude()
	check(app.profile.history.size()==1,"history saved")
	app.p.mode = 1
	app.p.auto = true
	app.start_round()
	check(not a.balls[1].visible and not a.balls[2].visible,"one micro target")
	a.balls[0].position = Vector3(0,0,-9)
	a.tick(0.2)
	check(a.hits==1 and a.shots==1,"automatic internal hit")
	app.conclude()
	check(app.profile.history.size()==1,"partial round excluded")
	app.p.mode = 2
	app.p.duration = 0
	app.start_round()
	a.phase = -0.1
	a.camera.look_at(Vector3(0,0.55,-8.7))
	check(not a.tick(0.1),"untimed")
	a.camera.look_at(Vector3(10,0,0))
	a.tick(0.1)
	near(a.stats().tracking,50,"time weighted tracking")
	app.conclude()
	var manual: Dictionary = app.profile.history[-1].duplicate()
	manual.auto = true
	check(app.profile.record(manual),"separate automatic best")
	manual = manual.duplicate()
	manual.score = 0
	check(not app.profile.record(manual),"keep higher best")
	check(app.profile.save()==OK,"save to config")
	var restored := Profile.new()
	restored.location = temp
	restored.read()
	near(restored.p.sensitivity,92.5,"reload sensitivity")
	check(restored.records.size()==3 and restored.history.size()==4,"restore groups")

func extra_tests():
	await press("home")
	await press("settings")
	await press("tab1")
	await press("=calibration")
	await press("key0")
	await press("ok")
	check(app.edit=="calibration" and app.warning!="","reject zero calibration")
	await press("close")
	await press("+calibration")
	near(app.p.calibration,1.01,"calibration increment")
	await press("restore")
	near(app.p.calibration,1,"restore calibration")
	await press("tab3")
	for i in 6:
		await press("fps"+str(i))
		check(Engine.max_fps==[60,90,120,144,165,0][i],"frame cap")
	await press("debug1")
	await press("back")
	await press("measure")
	await press("angle3")
	await press("key4")
	await press("key5")
	await press("ok")
	near(app.p.goal,45,"custom goal")
	await press("setup")
	await press("mode0")
	await press("time0")
	await press("auto0")
	await press("start")
	check(app.p.mode==0 and app.p.duration==30 and not app.p.auto,"setup parameters")
	var cam = app.arena.camera
	var dimensions := root.get_visible_rect().size
	var edge: Vector3 = cam.project_ray_normal(Vector2(dimensions.x,dimensions.y*0.5))
	near(rad_to_deg(edge.angle_to(-cam.basis.z))*2,96,"actual camera FOV",0.05)
	for i in 25:
		app.arena.spawn(0)
		var point: Vector2 = cam.unproject_position(app.arena.balls[0].position)
		check(not app.arena.fire_bounds.has_point(point) and not app.arena.debug_bounds.has_point(point),"HUD clearance")
	await press("pause")
	await press("tune")
	await press("color2")
	await press("back")
	check(app.page=="paused" and app.p.color==2,"return to pause")
	await press("reset")
	await press("pause")
	await press("home")
	await press("history")
	await press("hist1")
	await press("row0")
	check(app.page=="detail","open personal best")
	await press("history")
	check(app.page=="history","return to history")

# Replay one second with identical raw displacement. Round the absolute trace
# before differencing to model a touchscreen with integer coordinate samples.
func replay_at(fps: int) -> Vector2:
	app.p.fps = fps
	app.p.quality = 0
	app.p.mode = 0
	app.p.auto = false
	app.p.sensitivity = 80.0
	app.p.vertical_percent = 80.0
	app.p.calibration = 1.0
	app.start_round()
	await frames()
	app.arena.elapsed = 0.0
	var point := Vector2(app.area.x*0.58,410)
	touch(12,point,true)
	check(app.pointers.owners.get(12)=="look","swipe routed to camera")
	var last := Vector2.ZERO
	for frame in fps:
		var now := (Vector2(1000,-100)*float(frame+1)/fps).round()
		move(12,point+now*0.4,now-last)
		app._process(1.0/fps)
		last = now
	touch(12,point+last*0.4,false)
	var camera_degrees: Vector3 = app.arena.camera.rotation_degrees
	var angles := Vector2(-camera_degrees.y,camera_degrees.x)
	near(angles.x,120,"camera yaw at %d" % fps,0.00005)
	near(angles.y,10.88,"camera pitch at %d" % fps,0.00005)
	near(app.arena.elapsed,1,"one second at %d" % fps)
	print("Replay ",fps," FPS, 3D scale %.2f, yaw %.6f, pitch %.6f" % [root.scaling_3d_scale,angles.x,angles.y])
	return angles

func high_refresh_tests():
	var original := await replay_at(60)
	check((await replay_at(120)) == original,"120 vs 60 exact camera pose")
	check((await replay_at(165)) == original,"165 vs 60 exact camera pose")
	near(root.scaling_3d_scale,0.7,"automatic 165 scale")
	var a = app.arena
	var screen := root.get_visible_rect().size
	for percent in [4,7,10,12]:
		app.p.diameter = percent
		app.start_round()
		for b in a.balls.slice(0,a.count):
			var d: float = -b.position.z
			var r: float = b.scale.x
			var view_diameter: float = screen.x*r/(tan(deg_to_rad(a.camera.fov*0.5))*sqrt(d*d-r*r))
			near(view_diameter/screen.y,0.01*percent,"projected sphere diameter",0.0001)
		var rows: Dictionary = a.stats()
		rows.diameter = 10 if percent!=10 else 4
		check(Profile.group(rows)!=Profile.group(a.stats()),"size-specific records")
	app.p.diameter = 10
	app.p.mode = 2
	app.start_round()
	near(a.balls[0].scale.x/(-a.balls[0].position.z),a.radius_ratio(),"tracking diameter")
	app.p.mode = 1
	app.start_round()
	check(a.balls[0].scale.x/a.balls[0].position.length() < a.radius_ratio(),"micro remains small")
	app.go("home")
	await frames()
	await press("settings")
	await press("tab4")
	await press("diameter3")
	check(app.p.diameter==12,"choose larger target")
	await press("restore")
	check(app.p.diameter==10,"restore reference size")
	await press("tab3")
	await press("quality2")
	near(root.scaling_3d_scale,0.65,"performance scale")
	await press("quality1")
	near(root.scaling_3d_scale,1.0,"native scale")

func run():
	math_tests()
	seed(3153)
	app = App.instantiate()
	app.profile.location = temp
	root.add_child(app)
	await frames()
	await input_tests()
	range_tests()
	await frames()
	await extra_tests()
	await high_refresh_tests()
	DirAccess.remove_absolute(temp)
	print("AimVector: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
