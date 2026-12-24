extends "res://ui/graphics.gd"

var ab := preload("res://core/experiment.gd").new()
const MathAim = preload("res://core/sensitivity.gd")
const Profile = preload("res://core/profile.gd")
const Swipes = preload("res://core/swipes.gd")
const Arena = preload("res://training/range.gd")
var trace := preload("res://core/input_trace.gd").new()
var trial := preload("res://core/turn_measure.gd").new()
var monitor := preload("res://core/performance.gd").new()
var countdown := 0.0
const MOTIONS := ["复合","水平","垂直","随机"]
const LABELS := {"flash_gap":"间隔（秒）","flash_light":"亮度（%）","ab_a":"A 组灵敏度","ab_b":"B 组灵敏度","rounds":"每组轮数","angle_range":"水平半角（°）","distance":"目标距离（米）","interval":"射击间隔（毫秒）","render_pct":"渲染比例（%）","particles":"粒子数量","vertical_goal":"目标俯仰角（°）","fire_opacity":"不透明度（%）","track_speed":"运动速度（%）","micro_scale":"微调球径（%）","micro_space":"生成间距（%）","scale_pct":"目标大小（%）","grid_count":"目标数量","grid_x":"水平范围（±°）","grid_y":"垂直范围（±°）","sensitivity":"水平灵敏度","vertical_percent":"垂直比例（%）","horizontal_fov":"水平视野（°）",
	"pitch_limit":"俯仰上限（°）","horizontal_gain":"水平实验系数","vertical_gain":"垂直实验系数",
	"calibration":"输入校准系数","goal":"目标转身角度（°）","radius":"准星大小","thickness":"线条粗细",
	"fire_size":"按钮直径","fire_x":"水平位置（%）","fire_y":"垂直位置（%）"}
const TABS := ["灵敏度","操作布局","准星","画面与性能","训练参数","音效","高级调试"]
const DIAMETERS := [4.0,7.0,10.0,12.0]
const PRESETS := [15.0,10.0,7.5,5.0]
var preview_grid := Arena.Grid.new()
var display_policy := preload("res://core/display_policy.gd").new()
const FPS := [60,90,120,144,165,0]
var profile := Profile.new()
var p := profile.p
var swipes := Swipes.new()
var arena: Arena
var page := "home"
var previous := "home"
var tab := 0
var hist_page := 0
var hist_best := false
var row := {}
var new_best := false
var edit := ""
var typed := ""
var warning := ""
var message := ""
var toast_time := 0.0
var ui_scale := 1.0
var offset := Vector2.ZERO
var frame_ms := 0.0
var view_center := Vector2.ZERO
var measure_rect := Rect2()

func title(value: String,subtitle := ""):
	btn("back",Rect2(40,28,100,56),"返回")
	txt(166,55,value,31,FG,true)
	txt(480,55,subtitle,18,DIM,false,area.x-530,2)
	line(Vector2(40,108),Vector2(area.x-40,108),EDGE,1)

func home():
	draw_texture_rect(LOGO,Rect2(31,18,62,62),false)
	txt(102,48,"AimVector",31,FG,true)
	txt(290,50,"触控训练中心",17,DIM)
	draw_circle(Vector2(area.x-360,50),5,BLUE)
	txt(area.x-345,49,"离线    /    v0.2.0",16,DIM)
	btn("settings",Rect2(area.x-175,22,135,54),"设置")
	var w := area.x-480
	var hero := Rect2(40,101,w,386)
	box(hero,Color("141923"),0)
	draw_texture_rect(ART,Rect2(hero.end.x-683,101,683,386),false)
	box(hero,Color.TRANSPARENT,0,EDGE)
	box(Rect2(74,148,23,4),RED,0)
	txt(111,148,"快速开始",18,RED,true)
	txt(71,219,MODES[p.mode],38,FG,true,w-285)
	txt(74,273,"%s    /    %s    /    球径 %d%%" % [duration_name(p.duration),"持续跟踪" if p.mode==2 else ("自动命中" if p.auto and p.mode not in [5,6,7] else "手动射击"),p.diameter*10],18,DIM)
	btn("start",Rect2(73,354,210,73),"立即训练    →",true,false,22)
	btn("setup",Rect2(298,354,200,73),"选择模式",false,false,22)
	for i in 4:
		var id: String = ["lab","measure","compare","history"][i]
		var x := area.x-420
		var y := 101+99*i
		var rect := Rect2(x,y,380,89)
		zones[id] = rect
		box(rect,SOFT if id in pointers.owners.values() else CARD,13,EDGE)
		var c := BLUE if i%2==0 else RED
		box(Rect2(x+16,y+14,60,60),Color(c,0.085),12)
		icon(["1","measure","compare","history"][i],Vector2(x+46,y+44),c)
		txt(x+97,y+30,["灵敏度调校","六次快速测量","灵敏度盲测","历史成绩"][i],21,FG,true)
		txt(x+97,y+62,["3D 转向与俯仰","测量自然滑动距离","A / B 配对实验","同组趋势与个人最佳"][i],16,DIM)
		stroke([x+344,y+38,x+351,y+45,x+344,y+52],DIM,2.4)
	box(Rect2(40,509,area.x-80,166),CARD,14)
	var step := (area.x-575)/4.0
	for i in 4:
		var x := 50+i*step
		txt(x+21,562,["水平灵敏度","垂直比例","水平视野","目标帧率"][i],17,DIM)
		txt(x+21,609,[num(p.sensitivity,3),num(p.vertical_percent)+"%",num(p.horizontal_fov)+"°",
			str(p.fps)+" FPS" if p.fps else "不限帧"][i],25,FG,true,step-29)
	line(Vector2(area.x-525,535),Vector2(area.x-525,648))
	txt(area.x-495,558,"最近训练",17,BLUE,true)
	if profile.history:
		var last: Dictionary = profile.history[0]
		txt(area.x-495,608,MODES[last.mode]+"   "+score_name(last),18,FG,true,249)
		btn("continue_last",Rect2(area.x-230,560,164,62),"继续上次")
	else:
		txt(area.x-495,607,"完成首局后，在此继续训练",19,DIM)

