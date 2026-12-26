extends "res://ui/skill_pages.gd"

func _ready():
	Input.use_accumulated_input = false
	layout()
	profile.read(area.x)
	if profile.recovered:
		notify_user("检测到异常配置，相关参数已恢复默认值")
	display_policy.apply(get_window(),p)
	arena = Arena.new()
	add_child(arena)
	arena.hide()
	resized.connect(layout)
	layout()

func layout():
	if not is_node_ready():
		return
	cancel_touches()
	var safe := Rect2(Vector2.ZERO,size)
	if OS.has_feature("android"):
		var physical := Rect2(DisplayServer.get_display_safe_area())
		physical.position -= Vector2(DisplayServer.window_get_position())
		var local := get_viewport().get_screen_transform().affine_inverse() * physical
		if local.intersects(safe):
			safe = safe.intersection(local)
	ui_scale = minf(safe.size.x/1280.0,safe.size.y/720.0)
	if ui_scale <= 0:
		ui_scale = 1
	area = Vector2(clampf(safe.size.x/ui_scale,1280,1610),720)
	offset = safe.get_center()-area*ui_scale/2.0
	view_center = (size/2.0-offset)/ui_scale
	if arena:
		update_exclusions()
	queue_redraw()

func _draw():
	zones.clear()
	if page not in ["run","paused","lab","skill_lab"]:
		draw_rect(Rect2(Vector2.ZERO,size),BG)
	draw_set_transform(offset,0,Vector2.ONE*ui_scale)
	match page:
		"home": home()
		"compare": comparison()
		"graphics": visual_settings()
		"intermission": next_pair()
		"ab_report": comparison_report()
		"playback": playback()
		"lab": lab()
		"hud_edit": editor_layout()
		"presets": preset_page()
		"drills": drills()
		"trend": trend()
		"setup": setup()
		"flash_setup": flash_setup()
		"flash_results": flash_results()
		"skill_lab": skill_lab()
		"packs": packs_page()
		"grid_setup": grid_settings()
		"measure": measurement()
		"settings": settings()
		"run": hud()
		"paused": pause_menu()
		"history": history()
		"result","detail": summary()
	if edit:
		keypad()
	if toast_time > 0:
		var r := Rect2(area.x/2-220,562,440,60)
		box(r,BG,10,BLUE)
		center(r,message,18)

var hud_clock := 0.0

func _process(delta):
	frame_ms = delta*1000
	if page=="playback":
		advance_replay(delta)
	if page=="skill_lab":
		advance_lab(delta)
	var active_panel: bool = page in ["run","lab"] and (p.debug or p.perf)
	if active_panel:
		monitor.frame(p.perf,Time.get_ticks_usec())
	if active_panel or (page=="settings" and tab==3):
		if display_policy.sample():
			queue_redraw()
	if page == "run" and not edit:
		if countdown>0:
			countdown = maxf(0,countdown-delta)
		elif arena.tick(delta):
			conclude()
	if swipes.active:
		swipes.update_time()
	if toast_time > 0:
		toast_time -= delta
		queue_redraw()
	hud_clock += delta
	if page=="run" and (arena.flash>0 or countdown>0 or hud_clock>=1.0/60.0):
		hud_clock = 0.0
		queue_redraw()
	if page in ["lab","skill_lab"] or swipes.active:
		queue_redraw()

func cancel_touches():
	finish_look(true)
	pointers.clear()
	swipes.finish(true)
	last_raw = Vector2.ZERO
	queue_redraw()

func go(next: String):
	if page=="skill_lab" and next!="skill_lab" and kite_focus:
		kite_leave()
	cancel_touches()
	edit = ""
	if next=="home" and ab.active:
		ab.active = false
		p = profile.p
		arena.p = p
	if page in ["lab","hud_edit"]:
		p = profile.p
		arena.p = p
	if arena.lane:
		arena.lane.shade.hide()
		if next=="paused":
			arena.lane.sfx.pause(true)
		elif next=="run" and page=="paused":
			arena.lane.sfx.pause(false)
		else:
			arena.lane.sfx.stop_all()
		arena.lane.sfx.muffle(0)
		if next in ["home","result","setup","flash_setup","packs"]:
			arena.stop_lane()
	page = next
	monitor.reset()
	if page in ["lab","hud_edit"]:
		p = profile.p.duplicate()
	if page=="compare":
		challenge_seconds = 60 if p.duration==60 else 30
	if page=="lab":
		arena.start_lab(p)
		trial.vertical = false
		free_turn = false
		reset_lab()
	if page == "run":
		arena.reset_clock()
		if arena.visible:
			arena.configure_visuals(p)
		display_policy.apply(get_window(),p,true)
		update_exclusions()
	zones.clear()
	if page=="skill_lab":
		enter_lab()
	arena.visible = page in ["run","paused","lab","skill_lab"]
	if next == "history":
		hist_page = 0
	if next == "measure":
		swipes.undo(true)
	queue_redraw()

