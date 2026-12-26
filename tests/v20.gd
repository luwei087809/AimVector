extends "res://tests/run.gd"

const R = preload("res://training/flash_rules.gd")
const Score = preload("res://training/flash_score.gd")

func geometry():
	var front := Vector3(0,0,-5)
	var identity := Basis.IDENTITY
	check(R.light_result(0,front,identity,96,2)==R.FULL,"full")
	check(R.light_result(0,front,Basis(Vector3.UP,PI/2),96,2)==R.PARTIAL,"edge")
	check(R.light_result(0,front,Basis(Vector3.UP,PI),96,2)==R.AVOID,"back")
	check(R.light_result(0,front*2.5,identity,96,2)==R.PARTIAL,"distance weakens")
	check(R.light_result(0,front*4,identity,96,2)==R.AVOID,"range")
	var offset := Vector3(2.6,0,-4)
	check(R.light_result(0,offset,identity,96,2)==R.FULL and R.light_result(0,offset,identity,50,2)==R.PARTIAL,"FOV")
	check(R.light_result(0,Vector3(0,2,-4),identity,96,2.5)==R.PARTIAL,"vertical FOV")
	for s in [-1.0,1.0]:
		var rear := Vector3(5*s,0,-8)
		check(R.blocked(rear) and not R.blocked(Vector3(5*s,0,-5)),"occluded")
		check(not R.blocked(Vector3(5*s,4,-8)) and not R.blocked(front),"clear")
		check(R.light_result(1,rear,identity,96,2)==R.AVOID,"behind wall")
		var contact := R.shard(R.BOUNCE,s)
		near(contact.x,2.65*s,"bounce x")
		check(contact.z>=-6.2 and contact.z<=-5.6,"inner face")
		var v0 := (contact-R.shard(R.BOUNCE-0.01,s))/0.01
		var v1 := (R.shard(R.BOUNCE+0.01,s)-contact)/0.01
		near(v1.x,-R.BOUNCE_LOSS*v0.x,"reflection",0.0001)
		near(v1.z,R.BOUNCE_LOSS*v0.z,"tangent",0.0001)
		check(R.blocked(R.position(R.RIFT,0.0,s,1,1)) and not R.blocked(R.position(R.RIFT,1.0,s,1,1)),"passes through wall")
	var high := R.timing(R.GRENADE,1,true)
	var low := R.timing(R.GRENADE,1,false)
	check(high.y>low.y,"lob delay")
	var a := R.position(R.GRENADE,0,1,2,high.x)
	var b := R.position(R.GRENADE,0.5,1,2,high.x)
	var c := R.position(R.GRENADE,1,1,2,high.x)
	near((a.y-2*b.y+c.y)/pow(high.x/2,2),-R.GRAVITY,"gravity")
	for k in 9:
		check(R.timing(k,0,false).y>R.timing(k,2,false).y,"difficulty")
		for route in 4:
			for t in [0,0.3,0.5,0.99,1]:
				check(R.position(k,t,1,route,1).is_finite(),"finite path")

func timing_and_stats():
	var stats := Score.new()
	stats.reset()
	stats.begin(1,0,Vector3.FORWARD)
	stats.observe(0.07,Vector3.FORWARD)
	stats.observe(0.18,Vector3.RIGHT)
	stats.resolve(0.6,R.AVOID)
	stats.observe(1.21,Vector3.FORWARD)
	stats.shot(1.25,false)
	stats.shot(1.42,true)
	stats.shot(1.58,true)
	stats.begin(2,2,Vector3.FORWARD)
	stats.resolve(3,R.PARTIAL)
	stats.observe(3.8,Vector3.FORWARD)
	stats.shot(4,true)
	check(stats.groups[2].errors==0 and stats.groups[2].posts==0,"no return measurement when stationary")
	var row := stats.snapshot()
	near(row.success,50,"success")
	near(row.reaction,180,"reaction")
	near(row.types[1].turn,90,"turn")
	near(row.error,0,"return")
	near(row.post,210,"first hit only")
	near(row.types[1].accuracy,200.0/3,"accuracy")
	check(row.types[2].post<0 and row.types[2].partial==1,"no invented return")
	var a = app.arena
	var lane = a.lane
	for fps in [60,90,120,144,165]:
		app.p.fps = fps
		app.start_round()
		lane.launch(0,a.camera,R.SHARD,0)
		var d: float = lane.fuse
		for i in ceili(d*fps)-1:
			a.tick(1.0/fps)
		check(lane.result==-1,"not early")
		a.tick(1.0/fps)
		check(lane.result==R.FULL and lane.bounce_count==1,"trigger and single contact")
		near(lane.score.resolved,d,"simulation deadline")
		a.tick(0.16)
		check(lane.shade.visible and lane.strength>0.85,"blind attack")
		near(lane.mask.get_shader_parameter("brightness"),0.2,"low cap")
		a.tick(2)
		check(not lane.shade.visible and lane.strength==0,"natural recovery")
		a.reset_view()
		a.aim(Vector2(1000,-100))
		near(a.view.x,120,"yaw")
		near(a.view.y,10.88,"pitch")

