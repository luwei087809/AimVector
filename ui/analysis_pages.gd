extends "res://ui/workshop.gd"

var challenge_seconds := 30
var replay := PackedVector4Array()
var play_time := 0.0
var play_speed := 1.0
var playing := false
var play_cursor := 0

func comparison():
	title("灵敏度盲测","每对共用一个目标序列    /    单球 Gridshot    /    手动射击")
	box(Rect2(40,134,area.x-80,395),CARD,14)
	for i in 3:
		stepper(["ab_a","ab_b","rounds"][i],68,167+109*i,522)
	var x := area.x*0.51
	txt(x,198,"隐藏参数",20,FG,true)
	txt(x,306,"测试顺序",20,FG,true)
	txt(x,416,"单轮时长",20,FG,true)
	choice("blind",["公开","隐藏"],int(p.blind),x+139,170,area.x-x-221)
	choice("shuffle",["固定交替","成对随机"],int(p.shuffle),x+139,278,area.x-x-221)
	choice("challenge",["30 秒","60 秒"],int(challenge_seconds==60),x+139,388,area.x-x-221)
	txt(48,578,"球径 %s%%     /     视野 %s°     /     靶区 ±%s° × ±%s°     /     共 %d 轮" % [num(p.diameter*10),num(p.horizontal_fov),num(p.grid_x),num(p.grid_y),2*p.rounds],19,BLUE,true,area.x-460)
	txt(48,632,"沿用当前靶区及校准。两组均完成后揭示报告，提前退出不计成绩。",18,DIM,false,area.x-440)
	btn("ab_begin",Rect2(area.x-378,574,338,78),"开始对比     →",true)

func comparison_report():
	title("对比报告","每组 %d 轮    /    每轮 %d 秒    /    配对序列" % [ab.settings.rounds,ab.settings.duration])
	var pair := [ab.report(0),ab.report(1)]
	var names := ["命中率","平均获取","每秒命中","过冲总计","每秒命中标准差"]
	for i in 2:
		var values: Dictionary = pair[i]
		var w := (area.x-104)/2.0
		var x := 40+i*(w+24)
		var c := BLUE if i==0 else RED
		box(Rect2(x,130,w,402),CARD,14)
		txt(x+35,179,("A    " if i==0 else "B    ")+"灵敏度 "+num(ab.settings.ab_a if i==0 else ab.settings.ab_b),26,c,true)
		var display := ["%.1f%%"%values.accuracy,"%.0f 毫秒"%values.ms if values.hits else "—","%.2f"%values.rate,str(values.overshoots),"%.3f"%values.sd]
		for j in names.size():
			var y := 240+53*j
			line(Vector2(x+35,y-26),Vector2(x+w-35,y-26))
			txt(x+35,y,names[j],19,DIM)
			var key: String = ["accuracy","ms","rate","overshoots","sd"][j]
			var peak := maxf(0.001,maxf(pair[0][key],pair[1][key]))
			var span := w-382
			box(Rect2(x+204,y-3,span,6),EDGE,3)
			if values[key]>0:
				box(Rect2(x+204,y-3,span*values[key]/peak,6),c,3)
			txt(x+w-174,y,display[j],20,FG,true,139,2)
		btn("select_a" if i==0 else "select_b",Rect2(x,550,w,62),"应用 "+("A" if not i else "B")+" 组灵敏度",false,true)
	center(Rect2(40,630,area.x-80,50),"标准差越小，本次各轮表现越稳定。建议多次复测后再选择。",18,DIM)

func next_pair():
	title("灵敏度盲测","已完成 %d / %d 轮" % [ab.index,ab.order.size()])
	center(Rect2(40,185,area.x-80,73),"第 %d 轮结束" % ab.index,36)
	center(Rect2(40,275,area.x-80,63),"短暂休息，准备下一轮",22,DIM)
	var w := (area.x-300)/ab.order.size()
	for i in ab.order.size():
		box(Rect2(150+i*w,380,w-8,8),BLUE if i<ab.index else EDGE,4)
	btn("ab_next",Rect2(area.x/2-180,475,360,76),"进入下一轮",true)

func seek(t: float):
	play_time = clampf(t,replay[0].x,replay[-1].x)
	play_cursor = 0
	while play_cursor+1<replay.size() and replay[play_cursor+1].x<=play_time:
		play_cursor += 1
	queue_redraw()