func notify_user(value: String):
	message = value
	toast_time = 1.65
	queue_redraw()

func save():
	if page in ["run","paused"] or (page=="settings" and previous=="paused"):
		arena.flag_changes()
	display_policy.apply(get_window(),p)
	if profile.save() != OK:
		notify_user("无法写入本地配置，请检查剩余空间")

func update_exclusions():
	var region := fire_rect().grow(24)
	arena.fire_bounds = Rect2() if p.auto and p.mode!=7 else Rect2(offset + region.position*ui_scale,region.size*ui_scale)
	arena.debug_bounds = Rect2() if not p.debug else Rect2(offset + Vector2(area.x-474,79)*ui_scale,Vector2(475,395)*ui_scale)

func start_round():
	go("run")
	if ab.active:
		p = ab.config()
	if p.mode in [5,6]:
		p.auto = false
	update_exclusions()
	trace.reset()
	countdown = 3.0 if p.countdown else 0.0
	if not arena.start(p,ab.paired_seed() if ab.active else -1):
		ab.active = false
		p = profile.p
		go("setup")
		notify_user("靶区过密，请减少球数或扩大范围")

func conclude():
	row = arena.stats()
	if ab.active:
		ab.submit(row)
		p = profile.p
		arena.p = p
		go("intermission" if ab.active else "ab_report")
		return
	replay = arena.path.snapshot()
	new_best = false
	if (p.duration == 0 and arena.elapsed>0) or (p.duration>0 and arena.elapsed >= p.duration):
		new_best = profile.record(row)
		save()
	go("result")

func background():
	cancel_touches()
	if page == "run":
		go("paused")

func _notification(what):
	if not is_node_ready():
		return
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		background()
	if what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		display_policy.apply(get_window(),p,true)
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back()

func back():
	if edit:
		close_editor()
	elif page == "home":
		get_tree().quit()
	elif page == "run":
		go("paused")
	elif page == "paused":
		go("run")
	elif page=="playback":
		go("result")
	elif page=="graphics":
		go("settings")
	elif page == "settings":
		go(previous)
	elif page=="hud_edit":
		go("settings")
	elif page=="trend":
		go(trend_back)
	elif page=="flash_results":
		go(flash_back)
	elif page in ["skill_lab","packs"]:
		go("flash_setup")
	elif page in ["grid_setup","drills","presets","flash_setup"]:
		go("setup")
	elif page == "detail":
		go("history")
	else:
		go("home")

func action_at(pos: Vector2) -> String:
	for id in zones:
		if zones[id].has_point(pos):
			return id
	if not edit and not zones.is_empty():
		if page == "measure" and measure_rect.has_point(pos):
			return "measure"
		if page=="lab":
			return "look" if pos.y>=161 and pos.y<535 else "blocked"
		if page == "run" and countdown<=0:
			var r := fire_rect()
			if (p.mode==7 or not p.auto) and p.mode != 2 and r.get_center().distance_to(pos) <= r.size.x/2.0:
				return "fire"
			if (pos.x<=area.x*0.54 if p.left_handed else pos.x>=area.x*0.46):
				return "look"
	return "blocked"