func setup():
	title("选择训练")
	btn("presets",Rect2(area.x-241,26,201,58),"训练预设")
	var w := (area.x-122)/4.0
	var order := [3,0,4,1,2,5,6,7]
	for n in 8:
		var i: int = order[n]
		var x := 40+(w+14)*(n%4)
		var y := 124+floori(n/4.0)*105
		var r := Rect2(x,y,w,94)
		var selected: bool = i==p.mode
		var id := "mode"+str(i)
		zones[id] = r
		box(r,Color("30232b") if selected else (SOFT if id in pointers.owners.values() else CARD),13,RED if selected else EDGE)
		icon(str(i),Vector2(x+41,y+46),RED if selected else BLUE)
		txt(x+81,y+31,MODES[i],20,FG,true,w-95)
		txt(x+81,y+64,DESCRIPTIONS[i],16,DIM,false,w-95)
	btn("sizes",Rect2(40,345,254,58),"目标大小    %d%%"%[p.diameter*10])
	if p.mode==3:
		btn("grid_setup",Rect2(308,345,429,58),"设置靶区   %d 球   ±%s° × ±%s°" % [p.grid_count,num(p.grid_x),num(p.grid_y)])
	elif p.mode in [1,2,5,6]:
		btn("drills",Rect2(308,345,429,58),{1:"微调球径与间距",2:"运动轨迹与速度",5:"目标出现范围",6:"目标角度与距离"}[p.mode])
	elif p.mode==7:
		btn("flash_setup",Rect2(308,345,452,58),"背闪设置    /    "+Arena.FlashLane.R.MODES[p.flash_mode]+"    →",false,true)
	elif p.mode==4:
		btn("hints",Rect2(308,345,429,58),"目标方向提示    "+("开" if p.hints else "关"),false,p.hints)
	btn("countdown",Rect2(area.x-298,345,258,58),"3 秒倒计时    "+("开" if p.countdown else "关"),false,p.countdown)
	txt(44,448,"训练时长",20,FG,true)
	choice("time",["30 秒","60 秒","不限时"],[30,60,0].find(p.duration),192,421,545,55)
	txt(44,522,"命中方式",20,FG,true)
	if p.mode==2:
		txt(195,522,"按准星停留时长计分，无需开火",20,BLUE)
	elif p.mode==7:
		txt(195,522,"手动开火   ·   注意转身与回正",20,BLUE)
		txt(777,522,"参数为估算值    /    "+("低亮度" if p.flash_dim else "常规亮度"),17,DIM)
	elif p.mode in [5,6]:
		txt(195,522,"手动开火    /    记录首次有效命中",20,BLUE)
	else:
		choice("auto",["手动开火","自动命中"],int(p.auto),192,494,545,55)
		if p.auto:
			stepper("interval",area.x-526,486,486)
	line(Vector2(40,570),Vector2(area.x-40,570))
	stepper("sensitivity",40,596,525)
	if p.mode==3 and not preview_grid.prepare(p,get_viewport().get_visible_rect().size):
		txt(596,628,"靶区过密，请调整",18,RED)
	btn("start",Rect2(area.x-379,593,339,78),"进入训练场    →",true,false,24)