func playback():
	title("瞄准轨迹","横轴为展开的水平转角    /    纵轴为俯仰角    /    显示最近 5 秒")
	var r := Rect2(40,131,area.x-80,366)
	box(r,CARD,14)
	for i in range(1,12):
		var x := 40+i*r.size.x/12
		line(Vector2(x,145),Vector2(x,484),EDGE,1)
	for i in range(1,6):
		line(Vector2(53,131+61*i),Vector2(area.x-53,131+61*i),EDGE,1)
	var start := play_cursor
	while start>0 and replay[start].x>=play_time-5:
		start -= 1
	var low := Vector2(INF,INF)
	var high := -low
	for i in range(start,play_cursor+1):
		var v := Vector2(replay[i].y,-replay[i].z)
		low = low.min(v)
		high = high.max(v)
	var scale_xy := minf((r.size.x-90)/maxf(high.x-low.x,70),300/maxf(high.y-low.y,38))
	var origin := r.get_center()-(high+low)*0.5*scale_xy
	var last := Vector2.ZERO
	var colors := [BLUE,Color("ffcd64"),FG,Color("81ef9d"),RED]
	for i in range(start,play_cursor+1):
		var datum := replay[i]
		var pt := origin+Vector2(datum.y,-datum.z)*scale_xy
		var event := int(datum.w)
		if event!=1:
			if last!=Vector2.ZERO and last!=pt:
				line(last,pt,BLUE,2.5)
			last = pt
		if event==1:
			ring(pt,10,colors[1],3)
		elif event:
			draw_circle(pt,8 if event==2 else 5,colors[event],true,-1,true)
	if last!=Vector2.ZERO:
		ring(last,13,BLUE,2)
	for i in 5:
		var x := 65+i*148
		draw_circle(Vector2(x,535),5,colors[i])
		txt(x+16,535,["视角","出靶","开火","命中","过冲"][i],18)
	txt(area.x-390,535,"%.2f  /  %.2f 秒"%[play_time,replay[-1].x],20,BLUE,true,335,2)
	var bar := Rect2(58,553,area.x-116,51)
	zones.scrub = bar
	var t := (play_time-replay[0].x)/maxf(0.001,replay[-1].x-replay[0].x)
	box(Rect2(58,576,bar.size.x,5),EDGE,2)
	draw_circle(Vector2(58+t*bar.size.x,578),10,BLUE)
	btn("play",Rect2(54,616,216,61),"暂停" if playing else "播放",true)
	btn("rewind",Rect2(282,616,182,61),"从头开始")
	choice("speed",["0.25×","0.5×","1×","2×"],[0.25,0.5,1.0,2.0].find(play_speed),area.x-550,616,496,61)

func scrub(pos: Vector2):
	if zones.has("scrub"):
		playing = false
		seek(lerpf(replay[0].x,replay[-1].x,(pos.x-zones.scrub.position.x)/zones.scrub.size.x))

func advance_replay(dt: float):
	if not playing:
		return
	play_time = minf(play_time+dt*play_speed,replay[-1].x)
	while play_cursor+1<replay.size() and replay[play_cursor+1].x<=play_time:
		play_cursor += 1
	if play_time>=replay[-1].x:
		playing = false
	queue_redraw()

func visual_settings():
	title("场景与画质","切换到自定义档位可单独调整渲染参数")
	var compatible := RenderingServer.get_current_rendering_method()=="gl_compatibility"
	txt(45,158,"场景主题",20,FG,true)
	choice("theme",["极简实验室","现代科技","暗色竞技"],int(p.theme),238,130,area.x-282)
	txt(45,236,"画质档位",20,FG,true)
	choice("quality",["均衡","高画质","竞技","自定义"],int(p.quality),238,208,area.x-282)
	box(Rect2(40,288,area.x-80,314),CARD,15)
	var x := area.x*0.53
	if p.quality==3:
		stepper("render_pct",66,310,536)
		stepper("particles",66,406,536)
		txt(72,537,"光照质量",19,FG,true)
		choice("lights",["简化","标准","增强"],int(p.lights),246,509,355)
		if not compatible and p.lights>0:
			txt(x,441,"动态阴影",19,FG,true)
			choice("shadow",["关","开"],int(p.shadows),x+153,413,area.x-x-230)
	else:
		txt(78,356,["自动调节渲染比例","原生分辨率与增强光照","65% 渲染比例与简化材质"][p.quality],24,BLUE,true)
		txt(78,418,["根据目标帧率平衡画质和性能","额外光照与阴影可能影响持续帧率","关闭阴影、抗锯齿及命中特效"][p.quality],18,DIM)
	if p.quality in [1,3] and not compatible:
		txt(x,345,"抗锯齿",19,FG,true)
		choice("aa",["关闭","2×","4×"],int(p.aa),x+153,317,area.x-x-230)
	if p.quality!=2:
		txt(x,537,"命中特效",19,FG,true)
		choice("effects",["关","开"],int(p.effects),x+153,509,area.x-x-230)
	txt(46,653,"兼容渲染已停用抗锯齿与阴影" if compatible else "画质只影响渲染，触控单位与判定半径保持不变",18,DIM)
	btn("finish_graphics",Rect2(area.x-262,623,222,60),"完成",true)