func _input(event):
	if event.is_action_pressed("ui_cancel"):
		back()
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	get_viewport().set_input_as_handled()
	var id: int = event.index
	var pos: Vector2 = (event.position-offset)/ui_scale
	if event is InputEventScreenDrag:
		# screen_relative has no content scale. Never multiply by frame time.
		var raw: Vector2 = event.screen_relative
		if not raw.is_finite() or raw.length_squared()>1e12:
			if pointers.release(id)=="look":
				finish_look(true)
			elif swipes.active and "measure" not in pointers.owners.values():
				swipes.finish(true)
			return
		var owner: String = pointers.drag(id,pos,raw)
		if owner == "look" and page in ["run","lab"]:
			rotate_look(id,raw)
		elif owner=="scrub" and page=="playback":
			scrub(pos)
		elif owner=="drag_fire" and page=="hud_edit":
			move_fire(pos)
		elif owner=="size_slider":
			slide_size(pos)
		elif owner == "measure" and page == "measure":
			swipes.move(pos,raw)
		return
	queue_redraw()
	if event.pressed and not event.canceled:
		var prior: String = pointers.release(id)
		if prior=="look":
			finish_look(true)
		if prior == "measure":
			swipes.finish(true)
		var role: String = pointers.claim(id,action_at(pos),pos)
		if role=="look":
			if page=="lab" or p.debug:
				trace.begin(DisplayServer.window_get_size(),Vector2i(get_viewport().get_visible_rect().size))
				trace.axis = ("pitch" if trial.vertical else "yaw") if page=="lab" else "training"
				trace.goal = trial.goal if page=="lab" else 0.0
			if page=="lab":
				trial.begin(p)
		elif role=="scrub":
			scrub(pos)
		elif role=="drag_fire":
			grab = pos-fire_rect().position
		elif role=="size_slider":
			slide_size(pos)
		if role == "measure" and page == "measure":
			if not swipes.begin(pos):
				pointers.owners[id] = "blocked"
				notify_user("已完成六次，请应用或重新测量")
		elif role == "fire":
			arena.manual_fire(arena.event_time())
	else:
		var role: String = pointers.release(id)
		if role=="look":
			finish_look(event.canceled)
			return
		if role=="size_slider":
			save()
			return
		if role == "measure" and page == "measure":
			swipes.finish(event.canceled)
		elif not event.canceled and role in zones and zones[role].has_point(pos):
			activate(role)

func slide_size(pos: Vector2):
	if not zones.has("size_slider"):
		return
	var bar: Rect2 = zones.size_slider
	var t := clampf((pos.x-bar.position.x-15)/(bar.size.x-30),0,1)
	p.diameter = roundf(25+t*155)/10.0
	queue_redraw()

func open_editor(key: String):
	cancel_touches()
	edit = key
	typed = ""
	warning = ""
	zones.clear()

func close_editor():
	if page=="run":
		arena.reset_clock()
	cancel_touches()
	edit = ""
	zones.clear()

func change(key: String, value: float):
	var limits: Array = Profile.LIMITS[key]
	value = clampf(value,limits[0],limits[1])
	if key=="scale_pct":
		p.diameter = roundf(value)/10.0
	else:
		value = roundf(value) if key in ["grid_count","rounds","particles"] else value
		if not Profile.accepts(p,key,value):
			notify_user("参数组合超出安全范围")
			return
		p[key] = value
	if page=="lab":
		free_turn = false if key in ["goal","vertical_goal"] else free_turn
		trial.clear()
		trial.goal = 0.0 if free_turn else (p.vertical_goal if trial.vertical else p.goal)
		return
	if page=="hud_edit":
		return
	if page == "settings" and previous == "paused":
		arena.camera.fov = p.horizontal_fov
		arena.aim(Vector2.ZERO)
	save()