func measurement():
	title("灵敏度调校","自然水平滑动 6 次，左右均可，每次滑完请抬手")
	txt(42,161,"转身角度",20,FG,true)
	var selected := [90.0,180.0,360.0].find(p.goal)
	choice("angle",["90°","180°","360°", "自定义" if selected >= 0 else num(p.goal)+"°"],
		selected if selected >= 0 else 3,175,132,585)
	btn("undo",Rect2(area.x-344,132,144,56),"撤销上次")
	btn("again",Rect2(area.x-184,132,144,56),"重新测量")
	measure_rect = Rect2(40,209,area.x-80,262)
	box(measure_rect,CARD,14,EDGE)
	var mid := measure_rect.get_center()
	for i in range(1,int((area.x-100)/40)):
		var x := 40+i*40
		line(Vector2(x,mid.y-5),Vector2(x,mid.y+5),EDGE)
	line(Vector2(65,mid.y),Vector2(area.x-65,mid.y),EDGE,1)
	var n := swipes.samples.size()
	txt(66,242,"有效滑动    %d / 6" % n,20,FG,true)
	for i in 6:
		box(Rect2(241+i*52,238,42,7),BLUE if i<n else EDGE,3)
	if swipes.path.is_empty():
		center(Rect2(40,270,area.x-80,69),"←    在此区域自然滑动    →",23,DIM)
	else:
		var path := PackedVector2Array()
		for pos in swipes.path:
			path.append(pos.clamp(measure_rect.position+Vector2.ONE*10,measure_rect.end-Vector2.ONE*10))
		if path.size() > 1:
			draw_polyline(path,BLUE,3,true)
		draw_circle(path[0],7,BLUE)
		draw_circle(path[-1],7,RED)
	draw_circle(Vector2(area.x-209,243),5,BLUE)
	txt(area.x-195,242,"起点",17,DIM)
	draw_circle(Vector2(area.x-126,243),5,RED)
	txt(area.x-112,242,"终点",17,DIM)
	txt(66,437,swipes.reason if swipes.reason else ("测量完成" if n == 6 else "按下、滑动、抬起算一次"),
		18,RED if swipes.reason else DIM)
	var values := [num(swipes.net.x,1),num(swipes.net.y,1),"%.0f 毫秒" % (swipes.elapsed*1000),
		"%.1f 单位/秒" % (swipes.length / maxf(0.001,swipes.elapsed))]
	for i in 4:
		var x := 44 + i*(area.x-80)/4.0
		txt(x,502,["水平净位移","垂直净位移","滑动时间","平均速度"][i],17,DIM)
		txt(x,538,values[i],23,FG,true)
	line(Vector2(40,577),Vector2(area.x-40,577))
	if n == 6:
		var rec := MathAim.recommend(swipes.samples,p.goal,p)
		txt(42,614,"推荐灵敏度   "+num(rec.value,4),24,BLUE,true,660)
		txt(42,653,"中位距离  %.2f      相对中位绝对偏差  %.1f%%" % [rec.distance,rec.spread],18,DIM)
		btn("apply",Rect2(area.x-389,601,349,70),"应用并进入训练场",true)
	else:
		txt(42,635,"输入校准 × "+num(p.calibration)+"    ·    采用六次水平净位移的绝对值中位数",18,DIM)
		btn("setup",Rect2(area.x-308,601,268,70),"跳过测量",false)

func stepper(key: String,x: float,y: float,w: float):
	txt(x+4,y+34,LABELS[key],19,FG,true,w-287)
	btn("-"+key,Rect2(x+w-273,y+4,60,60),"−",false,false,25)
	btn("="+key,Rect2(x+w-205,y+4,137,60),num(p.diameter*10 if key=="scale_pct" else p[key]),false,false,19)
	btn("+"+key,Rect2(x+w-60,y+4,60,60),"+",false,false,25)