func interactions():
	var a = app.arena
	var f = a.lane
	for k in [R.RAY,R.EYE]:
		app.start_round()
		f.launch(0,a.camera,k,3)
		a.tick(f.travel*0.78)
		a.camera.look_at(f.source)
		a.manual_fire()
		check(f.score.total.destroyed==1 and f.result==R.AVOID and a.shots==0,"device vs target")
		a.tick(1.2)
		check(f.score.total.attempts==1 and not f.shade.visible,"no duplicate")
	app.start_round()
	f.launch(0,a.camera,R.RAY,3)
	a.tick(f.travel+0.02)
	check(f.locked and f.art.plasma.visible and not f.can_destroy(),"lock then fire")
	a.aim(Vector2(1500,0))
	a.tick(0.34)
	check(f.result==R.FULL,"post-lock turn too late")
	app.start_round()
	f.launch(0,a.camera,R.RAY,3)
	a.aim(Vector2(1500,0))
	a.tick(f.fuse+0.1)
	check(f.result==R.AVOID,"deny lock")
	app.start_round()
	f.launch(0,a.camera,R.EYE,3)
	a.tick(f.fuse+0.16)
	check(f.eye_live and f.effect==2 and f.shade.visible,"eye shrink")
	a.aim(Vector2(1250,0))
	a.tick(0.1)
	check(not f.shade.visible,"look away from live eye")
	a.camera.look_at(f.source)
	a.manual_fire()
	check(not f.eye_live and f.score.total.destroyed==1 and f.score.total.avoided==0,"late destruction")
	app.start_round()
	f.launch(0,a.camera,R.WAVE,0)
	a.aim(Vector2(1500,0))
	a.tick(f.fuse+0.18)
	check(f.effect==3 and a.sound.volume_db< -10,"wave reaches back, attenuates")
	a.tick(1.8)
	near(a.sound.volume_db,0,"restore hearing")
	app.start_round()
	f.launch(0,a.camera,R.WAVE,0)
	a.aim(Vector2(750,0))
	a.tick(f.fuse+0.1)
	check(f.result==(R.FULL if R.wave_hits(f.wave_offset,f.tuning.global.wave_half) else R.AVOID),"turning does not decide wave")
	app.p.flash_mode = 3
	app.start_round()
	for i in 3:
		a.tick(f.next-a.elapsed+0.01)
		a.tick(f.fuse)
		var want: float = app.p.flash_gap if i==2 else R.CHAIN_GAP
		if f.kind==R.EYE and f.eye_live:
			want = maxf(want,f.tuning.global.eye_life+R.CHAIN_GAP)
		near(f.next-f.score.resolved,want,"chain spacing")
	var nodes: int = f.art.get_child_count()
	for i in 180:
		f.launch(a.elapsed,a.camera,i%9,i%4)
		a.tick(0.2)
		a.tick(f.fuse)
	check(f.art.get_child_count()==nodes and f.art.forms.size()==9 and f.art.trail.size()==7,"pool stable")

func flow():
	await frames()
	await press("setup")
	await press("mode7")
	await press("flash_setup")
	await press("device6")
	await press("level2")
	await press("cue0")
	await press("+flash_gap")
	await press("volley2")
	await press("setup")
	await press("time2")
	await press("start")
	check(app.page=="run" and app.arena.count==2 and not app.p.auto,"dual targets")
	var a = app.arena
	for i in 100:
		a.spawn(i%2)
		var b = a.balls[0]
		var c = a.balls[1]
		check(not R.blocked(b.position) and b.position.distance_to(c.position)>b.scale.x+c.scale.x,"front targets separated")
	a.lane.launch(a.elapsed,a.camera,R.KITE,1)
	await press("pause")
	var when: float = a.elapsed
	app._process(10)
	near(a.elapsed,when,"paused clock")
	await press("resume")
	a.tick(2)
	a.camera.look_at(a.balls[0].position)
	a.manual_fire()
	check(a.hits==1,"range hit")
	app.conclude()
	await frames()
	await press("flash_results")
	check(app.page=="flash_results" and "back" in app.zones,"details")
	await press("back")
	check(app.page=="result","return from details")
	var profile := Profile.new()
	profile.location = temp
	profile.read()
	var r: Dictionary = profile.history[0]
	check(profile.p.flash_level==2 and profile.p.flash_gap==3.5 and r.flash_stats.types.has(0),"persist")
	var alt := r.duplicate(true)
	alt.settings.flash_level = 0
	check(Profile.group(alt)!=Profile.group(r),"difficulty group")
	var legacy := Profile.DEFAULTS.duplicate()
	for field in Profile.FLASH_FIELDS:
		legacy.erase(field)
	legacy.sensitivity = 92.0
	check(profile.import_json(JSON.stringify({"format":"AimBridge/4","settings":legacy})) and profile.p.sensitivity==92 and profile.p.flash_dim,"v4 migration")
	legacy.mode = 7
	check(not profile.import_json(JSON.stringify({"format":"AimBridge/5","settings":legacy})),"invalid current")
	app.p.flash_mode = 0
	app.p.flash_level = 1
	app.p.flash_type = 0
	app.p.sound = false
	app.p.flash_gap = 3.0

func run():
	seed(200)
	app = App.instantiate()
	app.profile.location = temp
	root.add_child(app)
	geometry()
	await flow()
	timing_and_stats()
	interactions()
	app.p.auto = true
	app.p.flash_mode = 0
	app.start_round()
	var a = app.arena
	a.camera.look_at(a.balls[0].position)
	a.tick(0.25)
	check(a.shots==0 and not a.stats().auto,"no automatic firing on defense")
	await frames()
	var fire: Vector2 = app.fire_rect().get_center()
	touch(4,fire,true)
	touch(4,fire,false)
	check(a.hits==1,"manual button remains active")
	app.p.mode = 3
	app.start_round()
	check(app.p.auto and a.stats().auto,"prior auto mode retained")
	check(not app.arena.lane.visible and not app.arena.lane.shade.visible and app.arena.sound.volume_db==0,"leave lane clean")
	DirAccess.remove_absolute(temp)
	print("Flash: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