func activate(id: String):
	queue_redraw()
	if skill_action(id):
		return
	match id:
		"back","finish_graphics": back()
		"continue_last":
			if not profile.history.is_empty():
				var last: Dictionary = profile.history[0]
				var previous_settings: Dictionary = last.get("settings",{})
				var cfg := Profile.validated(previous_settings,last.get("rules",0)==3,last.get("rules",0)==4 and not previous_settings.has("flash_mode"))
				if cfg:
					p.merge(cfg,true)
					save()
				else:
					p.mode = last.mode
					p.duration = last.duration
					p.auto = last.auto
				start_round()
		"ab_begin":
			if p.ab_a==p.ab_b or not Profile.accepts(p,"sensitivity",p.ab_a) or not Profile.accepts(p,"sensitivity",p.ab_b):
				notify_user("请输入两组不同且安全的灵敏度")
				return
			var challenge := p.duplicate()
			challenge.duration = challenge_seconds
			ab.begin(challenge)
			start_round()
		"ab_next": start_round()
		"select_a","select_b":
			change("sensitivity",ab.settings.ab_a if id=="select_a" else ab.settings.ab_b)
			go("home")
			notify_user("已应用选定的灵敏度")
		"playback":
			if not replay.is_empty():
				seek(replay[0].x)
				playing = true
				go("playback")
		"play":
			if play_time>=replay[-1].x:
				seek(replay[0].x)
			playing = not playing
		"rewind":
			playing = false
			seek(replay[0].x)
		"hints":
			p.hints = not p.hints
			save()
		"home","measure","setup","compare","graphics","history","grid_setup","lab","hud_edit","drills","presets": go(id)
		"flash_setup": go("flash_setup")
		"flash_results":
			flash_back = page
			go("flash_results")
		"trend":
			trend_back = page
			trend_metric = 0
			go("trend")
		"countdown":
			p.countdown = not p.countdown
			save()
		"inspect": p.debug = not p.debug
		"monitor":
			p.perf = not p.perf
			monitor.reset()
		"csv","export","import": request_file(id)
		"neutral":
			cancel_touches()
			reset_lab()
		"adopt":
			if trial.recommended>0:
				change("vertical_percent" if trial.vertical else "sensitivity",trial.recommended)
		"keep","enter":
			cancel_touches()
			var old := profile.p.duplicate()
			profile.p.merge(p,true)
			if profile.save()!=OK:
				profile.p.merge(old,true)
				notify_user("保存失败")
				return
			if id=="enter":
				start_round()
			elif page=="hud_edit":
				back()
			else:
				notify_user("调校配置已保存")
		"default_hud":
			cancel_touches()
			for field in FIRE_KEYS:
				p[field] = Profile.DEFAULTS[field]
		"sizes":
			previous = page
			tab = 4
			go("settings")
		"settings","tune":
			previous = page
			tab = 2 if page=="paused" else 0
			go("settings")
		"pause": go("paused")
		"resume": go("run")
		"start","reset": start_round()
		"end": conclude()
		"again","undo":
			cancel_touches()
			swipes.undo(id=="again")
		"apply":
			if swipes.samples.size()==6:
				var rec := MathAim.recommend(swipes.samples,p.goal,p)
				if not Profile.accepts(p,"sensitivity",rec.value):
					notify_user("结果超出可用范围，请调整角度或重新测量")
					return
				change("sensitivity",rec.value)
				start_round()
		"close": close_editor()
		"ok":
			var limits: Array = Profile.LIMITS[edit]
			if not typed.is_valid_float() or typed.to_float()<limits[0] or typed.to_float()>limits[1]:
				warning = "请输入 %s 至 %s 之间的数值" % [num(limits[0]),num(limits[1])]
				return
			change(edit,typed.to_float())
			close_editor()
		"restore":
			var fields := [["sensitivity","vertical_percent","horizontal_fov","pitch_limit","horizontal_gain","vertical_gain"],
				["calibration"]+FIRE_KEYS,["radius","thickness","dot","color"],["fps","debug","perf","quality","aa","theme","effects","lights","particles","shadows","render_pct"],["diameter"],["sound"],["debug","perf","sample"]]
			var prior := p.duplicate()
			for key in fields[tab]:
				p[key] = Profile.DEFAULTS[key]
			if not Profile.safe_gain(p):
				p.merge(prior,true)
				notify_user("请先降低实验系数或灵敏度")
				return
			if previous=="paused":
				arena.camera.fov = p.horizontal_fov
			save()
			notify_user("已恢复本页默认值")
		"prev": hist_page -= 1
		"next": hist_page += 1
		_:
			if id.begins_with("key"):
				var k := id.substr(3)
				warning = ""
				if k=="删除":
					typed = typed.left(-1)
				elif typed.length()<14 and (k!="." or "." not in typed):
					typed += k
			elif id.begins_with("="):
				open_editor(id.substr(1))
			elif id[0] in ["+","-"]:
				var key := id.substr(1)
				var current: float = p.diameter*10 if key=="scale_pct" else p[key]
				change(key,current+Profile.LIMITS[key][2]*(1 if id[0]=="+" else -1))
			elif id.begins_with("row"):
				var list := profile.records.values() if hist_best else profile.history
				row = list[id.substr(3).to_int()]
				go("detail")
			else:
				var i := id.right(1).to_int()
				match id.left(-1):
					"axis","turn":
						cancel_touches()
						if id.begins_with("axis"):
							trial.vertical = i==1
							free_turn = false
						elif i==3:
							open_editor("vertical_goal" if trial.vertical else "goal")
							return
						else:
							free_turn = i==4
							if not free_turn:
								if trial.vertical:
									p.vertical_goal = [15.0,30.0,60.0][i]
								else:
									p.goal = [90.0,180.0,360.0][i]
						reset_lab()
						return
					"hand":
						cancel_touches()
						if p.left_handed!=(i==1):
							p.fire_x = 100-p.fire_x
							p.left_handed = i==1
						return
					"store":
						profile.slots[i] = p.duplicate()
						notify_user("预设已保存")
					"load":
						p.merge(profile.slots[i],true)
						notify_user("预设已载入")
					"metric":
						trend_metric = i
						return
					"speed":
						play_speed = [0.25,0.5,1.0,2.0][i]
						return
					"challenge":
						challenge_seconds = 30 if i==0 else 60
						return
					"shuffle": p.shuffle = i==1
					"blind": p.blind = i==1
					"sample": p.sample = i
					"theme": p.theme = i
					"aa": p.aa = i
					"lights": p.lights = i
					"effects": p.effects = i==1
					"shadow": p.shadows = i==1
					"motion": p.motion = i
					"perf": p.perf = i==1
					"tab": tab = i
					"hist":
						hist_best = i==1
						hist_page = 0
					"volley": p.flash_mode = i
					"device":
						p.flash_type = i
						p.flash_mode = 0
					"level": p.flash_level = i
					"dim": p.flash_dim = i==1
					"cue": p.flash_audio = i==1
					"mode": p.mode = i
					"time": p.duration = [30,60,0][i]
					"auto": p.auto = i==1
					"dot": p.dot = i==1
					"debug": p.debug = i==1
					"color": p.color = i
					"fps": p.fps = FPS[i]
					"quality": p.quality = i
					"diameter": p.diameter = DIAMETERS[i]
					"sound": p.sound = i==1
					"ball": p.ball_color = i
					"preset":
						if i==4:
							open_editor("scale_pct")
						else:
							p.diameter = PRESETS[i]
					"angle":
						if i==3:
							open_editor("goal")
						else:
							p.goal = [90.0,180.0,360.0][i]
				save()