func settings():
	title("设置","点击数值可直接输入    ·    修改自动保存")
	choice("tab",TABS,tab,40,130,area.x-80,58)
	box(Rect2(40,209,area.x-80,407),CARD,14)
	var x := area.x*0.55
	match tab:
		0:
			for i in 4:
				stepper(["sensitivity","vertical_percent","horizontal_fov","pitch_limit"][i],68,224+i*76,538)
			txt(x,258,"实验参数",22,RED,true)
			txt(x,305,"来自设备初测，仅供调校参考。",19,DIM)
			txt(x,342,"并非任何游戏的官方参数。",19,DIM)
			stepper("horizontal_gain",x,411,area.x-x-70)
			stepper("vertical_gain",x,493,area.x-x-70)
		1:
			for i in 4:
				stepper(["calibration","fire_x","fire_y","fire_size"][i],68,227+i*84,534)
			var r := Rect2(x,260,area.x-x-70,238)
			box(r,BG,12,EDGE)
			var fire := fire_rect()
			var k := r.size/area
			var pos := r.position + fire.get_center()*k
			draw_circle(pos,fire.size.x*k.y*0.5,Color(RED,0.3))
			ring(pos,fire.size.x*k.y*0.5,RED)
			btn("hud_edit",Rect2(x,510,area.x-x-70,49),"编辑开火布局与透明度")
			txt(x,574,"仅在实测后调整校准系数，默认 1.0",17,DIM)
		2:
			stepper("radius",68,239,520)
			stepper("thickness",68,323,520)
			txt(72,445,"中心点",20)
			choice("dot",["关","开"],int(p.dot),315,416,273)
			txt(72,537,"颜色",20)
			for i in COLORS.size():
				var pos := Vector2(300+i*64,537)
				zones["color"+str(i)] = Rect2(pos-Vector2.ONE*30,Vector2.ONE*60)
				draw_circle(pos,15,COLORS[i],true,-1,true)
				if p.color == i:
					ring(pos,23,FG)
			box(Rect2(x,249,area.x-x-70,313),Color("455464"),10)
			cross(Vector2((x+area.x-70)/2,405),p)
		3:
			txt(77,261,"目标帧率",21,FG,true)
			choice("fps",["60","90","120","144","165","不限帧"],FPS.find(p.fps),246,232,area.x-324)
			txt(246,315,display_policy.status(),18,BLUE)
			txt(77,383,"3D 画质",21,FG,true)
			choice("quality",["均衡","高画质","竞技","自定义"],p.quality,246,355,617)
			txt(895,383,"渲染比例 %.0f%%" % (100.0*get_window().scaling_3d_scale),18,DIM)
			txt(77,473,"调试面板",21,FG,true)
			choice("debug",["关","开"],int(p.debug),246,445,307)
			txt(614,473,"性能监控",21,FG,true)
			choice("perf",["关","开"],int(p.perf),764,445,307)
			btn("graphics",Rect2(650,529,area.x-732,57),"场景主题与画质设置    →")
			txt(77,557,"渲染方式",21,FG,true)
			txt(246,557,"兼容渲染" if RenderingServer.get_current_rendering_method()=="gl_compatibility" else "移动渲染",20,BLUE)
		4:
			choice("preset",["简单 150%","普通 100%","困难 75%","专家 50%","自定义"],PRESETS.find(p.diameter) if p.diameter in PRESETS else 4,68,235,area.x-136)
			stepper("scale_pct",70,313,575)
			var bar := Rect2(77,390,558,62)
			zones["size_slider"] = bar
			var a := bar.position+Vector2(15,31)
			var b := a+Vector2(bar.size.x-30,0)
			var tip := a.lerp(b,(p.diameter-2.5)/15.5)
			line(a,b,EDGE,7)
			line(a,tip,RED,7)
			draw_circle(tip,13,FG,true,-1,true)
			txt(79,463,"25%",16,DIM)
			txt(580,463,"180%",16,DIM)
			txt(78,511,"沿用旧版档位",17,DIM)
			choice("diameter",["40%","70%","100%","120%"],DIAMETERS.find(p.diameter),74,538,572,54)
			var pos := Vector2((area.x+640)*0.5,411)
			var radius: float = get_viewport().get_visible_rect().size.y * p.diameter/200.0/ui_scale
			if p.mode == 1:
				var focal := size.x*0.5/tan(deg_to_rad(p.horizontal_fov*0.5))
				radius = 0.014*minf(460,focal)*p.diameter/10.0/ui_scale*p.micro_scale/100.0
			var tint: Color = Arena.COLORS[p.ball_color if p.mode==3 else 0]
			draw_circle(pos,radius,tint,true,-1,true)
			draw_circle(pos-Vector2.ONE*radius*0.32,radius*0.20,Color(1,1,1,0.35),true,-1,true)
			center(Rect2(pos.x-230,493,460,45),MODES[p.mode]+"   ·   新局生效",18,FG)
			center(Rect2(pos.x-240,537,480,41),"相对各模式基础球径，拖动滑块或点击数值",16,DIM)
		5:
			txt(85,305,"命中音效",22,FG,true)
			choice("sound",["关闭","开启"],int(p.sound),351,277,423)
			txt(85,414,"点击命中时播放简短提示音。跟踪模式不连续播放。",19,DIM)
		6:
			txt(85,271,"输入调试",20,FG,true)
			choice("debug",["关闭","开启"],int(p.debug),328,243,390)
			txt(85,360,"性能监控",20,FG,true)
			choice("perf",["关闭","开启"],int(p.perf),328,332,390)
			txt(85,453,"轨迹采样",20,FG,true)
			choice("sample",["关闭","15 Hz","30 Hz","60 Hz"],int(p.sample),328,425,area.x-434)
			txt(85,552,"轨迹采样从下局生效。退出本次结算页前可查看回放。",18,DIM)
	txt(44,656,"AimVector   v0.2.1-alpha",17,DIM)
	btn("restore",Rect2(area.x-252,630,212,56),"恢复本页默认值")

