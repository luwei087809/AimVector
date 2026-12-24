extends "res://tests/run.gd"

func snapshot(label: String):
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://"+label+".png")

func exercise_grid():
	var a = app.arena
	var ok := true
	var shapes := [Vector2(1280,720),Vector2(1584,720),Vector2(1280,960)]
	for screen in shapes:
		for fov in [70.0,96.0,120.0]:
			for size_pct in [50,75,100,150]:
				var cfg: Dictionary = app.p.duplicate()
				cfg.horizontal_fov = fov
				cfg.diameter = size_pct/10.0
				var g = a.Grid.new()
				if not g.prepare(cfg,screen):
					print("Grid too dense ", screen, " ",fov," ",size_pct," ",g.dimensions)
					ok = false
					continue
				for i in 3:
					g.place(i,Vector3.FORWARD)
				for i in 25:
					var id := i%3
					var old: Vector3 = g.slots[g.taken[id]]
					var b: Vector3 = g.place(id,old.normalized())
					ok = ok and b.z<0 and b!=old and absf(b.x/-b.z)<=tan(deg_to_rad(25.0))+0.0001
					ok = ok and absf(b.y/-b.z)<=tan(deg_to_rad(15.0))+0.0001
					for j in 3:
						if id!=j:
							var c: Vector3 = g.slots[g.taken[j]]
							ok = ok and b.distance_to(c)>2*g.radius
							ok = ok and b.angle_to(c)>asin(g.radius/b.length())+asin(g.radius/c.length())
	check(ok,"36 aspect/FOV/size combinations, 900 replacements within bounds and separated")
	for count in range(1,7):
		app.p.grid_count = float(count)
		app.start_round()
		check(a.count==count and a.target()==-1,"count and initial crosshair clearance")
		var first: Vector3 = a.balls[0].position
		var other: Vector3 = a.balls[1].position
		a.aim(Vector2(1500,0))
		check(first==a.balls[0].position,"fixed when looking back")
		a.camera.look_at(first)
		a.tick(0.25)
		a.manual_fire()
		check(a.hits==1 and a.shots==1 and a.points()==100,"immediate hit and score")
		check(a.balls[0].position!=first and a.balls[1].position==other and a.target()==-1,"only hit ball moves")
		a.manual_fire()
		check(a.points()==75 and a.stats().accuracy==50,"miss and accuracy")
	for size_pct in [25,50,75,100,150,180]:
		app.p.diameter = size_pct/10.0
		app.p.grid_count = 3.0
		app.start_round()
		var ball = a.balls[0]
		var ray: Vector3 = ball.position.normalized()
		var tangent := ray.cross(Vector3.UP).normalized()
		var half := asin(ball.scale.x/ball.position.length())
		a.camera.look_at(ray.rotated(tangent,0.99*half))
		check(a.target()==0,"inside visible radius")
		a.camera.look_at(ray.rotated(tangent,1.01*half))
		check(a.target()!=0,"outside visible radius")
	app.p.auto = true
	app.p.duration = 30
	app.p.sound = true
	app.start_round()
	a.camera.look_at(a.balls[0].position)
	a.tick(0.25)
	check(a.hits==1 and a.points()==100 and a.target()==-1,"automatic grid hit")
	check(a.tick(30) and a.stats().elapsed==30,"duration cap")
	app.p.grid_x = 8.0
	app.p.grid_y = 6.0
	app.p.grid_count = 6.0
	app.start_round()
	check(app.page=="setup","reject impossible spacing")

func run():
	seed(122)
	app = App.instantiate()
	app.profile.location = temp
	root.add_child(app)
	await frames()
	await press("setup")
	await press("mode3")
	await snapshot("grid_setup")
	await press("grid_setup")
	await press("ball1")
	await press("sound0")
	await snapshot("grid_params")
	await press("sizes")
	for i in 4:
		await press("preset"+str(i))
		near(app.p.diameter,app.PRESETS[i],"preset")
	var bar: Rect2 = app.zones.size_slider
	touch(15,bar.get_center(),true)
	move(15,bar.end,Vector2(400,0))
	touch(15,bar.end,false)
	near(app.p.diameter,18,"slider")
	await press("preset4")
	for key in ["key1","key1","key5","ok"]:
		await press(key)
	near(app.p.diameter,11.5,"manual input")
	await snapshot("grid_size")
	await press("back")
	await press("setup")
	await press("time2")
	await press("start")
	await snapshot("grid_play")
	check(app.arena.count==3 and app.arena.mat.albedo_color==app.arena.COLORS[1],"default grid count and color")
	app.arena.tick(1.0)
	app.conclude()
	var restored := Profile.new()
	restored.location = temp
	restored.read()
	check(restored.p.diameter==11.5 and restored.history.size()==1,"configuration and history")
	var result: Dictionary = restored.history[0]
	for key in ["grid_count","grid_x","grid_y","duration","diameter","mode","ball_color"]:
		var other := result.duplicate()
		other[key] += 1
		check(Profile.group(result)!=Profile.group(other),"independent record "+key)
	await frames()
	await snapshot("grid_result")
	exercise_grid()
	app.arena.sound.stop()
	await create_timer(0.15).timeout
	DirAccess.remove_absolute(temp)
	print("Gridshot: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