func finish_look(cancelled: bool):
	trace.finish(cancelled)
	if page=="lab":
		trial.finish(p,cancelled)

func rotate_look(id: int, raw: Vector2):
	last_raw = raw
	if p.perf or p.debug:
		monitor.events += 1
	if page!="lab" and not p.debug:
		arena.aim(raw)
		return
	var before := trace.orientation(arena.camera)
	arena.aim(raw)
	trace.add(id,raw,before,trace.orientation(arena.camera),p)
	if page=="lab":
		trial.move(raw,trace.observed,trace.limited)

func move_fire(pos: Vector2):
	var local := pos-grab-Vector2(20,124)
	p.fire_x = clampf(100*local.x/(area.x-40-p.fire_size),0,100)
	p.fire_y = clampf(100*local.y/(565-p.fire_size),0,100)
	queue_redraw()

func request_file(kind: String):
	if transfer!="":
		return
	if kind=="csv" and trace.rows.is_empty():
		notify_user("没有记录，请先滑动测量")
		return
	cancel_touches()
	transfer = kind
	var mode := DisplayServer.FILE_DIALOG_MODE_OPEN_FILE if kind=="import" else DisplayServer.FILE_DIALOG_MODE_SAVE_FILE
	var name := "AimBridge.csv" if kind=="csv" else "AimBridge.json"
	var filter := "*.csv;CSV;text/csv" if kind=="csv" else "*.json;JSON;application/json"
	var error := DisplayServer.file_dialog_show("选择文件","","" if kind=="import" else name,false,mode,PackedStringArray([filter]),file_chosen)
	if error!=OK:
		notify_user("系统文件选择器不可用")
		transfer = ""

func file_chosen(ok: bool,paths: PackedStringArray,_filter: int):
	var kind := transfer
	transfer = ""
	if not ok or paths.is_empty() or kind=="":
		return
	if kind=="pack" or kind.begins_with("tune_"):
		skill_file(kind,paths[0])
		return
	var file := FileAccess.open(paths[0],FileAccess.READ if kind=="import" else FileAccess.WRITE)
	if not file:
		notify_user("无法打开文件，请检查文件权限")
		return
	if kind=="import":
		var old := p.duplicate()
		if file.get_length()>65536 or not profile.import_json(file.get_as_text()):
			notify_user("配置文件无效，原设置未改动")
		elif profile.save()!=OK:
			p.merge(old,true)
			notify_user("配置保存失败，已还原")
		else:
			display_policy.apply(get_window(),p)
			notify_user("配置已导入")
		return
	if kind=="csv":
		trace.write_csv(file)
	else:
		file.store_string(profile.export_json())
	file.flush()
	notify_user(("已导出前 12000 条记录" if kind=="csv" and trace.overflow else "文件已导出") if file.get_error()==OK else "写入失败")