func grid_settings():
	title("快速射击设置","目标固定在初始正前方，范围为左右及上下半角")
	box(Rect2(40,131,area.x-80,470),CARD,15)
	for i in 3:
		stepper(["grid_count","grid_x","grid_y"][i],74,154+i*87,540)
	txt(78,452,"目标颜色",19,FG,true)
	for i in Arena.COLORS.size():
		var pos := Vector2(293+i*70,452)
		zones["ball"+str(i)] = Rect2(pos-Vector2.ONE*32,Vector2.ONE*64)
		draw_circle(pos,17,Arena.COLORS[i],true,-1,true)
		if p.ball_color==i:
			ring(pos,24,FG)
	txt(78,544,"命中音效",19,FG,true)
	choice("sound",["关","开"],int(p.sound),277,515,335)
	var ok := preview_grid.prepare(p,get_viewport().get_visible_rect().size)
	var pane := Rect2(670,160,area.x-749,326)
	box(pane,BG,12)
	if ok:
		var ratio := minf((pane.size.x-52)/(2*(preview_grid.extent.x+preview_grid.radius)),274/(2*(preview_grid.extent.y+preview_grid.radius)))
		for i in preview_grid.slots.size():
			var v := preview_grid.slots[i]
			var pos := pane.get_center()+Vector2(v.x,-v.y)*ratio
			var marked := floori((i+1)*p.grid_count/preview_grid.slots.size())!=floori(i*p.grid_count/preview_grid.slots.size())
			draw_circle(pos,ratio*preview_grid.radius if marked else 2.5,Arena.COLORS[p.ball_color] if marked else EDGE,true,-1,true)
		center(Rect2(670,494,pane.size.x,42),"可用位置 %d   ·   按视野与球径限制范围" % preview_grid.slots.size(),17,DIM)
	else:
		center(pane,"靶区过密，请减少球数、缩小球体或扩大范围",18,RED)
	center(Rect2(670,539,pane.size.x,35),"命中 +100 分    脱靶 −25 分    最低 0 分",18,BLUE)
	btn("sizes",Rect2(40,623,269,62),"目标大小   "+num(p.diameter*10,2)+"%")
	btn("setup",Rect2(area.x-299,623,259,62),"完成设置",true)

func keypad():
	draw_rect(Rect2(-2000,-2000,6000,6000),Color(0,0,0,0.76))
	zones.clear()
	var x := area.x*0.5-227
	box(Rect2(x-25,41,504,638),CARD,18,EDGE)
	txt(x,87,LABELS[edit],24,FG,true)
	btn("close",Rect2(x+345,61,110,54),"取消")
	box(Rect2(x,135,454,76),BG,10)
	txt(x+15,172,typed+"|",30,BLUE,true,420,2)
	var lim: Array = Profile.LIMITS[edit]
	txt(x,237,warning if warning else "范围   %s 至 %s" % [num(lim[0]),num(lim[1])],17,RED if warning else DIM)
	var keys := ["1","2","3","4","5","6","7","8","9",".","0","删除"]
	for i in keys.size():
		btn("key"+keys[i],Rect2(x+i%3*155,266+floori(i/3.0)*77,144,67),keys[i],false,false,24)
	btn("ok",Rect2(x,585,454,67),"确认",true)

func fire_rect() -> Rect2:
	var d: float = p.fire_size
	return Rect2(20+(area.x-d-40)*p.fire_x/100.0,124+(565-d)*p.fire_y/100.0,d,d)

func guides():
	for i in arena.count:
		var b := arena.balls[i]
		if arena.camera.is_position_in_frustum(b.position):
			continue
		var v := arena.camera.to_local(b.position).normalized()
		var d := Vector2(atan2(v.x,-v.z),-asin(clampf(v.y,-1,1))).normalized()
		var pos := view_center+d*Vector2(area.x*0.40,226)
		var perp := d.orthogonal()*9
		line(pos-d*13+perp,pos,BLUE,4)
		line(pos,pos-d*13-perp,BLUE,4)

