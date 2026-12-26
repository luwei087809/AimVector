extends "res://tests/run.gd"
# Exercises the same drawn touch targets as the Android UI; no device/FPS claim.
const R = preload("res://training/flash_rules.gd")

func event_time(key: String) -> float:
	for item in app.arena.lane.kite_log:
		if item.name==key:
			return item.time
	return -1.0

func hud_controls_fit() -> bool:
	var keys: Array = app.zones.keys()
	var safe := Rect2(Vector2.ZERO,app.area)
	for i in keys.size():
		var a: Rect2 = app.zones[keys[i]]
		if (not safe.encloses(a)) or a.size.y<44 or a.has_point(app.view_center):
			return false
		for j in range(i+1,keys.size()):
			if a.intersects(app.zones[keys[j]]):
				return false
	return true

func run():
	app = App.instantiate()
	app.profile.location = temp
	root.add_child(app)
	app.set_process(false) # drive preview time ourselves, without wall-clock test jitter
	await frames()
	await press("setup")
	await press("mode7")
	await press("flash_setup")
	await press("device0")
	var settings_before: Dictionary = app.profile.p.duplicate(true)
	var data_before := FileAccess.get_file_as_bytes(temp)
	var history_before: Array = app.profile.history.duplicate(true)
	var formal_before: float = app.arena.elapsed
	var speed_before: float = app.lab_speed
	await press("sk_kite")
	var lane = app.arena.lane
	check(app.page=="skill_lab" and app.kite_focus and lane.preview and lane.kind==R.KITE,"KITE-only page")
	check("sk_boom" in app.zones and "sk_pick1" not in app.zones,"single-skill, unobstructed page")
	await press("sk_klog")
	check(hud_controls_fit(),"safe-area HUD without overlapping targets or blocked crosshair")
	for i in R.KITE_PRESET_NAMES.size():
		await press("sk_kpresets")
		await press("sk_kpres%d"%i)
		check(lane.kite_preset==i and app.kite_preset==i and lane.preview,"named preset %d"%i)
	check(hud_controls_fit(),"random shuffle fits")
	var random_seed: int = lane.kite_preview_seed
	var random_fuse: float = lane.fuse
	await press("sk_replay")
	near(lane.fuse,random_fuse,"random take replays identically")
	await press("sk_kfresh")
	check(random_seed!=lane.kite_preview_seed,"explicit new random take")
	await press("sk_kpresets")
	await press("sk_kpres0")
	await press("sk_auto")
	check(not lane.preview_auto,"manual cast selected")
	await press("sk_speed")
	await press("sk_speed")
	near(app.lab_speed,0.25,"quarter speed")
	app.advance_lab(1.2)
	near(app.lab_time,0.3,"one preview second uses local speed")
	await press("sk_boom")
	near(event_time("detonate"),0.3,"manual trigger timestamp")
	check(hud_controls_fit(),"record/replay/re-record all fit on the toolbar")
	await press("sk_replay")
	check(app.kite_play_at>=0 and event_time("detonate")<0,"replay arms one take, clears old log")
	app.advance_lab(0.8)
	check(event_time("detonate")<0,"not triggered early")
	app.advance_lab(0.8)
	near(event_time("detonate"),0.3,"coarse replay update preserves exact trigger")
	app.advance_lab(20.0)
	app.queue_redraw()
	await frames()
	check(event_time("restored")>event_time("veil_on") and app.kite_rows.size()==lane.kite_log.size(),"all completed events rendered")
	await press("sk_kfresh")
	check(app.kite_take<0 and event_time("detonate")<0,"fresh manual take")
	await press("sk_pause")
	app.advance_lab(2)
	near(app.lab_time,0,"paused preview clock")
	await press("sk_step")
	near(app.lab_time,1.0/60.0,"single step even at 0.25x")
	await press("sk_view")
	check(app.lab_view==1,"side view")
	await press("sk_view")
	check(app.lab_view==2,"back view")
	await press("back")
	check(app.page=="flash_setup" and not app.kite_focus and not lane.preview and not lane.shade.visible,"exit clears preview")
	near(app.lab_speed,speed_before,"ordinary lab speed restored")
	near(app.arena.elapsed,formal_before,"formal elapsed untouched")
	check(app.profile.history==history_before and app.profile.p==settings_before and FileAccess.get_file_as_bytes(temp)==data_before,"no history or settings writes")
	await press("sk_lab")
	await press("sk_pick1")
	check("sk_kite" not in app.zones and "sk_klog" not in app.zones and lab_controls_present(),"other lab unchanged")
	await press("sk_pick0")
	await press("sk_kite")
	await press("sk_kparams")
	check(app.page=="skill_lab" and not app.kite_focus and app.lab_kind==R.KITE and lab_controls_present(),"return to parameter panel")
	await press("back")
	await press("sk_front")
	check(app.page=="run" and not lane.preview and lane.kite_round_preset==R.KITE_FRONT,"front-fast formal shortcut")
	app.arena.tick(1.2)
	check(lane.kind==R.KITE and lane.kite_preset==R.KITE_FRONT and not lane.detonate(app.arena.elapsed,app.arena.camera),"formal cast controlled only by enemy")
	app.go("flash_setup")
	check(lane.kite_round_preset==-1 and not lane.shade.visible,"formal shortcut not persisted")
	check(app.profile.p==settings_before and FileAccess.get_file_as_bytes(temp)==data_before,"shortcut leaves settings intact")
	DirAccess.remove_absolute(temp)
	print("KiteLab: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func lab_controls_present() -> bool:
	return "sk_tab0" in app.zones and "sk_pick8" in app.zones and "sk_markscale" in app.zones
