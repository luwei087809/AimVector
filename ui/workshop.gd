extends "res://ui/screens.gd"

const FIRE_KEYS := ["left_handed","fire_size","fire_opacity","fire_x","fire_y"]
var free_turn := false
var trend_metric := 0
var trend_back := "detail"
var grab := Vector2.ZERO
var transfer := ""

func reset_lab():
	trial.clear()
	trial.goal = 0.0 if free_turn else (p.vertical_goal if trial.vertical else p.goal)
	arena.reset_view()
	trace.reset()
	monitor.reset()

func lab():
	var x := area.x-24
	btn("back",Rect2(24,18,87,52),"返回")
	choice("axis",["水平","垂直"],int(trial.vertical),123,18,196,52)
	var angles := [15.0,30.0,60.0] if trial.vertical else [90.0,180.0,360.0]
	var selected := angles.find(trial.goal)
	var names := ["15°","30°","60°"] if trial.vertical else ["90°","180°","360°"]
	names.append_array(["自定义","自由"])
	choice("turn",names,4 if free_turn else (3 if selected<0 else selected),337,18,x-655,52)
	btn("inspect",Rect2(x-302,18,95,52),"输入",false,p.debug)
	btn("monitor",Rect2(x-199,18,95,52),"性能",false,p.perf)
	btn("csv",Rect2(x-96,18,96,52),"导出")
	var w := (area.x-48)/5.0
	box(Rect2(24,82,w*5,76),Color("0b121cdc"),12)
	var values := ["自由" if free_turn else num(trial.goal)+"°",num(trial.angle,2)+"°",
		"—" if free_turn else num(absf(trial.angle)-trial.goal,2)+"°",num(trial.path,1),
		num(trace.pitch if trial.vertical else trace.yaw,2)+"°"]
	for i in 5:
		var left := 43+w*i
		txt(left,102,["目标角度","本次转角","绝对转角 − 目标","滑动路径","累计净转角"][i],15,DIM)
		txt(left,135,values[i],24,BLUE if i==1 else FG,true,w-32)
	cross(view_center,p)
	box(Rect2(24,537,area.x-48,165),Color("0a111bf0"),12)
	var hint := "在场景内自然滑动，抬手后查看推荐值" if not trial.active else "测量中   ·   净位移 "+num(trial.net,1)
	if trial.reason:
		hint = trial.reason
	elif trial.clipped:
		hint = "触及俯仰上限，本次不参与推荐"
	elif trial.recommended>0:
		hint = ("推荐垂直比例  " if trial.vertical else "推荐水平灵敏度  ")+num(trial.recommended,3)+("%" if trial.vertical else "")
	txt(47,579,hint,19,RED if trial.clipped or trial.reason else BLUE,true,area.x-760)
	if trial.recommended>0:
		btn("adopt",Rect2(x-651,551,138,55),"采用推荐",false,true)
	btn("neutral",Rect2(x-501,551,138,55),"重置视角")
	btn("keep",Rect2(x-351,551,126,55),"保存")
	btn("enter",Rect2(x-213,551,191,55),"保存并训练",true)
	line(Vector2(45,618),Vector2(x-20,618))
	stepper("sensitivity",44,625,area.x/2-75)
	stepper("vertical_percent",area.x/2+18,625,area.x/2-64)
	panels()

func editor_layout():
	btn("back",Rect2(20,16,92,48),"取消")
	choice("hand",["右手瞄准","左手瞄准"],int(p.left_handed),124,16,302,48)
	btn("default_hud",Rect2(440,16,139,48),"恢复默认")
	btn("keep",Rect2(area.x-175,16,155,48),"保存布局",true)
	txt(604,39,"拖动开火键定位    ·    编辑中不会开火",18,BLUE,false,area.x-804)
	for i in 2:
		var key := "fire_size" if not i else "fire_opacity"
		var x := 24+i*420
		txt(x,94,LABELS[key],18,FG,true)
		btn("-"+key,Rect2(x+134,70,57,47),"−")
		btn("="+key,Rect2(x+198,70,108,47),num(p[key]))
		btn("+"+key,Rect2(x+313,70,57,47),"+")
	var region := Rect2(20,124,area.x-40,565)
	box(region,CARD,12,EDGE)
	var aim := region
	aim.size.x *= 0.54
	if not p.left_handed:
		aim.position.x = region.end.x-aim.size.x
	box(aim,Color("1c3038"))
	center(aim,"滑动瞄准区",21,BLUE)
	cross(view_center,p)
	zones.drag_fire = fire_rect()
	fire_button()

