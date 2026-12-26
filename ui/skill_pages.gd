extends "res://ui/flash_pages.gd"
# Skill lab and resource pack manager. The lab runs on its own clock.

var lab_kind := 0
var lab_route := 0
var lab_time := 0.0
var lab_speed := 1.0
var lab_paused := false
var lab_view := 0
var lab_tab := 0
var lab_page := 0
var pack_page := 0

# This panel borrows the existing laboratory, not the formal round clock or profile.
var kite_focus := false
var kite_log_open := false
var kite_presets_open := false
var kite_preset := 0
var kite_variation := RandomNumberGenerator.new()
var kite_prior := {}
var kite_take := -1.0       # a manual trigger recorded in preview seconds
var kite_play_at := -1.0    # only armed for an explicit replay of that take
var kite_rows: Array[String] = []
var kite_log_trigger := -1.0
const KITE_LABELS := {"cast":"施放", "fly":"飞行", "detonate":"开始引爆", "rays":"放射光线",
	"charge":"预警声", "feathers":"羽片扩散", "core":"粉白核心", "veil_on":"进入致盲",
	"burst":"爆炸声", "recovery":"恢复", "restored":"恢复完成"}
const VIEWS := ["正对","侧身","背身"]
const PERCEPTION := ["视听综合","纯视觉","纯听觉"]
const TuningData = preload("res://core/tuning.gd")

func lab_lane():
	return arena.lane

func enter_lab():
	arena.start_lab(p)
	arena.compass.hide()
	for b in arena.balls:
		b.visible = false
	if not arena.lane:
		arena.lane = Arena.FlashLane.new()
		arena.add_child(arena.lane)
	else:
		arena.lane.reload()
	replay_skill()

func replay_skill():
	var lane = lab_lane()
	lab_time = 0.0
	kite_rows.clear()
	kite_log_trigger = -1.0
	kite_play_at = -1.0
	lane.preview_start(p,lab_kind,kite_preset if lab_kind==Flash.KITE else lab_route)
	if lab_kind==Flash.KITE:
		lane.kite_lab_set_rate(lab_speed)
		lane.sfx.pause(lab_paused)
	aim_lab()
	lane.update(0,arena.camera)

func aim_lab():
	arena.camera.rotation = Vector3(0,[0.0,PI/2,PI][lab_view],0)

func advance_lab(delta: float):
	var lane = lab_lane()
	if not lane or not lane.preview:
		return
	if not lab_paused:
		lab_time += delta*lab_speed
	if kite_focus and kite_play_at>=0.0 and lab_time+0.000001>=kite_play_at:
		# A slow or dropped frame must not move the recorded trigger to its end.
		var t := kite_play_at
		kite_play_at = -1.0
		lane.update(t,arena.camera)
		lane.detonate(t,arena.camera)
	lane.update(lab_time,arena.camera)