func hud():
	var mid := area.x/2
	var seconds := ceili(p.duration-arena.elapsed) if p.duration else floori(arena.elapsed)
	var info := Rect2(mid-220,18,440,72)
	box(info,Color("101824ee"),12)
	var acc := "%.1f%%" % (100.0*arena.hits/arena.shots) if arena.shots else "—"
	var left := "%d 分" % arena.points() if p.mode==3 else "%d / %d" % [arena.hits,arena.shots]
	if p.mode==2:
		left = "跟踪"
		acc = "%.1f%%" % minf(100,arena.tracking*100/maxf(arena.elapsed,0.001))
	center(Rect2(mid-216,18,130,72),left,21,BLUE)
	center(Rect2(mid-88,18,176,72),"%02d : %02d" % [floori(seconds/60.0),seconds%60],29)
	center(Rect2(mid+86,18,130,72),acc,21,FG)
	for sign_x in [-1,1]:
		line(Vector2(mid+79*sign_x,35),Vector2(mid+79*sign_x,72),EDGE)
	if ab.active:
		box(Rect2(23,23,310,60),Color("101824ee"),10)
		center(Rect2(23,23,310,60),"第 %d / %d 轮    ·    "%[ab.index+1,ab.order.size()]+("盲测中" if p.blind else "灵敏度 "+num(p.sensitivity)),19)
	else:
		btn("-sensitivity",Rect2(23,23,60,60),"−",false,false,26)
		btn("=sensitivity",Rect2(90,23,147,60),"灵敏度 "+num(p.sensitivity,2),false,false,18)
		btn("+sensitivity",Rect2(244,23,60,60),"+",false,false,26)
		btn("reset",Rect2(area.x-240,23,98,60),"重置")
	btn("pause",Rect2(area.x-131,23,108,60),"暂停")
	if p.mode!=2 and (p.mode==7 or not p.auto):
		fire_button()
	if p.mode==7:
		var f := arena.lane
		var panel := Rect2(mid-269,650,538,52)
		box(panel,Color("111722ed"),10)
		center(panel,f.status,18,BLUE if f.result<=0 else RED)
		var brief := Rect2(mid+233,21,area.x-mid-487,64)
		box(brief,Color("101824ed"),10)
		center(brief,"避开 %d/%d   ·   %d FPS"%[f.score.total.avoided,f.score.total.attempts,Engine.get_frames_per_second()],16)
	if p.mode==4 and p.hints:
		guides()
	var subtitle := ""
	if p.mode==3:
		var avg := "%.0f 毫秒" % (arena.acquisition*1000/arena.hits) if arena.hits else "—"
		subtitle = "命中 %d / %d      平均 %s      每秒 %.2f" % [arena.hits,arena.shots,avg,arena.hits/maxf(arena.elapsed,0.001)]
	elif p.mode==5:
		subtitle = ("等待出靶" if not arena.balls[0].visible else "目标已出现")+"     提前开火 %d"%arena.premature
	elif p.mode==6:
		subtitle = "过冲 %d      回拉 %d"%[arena.overshoots,arena.returns]
	if subtitle:
		var metrics := Rect2(mid-208,654,416,45)
		box(metrics,Color("111722cf"),10)
		center(metrics,subtitle,16)
	if arena.flash>0 and arena.fx:
		var pos := (arena.hit_position-offset)/ui_scale
		var t := 1-arena.flash/0.16
		ring(pos,16+t*34,Color(BLUE,1-t),2)
		for i in arena.sparks:
			var v := arena.directions[i]
			line(pos+v*(19+t*48),pos+v*(26+t*48),Color(FG,1-t),2)
	cross(view_center,p)
	if (arena.flash>0 and arena.fx) or arena.on_target:
		for i in 4:
			var d := Vector2.RIGHT.rotated(PI/4+i*PI/2)
			line(view_center+d*(p.radius+6),view_center+d*(p.radius+15),FG,3)
	panels()
	if countdown>0:
		box(Rect2(view_center-Vector2(76,69),Vector2(152,138)),Color("0a0d14dd"))
		center(Rect2(view_center-Vector2(76,69),Vector2(152,138)),str(ceili(countdown)),68,BLUE)

func fire_button():
	var r := fire_rect()
	var pos := r.get_center()
	var radius := r.size.x*0.5
	var a: float = p.fire_opacity/100.0
	draw_circle(pos,radius,Color(RED if "fire" in pointers.owners.values() else BG,a),true,-1,true)
	ring(pos,radius,Color(FG,a),3)
	ring(pos,radius-8,Color(FG,a*0.5))
	center(r,"开火",21,Color(FG,a))

func panels():
	var y := 172 if page=="lab" else 103
	if p.debug:
		debug_panel(y)
	if p.perf:
		var origin := Vector2(22,y)
		box(Rect2(origin,Vector2(396,155)),Color("0a0d14e6"),10)
		txt(36,y+20,"%d FPS     平均 %.1f     1%% Low %.1f" % [Engine.get_frames_per_second(),monitor.average,monitor.low],18,BLUE,true)
		txt(36,y+46,display_policy.status(),16)
		txt(36,y+72,"帧时间 %.2f 毫秒     输入 %.1f 次/秒" % [monitor.frame_ms,monitor.hz],16)
		if monitor.curve.size()>1:
			var points := monitor.curve.duplicate()
			for i in points.size():
				points[i] += origin
			draw_polyline(points,RED,2,true)

