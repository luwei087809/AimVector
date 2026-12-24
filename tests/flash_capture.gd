extends "res://tests/capture.gd"

func run():
	output = "user://captures20/"
	DirAccess.make_dir_recursive_absolute(output)
	app = load("res://main.tscn").instantiate()
	app.profile.location = "user://shot20.cfg"
	root.add_child(app)
	app.set_process(false)
	app.p.mode = 7
	app.p.flash_audio = false
	app.go("setup")
	await snap("setup")
	app.go("flash_setup")
	await snap("options")
	app.p.flash_mode = 2
	app.start_round()
	var a = app.arena
	var lane = a.lane
	for k in 9:
		a.reset_view()
		var now := k*5.0
		lane.launch(now,a.camera,k,2 if k==3 else 1)
		a.elapsed = now+lane.travel*[0.62,0.66,0.63,0.965,0.87,0.80,0.86,0.87,0.45][k]
		lane.update(a.elapsed,a.camera)
		await snap("type"+str(k))
		a.elapsed = now+lane.fuse+0.17
		lane.update(a.elapsed,a.camera)
		if k in [0,6,7,8]:
			await snap("veil"+str(k))
		a.elapsed += 0.67
		lane.update(a.elapsed,a.camera)
	app.conclude()
	await snap("summary")
	app.activate("flash_results")
	await snap("stats")
	quit()