func skill_lab():
	var lane = lab_lane()
	if kite_focus and lab_kind==Flash.KITE:
		kite_preview(lane)
		return
	title("技能实验室","KITE / 录屏参考；判定仍用训练规则" if lab_kind==Flash.KITE else "默认数值均为估算，未对照手游实测")
	for i in 9:
		var w := (area.x-80)/9.0
		btn("sk_pick%d"%i,Rect2(40+i*w,116,w-8,46),Flash.NAMES[i],false,i==lab_kind,17)
	box(Rect2(24,172,500,424),Color(0.07,0.09,0.13,0.9))
	btn("sk_tab0",Rect2(36,182,150,42),"技能参数",false,lab_tab==0,17)
	btn("sk_tab1",Rect2(194,182,150,42),"全局参数",false,lab_tab==1,17)
	btn("sk_page",Rect2(352,182,160,42),"下一页",false,false,17)
	var limits: Dictionary = TuningData.SKILL if lab_tab==0 else TuningData.GLOBAL
	var keys := limits.keys()
	lab_page = posmod(lab_page,ceili(keys.size()/6.0))
	for row_id in 6:
		var i := lab_page*6+row_id
		if i>=keys.size():
			break
		var key: String = keys[i]
		var y := 232+row_id*60
		var v: float = lane.tuning.value(lab_kind,key) if lab_tab==0 else lane.tuning.global[key]
		var shown := str(snappedf(v,0.001))
		if key=="perception":
			shown = PERCEPTION[int(v)]
		elif key=="occlusion":
			shown = "开" if v>0.5 else "关"
		txt(38,y+32,limits[key][3],16,FG,false,170)
		btn("sk_dec"+key,Rect2(212,y+4,48,46),"−")
		center(Rect2(262,y+4,110,46),shown,16)
		btn("sk_inc"+key,Rect2(374,y+4,48,46),"+")
		var mark: String = str(lab_kind)+"."+key if lab_tab==0 else key
		btn("sk_mark"+key,Rect2(430,y+4,82,46),TuningData.STATUS[lane.tuning.status.get(mark,0)],false,false,15)
	var x := area.x-292
	box(Rect2(x-12,172,280,424),Color(0.07,0.09,0.13,0.9))
	var names := [["sk_replay","重新播放"],["sk_pause","继续" if lab_paused else "暂停"],["sk_step","单帧 +1/60 秒"],
		["sk_speed","速度 %sx"%str(lab_speed)],["sk_auto","自动引爆" if lane.preview_auto else "手动引爆模式"],["sk_boom","立即引爆"],
		["sk_view","视角："+VIEWS[lab_view]],["sk_route",Flash.KITE_PRESET_NAMES[kite_preset] if lab_kind==Flash.KITE else "路线 %d"%(lab_route+1)],["sk_res","资源："+lane.packs.active.get(lane.packs.IDS[lab_kind],"默认")]]
	for i in names.size():
		btn(names[i][0],Rect2(x,182+i*45,256,40),names[i][1],false,false,16)
	txt(36,628,"时间 %.3f 秒  /  引爆点 %.3f 秒  /  %s"%[lab_time,lane.fuse,lane.sfx.describe_latency()],16,DIM)
	for i in 4:
		btn(["sk_export","sk_import","sk_reset","sk_resetall"][i],Rect2(36+i*190,648,180,52),["导出参数","导入参数","本技能默认","全部默认"][i],false,false,17)

	if lab_kind==Flash.KITE:
		btn("sk_kite",Rect2(796,648,230,52),"KITE 独立预览",false,false,17)

func kite_enter(lane):
	kite_prior = {"kind":lab_kind,"speed":lab_speed,"paused":lab_paused,"view":lab_view,"auto":lane.preview_auto}
	kite_focus = true
	kite_presets_open = false
	kite_log_open = false
	kite_take = -1.0
	lab_kind = Flash.KITE
	lab_speed = 1.0
	lab_paused = false
	lab_view = 0
	lane.preview_auto = true
	if page=="skill_lab":
		replay_skill()
	else:
		call("go","skill_lab")

func kite_leave():
	if not kite_focus:
		return
	kite_focus = false
	kite_play_at = -1.0
	kite_take = -1.0
	lab_kind = int(kite_prior.kind)
	lab_speed = float(kite_prior.speed)
	lab_paused = bool(kite_prior.paused)
	lab_view = int(kite_prior.view)
	lab_lane().preview_auto = bool(kite_prior.auto)
	kite_prior.clear()