func debug_panel(y: int):
	var viewport := get_viewport()
	var size_px := DisplayServer.window_get_size()
	var render_px := Vector2i(Vector2(size_px) * viewport.scaling_3d_scale)
	var screen := DisplayServer.screen_get_size()
	var vs := viewport.get_visible_rect().size
	var physical: Vector2 = viewport.get_screen_transform() * (offset+pointers.last_pos*ui_scale)
	var lines := [
		"%d FPS    %.2f 毫秒    目标 %s    校准 × %s" % [Engine.get_frames_per_second(),frame_ms,str(p.fps) if p.fps else "不限",num(p.calibration)],
		display_policy.status(),
		"触摸 ID  %s   窗口坐标  %d, %d" % [str(pointers.owners.keys()),physical.x,physical.y],
		"累计路径  %.1f   偏航 %.2f°   俯仰 %.2f°" % [pointers.total,arena.view.x,arena.view.y],
		"水平视野 %.1f°   垂直视野 %.1f°" % [p.horizontal_fov,MathAim.vertical_fov(p.horizontal_fov,vs.aspect())],
		"窗口 %s    屏幕 %s" % [str(size_px),str(screen)],
		"3D 估算 %s    视口 %s" % [str(render_px),str(Vector2i(vs))],
		"视口缩放 %s    输入 %.1f 次/秒" % [str(viewport.get_screen_transform().get_scale().snapped(Vector2.ONE*0.001)),monitor.hz],
		"原始 %.3f, %.3f    累计 %.2f, %.2f" % [trace.raw.x,trace.raw.y,trace.net_x,trace.net_y],
		"单次理论 %.4f, %.4f    实测 %.4f, %.4f" % [trace.step.x,trace.step.y,trace.observed.x,trace.observed.y],
		"累计理论 %.4f°, %.4f°" % [trace.expected_yaw,trace.expected_pitch],
		"累计实测 %.4f°, %.4f°" % [trace.yaw,trace.pitch],
		"累计误差 %.5f°, %.5f°  %s" % [trace.yaw-trace.expected_yaw,trace.pitch-trace.expected_pitch,"俯仰限位" if trace.limited else ""],
		"水平 %s    垂直 %s%%    上限 %s°" % [num(p.sensitivity),num(p.vertical_percent),num(p.pitch_limit)],
		"系数 %s / %s    记录 %s" % [str(p.horizontal_gain),str(p.vertical_gain),"已满" if trace.overflow else str(trace.rows.size())]]
	box(Rect2(area.x-463,y,440,357),Color("0a0d14e6"),9)
	for i in lines.size():
		txt(area.x-447,y+17+23*i,lines[i],15,BLUE if i in [8,11,12] else FG,false,411)

var last_raw := Vector2.ZERO

func pause_menu():
	draw_rect(Rect2(-2000,-2000,6000,6000),Color(0.02,0.03,0.05,0.77))
	var x := area.x/2-299
	box(Rect2(x-30,68,658,584),CARD,18)
	txt(x+4,122,"训练暂停",30,FG,true)
	if not ab.active:
		txt(x+160,126,MODES[p.mode],17,BLUE,true,233)
	line(Vector2(x,167),Vector2(x+598,167),EDGE,1)
	if ab.active:
		center(Rect2(x,216,598,52),"配对实验中，训练参数已锁定",21,DIM)
		btn("resume",Rect2(x,330,598,72),"继续实验",true)
		btn("home",Rect2(x,433,598,66),"退出并放弃本次实验")
		return
	stepper("sensitivity",x,183,598)
	stepper("vertical_percent",x,267,598)
	if trace.rows.size():
		btn("csv",Rect2(x+423,102,175,54),"导出输入记录")
	btn("resume",Rect2(x,363,598,70),"继续训练",true)
	btn("reset",Rect2(x,451,290,66),"重新开始")
	btn("tune",Rect2(x+308,451,290,66),"准星与设置")
	btn("end",Rect2(x,535,290,66),"结束并结算" if p.duration == 0 else "提前结束并查看")
	btn("home",Rect2(x+308,535,290,66),"退出并放弃")

func group_name(r: Dictionary) -> String:
	var label: String = MODES[r.mode]+"   /   "+duration_name(r.duration)
	if r.has("rules"):
		label += "   /   %d%%" % roundi(r.diameter*10)
	elif r.mode != 1:
		label += "   /   " + ("%d%%" % r.diameter if r.has("diameter") else "旧版")
	if r.get("modified",false):
		label += "   /   已调整"
	return label if r.mode == 2 else label+"   /   "+("自动" if r.auto else "手动")

func score_name(r: Dictionary) -> String:
	if r.mode == 3:
		return "%d 分" % r.score
	return ("%.1f%%" if r.mode in [2,7] else "%.2f 次/秒") % r.score