func drills():
	title(MODES[p.mode],"新局生效    ·    点击数值可直接输入")
	box(Rect2(40,145,area.x-80,386),CARD,14)
	if p.mode==2:
		txt(80,216,"运动轨迹",20,FG,true)
		choice("motion",MOTIONS,int(p.motion),260,187,area.x-365)
		stepper("track_speed",76,300,620)
		txt(80,441,"速度按基础轨迹的时间比例调整，随机轨迹在各点间连续过渡。",18,DIM)
	elif p.mode in [5,6]:
		stepper("angle_range",76,195,580)
		if p.mode==6:
			stepper("distance",76,305,580)
			txt(80,441,"相对当前朝向生成。距离越远，目标视角越小。",18,DIM)
		else:
			txt(80,356,"随机等待 0.65 至 2.2 秒，提前开火计为未命中。",18,DIM)
			txt(80,409,"出现范围受当前视野与球径限制，使用手动射击。",18,DIM)
	else:
		stepper("micro_scale",76,198,618)
		stepper("micro_space",76,305,618)
		txt(80,448,"微调球径与通用目标大小叠加。间距控制新球离准星的距离。",18,DIM)
		draw_circle(Vector2(area.x-258,300),maxf(1,6.44*p.diameter/10*p.micro_scale/100),RED)
	btn("setup",Rect2(area.x-295,580,255,70),"完成设置",true)

func preset_page():
	title("训练预设","保存当前全部设置，载入预设会替换当前配置")
	for i in 3:
		var y := 146+i*118
		box(Rect2(40,y,area.x-80,102),CARD,12)
		txt(72,y+50,"预设  %02d"%(i+1),22,FG,true)
		var cfg: Dictionary = profile.slots.get(i,{})
		if cfg:
			txt(222,y+50,"%s    ·    %s    ·    灵敏度 %s" % [MODES[cfg.mode],duration_name(cfg.duration),num(cfg.sensitivity,2)],20,BLUE)
			btn("load"+str(i),Rect2(area.x-224,y+21,154,60),"载入")
		else:
			txt(222,y+50,"尚未保存",18,DIM)
		btn("store"+str(i),Rect2(area.x-421,y+21,182,60),"覆盖预设" if cfg else "保存当前")
	txt(45,585,"配置文件只包含当前设置，不含成绩和预设。",18,DIM)
	btn("export",Rect2(area.x-500,550,212,68),"导出配置")
	btn("import",Rect2(area.x-268,550,228,68),"导入配置",true)

func trend():
	title("同组趋势",group_name(row))
	var names := ["跟踪准确率","灵敏度"] if row.mode==2 else ["命中率","主成绩","每秒命中","平均获取（毫秒）","灵敏度"]
	var key: String = (["tracking","sensitivity"] if row.mode==2 else ["accuracy","score","rate","acquisition","sensitivity"])[trend_metric]
	if row.mode==7:
		names[1] = "背闪成功率"
	choice("metric",names,trend_metric,40,126,area.x-80,56)
	var data := PackedFloat64Array()
	var group := Profile.group(row)
	for r in profile.history:
		if Profile.group(r)==group and (key!="acquisition" or r.hits>0) and (key!="accuracy" or r.shots>0):
			data.append(r[key]*(1000 if key=="acquisition" else 1))
	data.reverse()
	box(Rect2(40,206,area.x-80,421),CARD,14)
	if data.is_empty():
		center(Rect2(40,348,area.x-80,66),"近期没有同组有效数据",22,DIM)
		return
	var peak := maxf(1,data[-1])
	for v in data:
		peak = maxf(v,peak)
	for i in 5:
		var y := 318+62*i
		txt(69,y,num(peak*(4-i)/4,2),15,DIM,false,96,2)
		line(Vector2(180,y),Vector2(area.x-82,y),EDGE,1)
	var points := PackedVector2Array()
	for i in data.size():
		points.append(Vector2(180+(area.x-262)*i/maxi(1,data.size()-1),566-248*data[i]/peak))
	if points.size()>1:
		draw_polyline(points,BLUE,3,true)
	for point in points:
		draw_circle(point,4,BLUE)
	draw_circle(points[-1],7,RED)
	txt(77,256,"最近 %d 局   ·   从早到晚" % data.size(),20,DIM)
	txt(area.x-395,255,"最新   "+num(data[-1],3),26,FG,true,310,2)
	txt(45,664,"仅比较相同模式、难度、时长及命中方式的有效成绩",17,DIM)