func kite_preview(lane):
	# Edge controls leave the flight path and the burst's projected UV unobstructed.
	var panel := Color("111722ec")
	box(Rect2(16,14,area.x-32,69),panel)
	btn("back",Rect2(26,24,82,49),"返回",false,false,17)
	txt(128,49,"风翎  /  KITE",26,FG,true)
	txt(358,50,"技能实验室  ·  独立预览",18,DIM)
	btn("sk_klog",Rect2(area.x-316,24,154,49),"收起日志" if kite_log_open else "事件时间日志",false,kite_log_open,17)
	btn("sk_kparams",Rect2(area.x-151,24,125,49),"参数面板",false,false,17)
	cross(view_center,p)
	if kite_log_open:
		var log_size: int = lane.kite_log.size()
		# A cast records a bounded timeline. Cache its labels; don't rebuild them at 165 Hz.
		while kite_rows.size()<log_size:
			var e: Dictionary = lane.kite_log[kite_rows.size()]
			if e.name=="detonate":
				kite_log_trigger = float(e.time)
			var dt := "—" if kite_log_trigger<0 else "+%d"%roundi((float(e.time)-kite_log_trigger)*1000)
			kite_rows.append("%5d    /    %s    /    %s"%[roundi(float(e.time)*1000),dt,KITE_LABELS.get(e.name,e.name)])
		box(Rect2(20,94,300,74+kite_rows.size()*26),panel)
		txt(36,117,"事件日志  /  模拟时间（ms）",17,BLUE,true)
		txt(36,143,"自施放    /    自引爆    /    事件",15,DIM)
		for i in kite_rows.size():
			txt(36,172+i*26,kite_rows[i],16,FG)
	box(Rect2(16,566,area.x-32,140),panel)
	var clock_text := "%d ms"%roundi(lab_time*1000)
	var gate: String = "模拟敌人" if lane.preview_auto else ("重播记录" if kite_play_at>=0 else "手动引爆")
	txt(32,593,"%s  /  %s  /  %s"%[clock_text,gate,lane.status],17,FG,false,area.x-550)
	txt(area.x-490,593,lane.sfx.describe_latency(),15,DIM,false,456,2)
	var labels := [
		["sk_kpresets","预设 · "+str(Flash.KITE_PRESET_NAMES[kite_preset]),1.70],
		["sk_auto","改为手动" if lane.preview_auto else "改为自动",1.04],
		["sk_view","视角 · "+VIEWS[lab_view],1.05],["sk_speed","速度 %s×"%lab_speed,0.94],
		["sk_pause","继续" if lab_paused else "暂停",0.68],["sk_step","+ 1 帧",0.77],
		["sk_boom","立即引爆",0.99],["sk_replay","重新播放",1.0]]
	if (not lane.preview_auto and kite_take>=0) or kite_preset==Flash.KITE_RANDOM:
		labels.append(["sk_kfresh","换一组" if kite_preset==Flash.KITE_RANDOM else "重新录制",1.0])
	var total := 0.0
	for item in labels:
		total += float(item[2])
	var unit := (area.x-64.0-(labels.size()-1)*7)/total
	var left := 32.0
	for item in labels:
		var w := unit*float(item[2])
		btn(item[0],Rect2(left,620,w,60),item[1],item[0]=="sk_boom" and not lane.preview_auto,false,17)
		left += w+7
	if kite_presets_open:
		var step := (area.x-64.0)/4
		box(Rect2(16,420,area.x-32,137),panel)
		for i in Flash.KITE_PRESET_NAMES.size():
			var pos := Vector2(32+(i%4)*step,432+floori(i/4.0)*59)
			btn("sk_kpres%d"%i,Rect2(pos,Vector2(step-8,52)),Flash.KITE_PRESET_NAMES[i],false,i==kite_preset,17)

func packs_page():
	var lib = lab_lane().packs
	title("资源包","只读取数据与媒体文件，不执行脚本")
	btn("sk_install",Rect2(40,126,250,58),"安装 ZIP 资源包",true)
	btn("sk_default",Rect2(304,126,230,58),"恢复默认资源")
	btn("sk_more",Rect2(548,126,170,58),"下一页")
	var ids: Array = lib.installed.keys()
	ids.sort()
	pack_page = posmod(pack_page,maxi(1,ceili(ids.size()/4.0)))
	if ids.is_empty():
		txt(48,250,"尚未安装资源包，当前使用内置原创占位资源。",19,DIM)
	for n in 4:
		var i := pack_page*4+n
		if i>=ids.size():
			break
		var m: Dictionary = lib.installed[ids[i]]
		var y := 204+n*96
		box(Rect2(40,y,area.x-80,86),CARD)
		txt(60,y+34,"%s  v%s"%[m.name,m.version],20,FG,true,area.x-520)
		txt(60,y+66,"作者 %s  /  来源 %s  /  %s"%[m.author,m.source,m.license],15,DIM,false,area.x-520)
		btn("sk_use%d"%i,Rect2(area.x-390,y+15,170,56),"整包启用")
		btn("sk_del%d"%i,Rect2(area.x-206,y+15,150,56),"删除")
	var used := []
	for k in 9:
		used.append(Flash.NAMES[k]+"："+lib.active.get(lib.IDS[k],"默认"))
	txt(48,626,"   ".join(used.slice(0,5)),15,DIM,false,area.x-90)
	txt(48,658,"   ".join(used.slice(5)),15,DIM,false,area.x-90)
	txt(48,696,"单独替换某个技能：进入技能实验室，选中技能后点“资源”。",15,DIM)

