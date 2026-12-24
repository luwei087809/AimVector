extends SceneTree

var app
var output := "user://captures/"

func _initialize():
	run.call_deferred()

func snap(label: String):
	app.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	print(label," ",img.get_size()," ",img.save_png(output+label+".png"))

func run():
	DirAccess.make_dir_recursive_absolute(output)
	seed(1285)
	app = load("res://main.tscn").instantiate()
	app.profile.location = "user://capture.cfg"
	root.add_child(app)
	await snap("home")
	app.go("compare")
	await snap("compare")
	app.go("lab")
	await snap("lab")
	app.p.debug = true
	app.p.perf = true
	await snap("inspect")
	app.go("hud_edit")
	await snap("layout")
	app.go("presets")
	await snap("presets")
	app.go("setup")
	await snap("setup")
	app.go("measure")
	await snap("measure")
	for i in 7:
		app.go("settings")
		app.tab = i
		await snap("s"+str(i))
	app.go("graphics")
	app.p.quality = 3
	await snap("graphics")
	app.p.quality = 0
	for theme in [0,2,1]:
		app.p.theme = theme
		app.start_round()
		app.arena.start(app.p,488)
		await snap("scene"+str(theme))
	app.start_round()
	await snap("run")
	app.p.debug = true
	await snap("debug")
	app.go("paused")
	await snap("pause")
	app.conclude()
	await snap("result")
	# Generated fixture for rendering only. Never write synthetic scores to disk.
	for shots in [4,7,5,10,8,11]:
		var sample: Dictionary = app.row.duplicate()
		sample.shots = shots
		sample.accuracy = 300.0/shots
		app.profile.history.append(sample)
	app.go("trend")
	await snap("trend")
	app.ab.begin(app.p)
	for i in 6:
		var r := {"hits":21+i,"shots":31,"rate":(21+i)/60.0,"acquisition":1.0-i/44.0,"overshoots":6-i}
		app.ab.submit(r)
	app.go("ab_report")
	await snap("report")
	app.p.debug = false
	app.p.sound = false
	app.p.mode = 4
	app.start_round()
	await snap("world")
	app.p.mode = 6
	app.start_round()
	var a = app.arena
	for i in 5:
		var n: Vector3 = a.balls[0].position.normalized()
		var goal := Vector2(rad_to_deg(atan2(n.x,-n.z)),rad_to_deg(asin(n.y)))
		var drag: Vector2 = (goal-a.view)/Vector2(0.12,-0.1088)
		for j in 20:
			a.aim(drag/20.0)
			a.tick(0.033)
		a.manual_fire()
	app.conclude()
	await snap("flick")
	app.activate("playback")
	app.playing = false
	app.seek(app.replay[-1].x)
	await snap("replay")
	quit()