func summary():
	title("成绩详情" if page=="detail" else "本次成绩",group_name(row))
	var key := Profile.group(row)
	var best: Dictionary = profile.records.get(key,{})
	box(Rect2(40,144,area.x-80,178),CARD,15)
	txt(76,192,"背闪成功率" if row.mode==7 else "跟踪准确率" if row.mode==2 else ("快速射击得分" if row.mode==3 else "每秒命中"),21,DIM)
	txt(74,256,score_name(row),40,BLUE,true)
	txt(area.x*0.5,194,"同组历史最佳    "+(score_name(best) if best else "暂无"),23,FG,true)
	txt(area.x*0.5,249,"灵敏度  %s      %s" % [num(row.sensitivity,3),row.date],18,DIM)
	if row.mode==7:
		var stats: Dictionary = row.flash_stats
		txt(76,300,"成功 %d / %d     部分 %d     击毁 %d     平均反应 %s" % [stats.avoided,stats.attempts,stats.partial,stats.destroyed,"%.0f 毫秒"%stats.reaction if stats.reaction>=0 else "—"],17,DIM)
		btn("flash_results",Rect2(area.x-351,268,268,47),"分项与回正数据   →",false,true,18)
	elif row.mode == 3:
		txt(76,301,"%d 球   ·   ±%s° × ±%s°   ·   %s    ·   视野 %s°    ·    %.2f 次/秒" % [row.grid_count,num(row.grid_x),num(row.grid_y),["珊瑚红","天蓝","黄色","青绿","紫色"][row.ball_color],num(row.fov),row.rate],16,DIM)
	elif row.get("rules",0)>=3 and row.mode in [1,2]:
		var info := "轨迹 %s    ·    速度 %s%%" % [MOTIONS[row.motion],num(row.track_speed)] if row.mode==2 else "微调球径 %s%%    ·    间距 %s%%" % [num(row.micro_scale),num(row.micro_space)]
		txt(76,301,info,17,DIM)
	elif row.mode in [5,6]:
		var extra := "提前开火 %d 次"%row.premature if row.mode==5 else "过冲 %d    回拉 %d    命中误差均值 %.2f°"%[row.overshoots,row.returns,row.error]
		var timings := "中位 %.0f 毫秒    最快 %.0f 毫秒"%[row.median,row.fastest] if row.hits else "尚未命中"
		txt(76,301,timings+"       "+extra,17,DIM)
	var metrics := [["训练时长","%.2f 秒" % row.elapsed]]
	if row.mode == 2:
		metrics.append(["准星停留","%.2f 秒" % (row.tracking * row.elapsed / 100)])
	else:
		metrics.append_array([["命中 / 射击","%d / %d" % [row.hits,row.shots]],
			["命中率","%.1f%%" % row.accuracy if row.shots else "—"],
			["平均获取时间","%.0f 毫秒" % (row.acquisition*1000) if row.hits else "—"]])
	var w := (area.x-80)/metrics.size()
	for i in metrics.size():
		txt(67+w*i,392,metrics[i][0],19,DIM)
		txt(67+w*i,443,metrics[i][1],26,FG,true)
	if row.mode in [5,6]:
		for i in 5:
			var x := 65+i*(area.x-130)/5
			txt(x,499,["<250","250–399","400–599","600–999","≥1000"][i]+" 毫秒   "+str(row.bins[i]),15,DIM)
			box(Rect2(x,521,(area.x-188)/5,5),EDGE,2)
			if row.bins[i]:
				box(Rect2(x,521,(area.x-188)/5*row.bins[i]/maxi(1,row.hits),5),BLUE,2)
	else:
		line(Vector2(40,518),Vector2(area.x-40,518))
	var caption := "已保存至本地"
	if row.elapsed<=0:
		caption = "训练未开始，本次成绩未计入历史"
	elif row.duration and row.elapsed < row.duration:
		caption = "提前结束，本次成绩未计入历史"
	elif new_best and page=="result":
		caption = "新的同组最佳成绩"
	if row.get("modified",false):
		caption = "局中调整参数，未参与排名"
	txt(46,610,caption,17,BLUE,true,area.x-1000)
	if page=="result" and arena.path.used>0:
		btn("playback",Rect2(area.x-924,575,185,73),"轨迹回放")
	if not row.get("modified",false):
		btn("trend",Rect2(area.x-719,575,181,73),"同组趋势")
	btn("home",Rect2(area.x-516,575,211,73),"返回首页")
	btn("start" if page=="result" else "history",Rect2(area.x-285,575,245,73),"再练一次" if page=="result" else "返回记录",true)

func history():
	title("历史成绩","按模式、时长和命中方式分组    ·    点击记录查看详情")
	choice("hist",["近期训练","个人最佳"],int(hist_best),40,133,408)
	var rows := profile.records.values() if hist_best else profile.history
	if rows.is_empty():
		center(Rect2(40,295,area.x-80,90),"还没有训练记录",26,DIM)
		btn("setup",Rect2(area.x/2-127,419,254,70),"去训练",true)
		return
	for i in range(5):
		var idx := hist_page*5+i
		if idx >= rows.size():
			break
		var entry: Dictionary = rows[idx]
		var y := 213+i*77
		var r := Rect2(40,y,area.x-80,68)
		zones["row"+str(idx)] = r
		box(r,CARD,11)
		txt(66,y+34,group_name(entry),20,FG,true,413)
		txt(500,y+34,entry.date,17,DIM)
		txt(area.x-483,y+34,"灵敏度 "+num(entry.sensitivity,2),17,DIM,false,175)
		txt(area.x-260,y+34,score_name(entry),21,BLUE,true,187,2)
	txt(45,649,"第 %d / %d 页" % [hist_page+1,ceili(rows.size()/5.0)],18,DIM)
	if hist_page:
		btn("prev",Rect2(area.x-355,621,150,59),"上一页")
	if rows.size() > hist_page*5+5:
		btn("next",Rect2(area.x-190,621,150,59),"下一页")