func skill_action(id: String) -> bool:
	if not id.begins_with("sk_"):
		return false
	var a := id.substr(3)
	queue_redraw()
	if a=="front":
		if page=="flash_setup" and p.mode==7 and p.flash_mode==0 and p.flash_type==Flash.KITE and not ab.active:
			call("start_round")
			if page=="run" and arena.lane:
				arena.lane.kite_round_preset = Flash.KITE_FRONT
		return true
	if a=="kite":
		if not kite_focus and page in ["flash_setup","skill_lab"]:
			if not arena.lane:
				arena.lane = Arena.FlashLane.new()
				arena.add_child(arena.lane)
			kite_enter(arena.lane)
		return true
	if a=="lab" or a=="packs":
		if not arena.lane:
			arena.lane = Arena.FlashLane.new()
			arena.add_child(arena.lane)
		else:
			arena.lane.reload()
		call("go","skill_lab" if a=="lab" else "packs")
		return true
	var lane = lab_lane()
	if a=="kparams" and kite_focus:
		kite_leave()
		lab_kind = Flash.KITE
		replay_skill()
	elif a=="klog" and kite_focus:
		kite_log_open = not kite_log_open
	elif a=="kpresets" and kite_focus:
		kite_presets_open = not kite_presets_open
	elif a.begins_with("kpres") and kite_focus:
		var suffix := a.substr(5)
		if suffix.is_valid_int() and int(suffix) in range(Flash.KITE_PRESET_NAMES.size()):
			kite_preset = int(suffix)
			if kite_preset==Flash.KITE_RANDOM:
				lane.kite_preview_seed = kite_variation.randi()
			kite_presets_open = false
			kite_take = -1
			replay_skill()
	elif a=="kfresh" and kite_focus:
		if kite_preset==Flash.KITE_RANDOM:
			lane.kite_preview_seed = kite_variation.randi()
		kite_take = -1
		replay_skill()
	elif a=="install":
		pick_file("pack")
	elif a=="default":
		lane.packs.restore()
		lane.refresh()
	elif a=="more":
		pack_page += 1
	elif a.begins_with("use") or a.begins_with("del"):
		var ids: Array = lane.packs.installed.keys()
		ids.sort()
		var i := a.substr(3).to_int()
		if i<ids.size():
			if a.begins_with("use"):
				lane.packs.use_all(ids[i])
			else:
				lane.packs.remove(ids[i])
			lane.refresh()
	elif a.begins_with("pick"):
		lab_kind = a.substr(4).to_int()
		replay_skill()
	elif a.begins_with("tab"):
		lab_tab = a.substr(3).to_int()
		lab_page = 0
	elif a=="page":
		lab_page += 1
	elif a.begins_with("dec") or a.begins_with("inc"):
		var key := a.substr(3)
		var sign_id := -1.0 if a.begins_with("dec") else 1.0
		if lab_tab==0:
			lane.tuning.set_skill(lab_kind,key,snappedf(lane.tuning.value(lab_kind,key)+sign_id*TuningData.SKILL[key][2],0.001))
		else:
			lane.tuning.set_global(key,snappedf(lane.tuning.global[key]+sign_id*TuningData.GLOBAL[key][2],0.001))
		lane.tuning.apply()
		lane.tuning.save()
		replay_skill()
	elif a.begins_with("mark"):
		var mark := a.substr(4) if lab_tab==1 else str(lab_kind)+"."+a.substr(4)
		lane.tuning.status[mark] = (int(lane.tuning.status.get(mark,0))+1)%3
		lane.tuning.save()
	elif a=="replay":
		replay_skill()
		if kite_focus and not lane.preview_auto:
			kite_play_at = kite_take
	elif a=="pause":
		lab_paused = not lab_paused
		lane.sfx.pause(lab_paused)
	elif a=="step":
		lab_paused = true
		lane.sfx.pause(true)
		lab_time += 1.0/60
		if kite_focus:
			advance_lab(0.0)
			lane.sfx.pause(true)
	elif a=="speed":
		lab_speed = {1.0:0.5,0.5:0.25,0.25:1.0}[lab_speed]
		if lab_kind==Flash.KITE:
			lane.kite_lab_set_rate(lab_speed)
	elif a=="auto":
		lane.preview_auto = not lane.preview_auto
		kite_take = -1
		replay_skill()
	elif a=="boom":
		if lane.detonate(lab_time,arena.camera) and kite_focus and not lane.preview_auto:
			kite_take = lab_time
			kite_play_at = -1.0
		if lab_kind==Flash.KITE and lab_paused:
			lane.sfx.pause(true)
	elif a=="view":
		lab_view = (lab_view+1)%3
		aim_lab()
	elif a=="route":
		if lab_kind==Flash.KITE:
			kite_preset = (kite_preset+1)%Flash.KITE_PRESET_NAMES.size()
			if kite_preset==Flash.KITE_RANDOM:
				lane.kite_preview_seed = kite_variation.randi()
		else:
			lab_route = (lab_route+1)%4
		replay_skill()
	elif a=="res":
		lane.packs.cycle(lab_kind)
		lane.refresh()
		replay_skill()
	elif a=="reset" or a=="resetall":
		lane.tuning.reset(lab_kind if a=="reset" else -1)
		lane.tuning.save()
		lane.refresh()
		replay_skill()
	elif a=="export" or a=="import":
		pick_file("tune_"+a)
	return true

func pick_file(kind: String):
	if transfer!="":
		return
	transfer = kind
	var saving := kind=="tune_export"
	var filter := "*.zip;ZIP;application/zip" if kind=="pack" else "*.json;JSON;application/json"
	var mode := DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if saving else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
	var error := DisplayServer.file_dialog_show("选择文件","","AimBridge-tuning.json" if saving else "",false,mode,PackedStringArray([filter]),Callable(self,"file_chosen"))
	if error!=OK:
		transfer = ""
		call("notify_user","系统文件选择器不可用")

func skill_file(kind: String, path: String):
	var lane = lab_lane()
	if not lane:
		return
	if kind=="tune_export":
		var out := FileAccess.open(path,FileAccess.WRITE)
		if out:
			out.store_string(lane.tuning.export_json())
		call("notify_user","参数已导出" if out and out.get_error()==OK else "写入失败")
		return
	var file := FileAccess.open(path,FileAccess.READ)
	if not file:
		call("notify_user","无法打开文件")
		return
	if kind=="tune_import":
		if file.get_length()>65536 or not lane.tuning.import_json(file.get_as_text()):
			call("notify_user","参数文件无效，原设置未改动")
		else:
			lane.tuning.save()
			lane.refresh()
			call("notify_user","参数已导入")
		return
	# Android hands back a content URI, so copy it locally before parsing.
	if file.get_length()>lane.packs.MAX_ZIP:
		call("notify_user","资源包超过 48 MB")
		return
	var copy := FileAccess.open("user://import.zip",FileAccess.WRITE)
	if not copy or not copy.store_buffer(file.get_buffer(file.get_length())):
		call("notify_user","写入失败，请检查剩余空间")
		return
	copy.close()
	var ok: bool = lane.packs.install("user://import.zip")
	DirAccess.remove_absolute("user://import.zip")
	lane.refresh()
	call("notify_user","资源包已安装" if ok else lane.packs.error)
	queue_redraw()
