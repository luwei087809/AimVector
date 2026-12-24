extends Control

const REG = preload("res://assets/regular.otf")
const BOLD = preload("res://assets/bold.otf")
const LOGO = preload("res://assets/icon.svg")
const ART = preload("res://assets/range.svg")
const BG := Color("0d1016")
const CARD := Color("181e28")
const SOFT := Color("212936")
const EDGE := Color("303948")
const FG := Color("f3f6fa")
const DIM := Color("a5b1c2")
const RED := Color("ff675e")
const BLUE := Color("67dcd8")
const COLORS := [BLUE,Color.WHITE,Color("cbfd54"),Color("ffce47"),Color("ef88ff")]
const MODES := ["视野内拉枪","精准微调","动态跟踪","Gridshot 快速射击","360° 全向拉枪","反应速度","急停定位","背闪训练"]
const DESCRIPTIONS := ["随视角刷新，连续拉枪","小范围移动，精确停住","持续跟随移动的目标","正前方连续换靶","环形空间，转身搜索","随机等待，见靶开火","快速拉枪，精准停住","识别、转身与回正"]
var zones := {}
var pointers = preload("res://core/touches.gd").new()
var area := Vector2(1280,720)
var styles := {}

func box(r: Rect2, col: Color, radius := 12, edge := Color.TRANSPARENT):
	if radius == 0 and edge.a == 0:
		draw_rect(r,col)
		return
	var key := str(col, radius, edge)
	if not styles.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = col
		s.set_corner_radius_all(radius)
		if edge.a:
			s.set_border_width_all(1)
			s.border_color = edge
		styles[key] = s
	draw_style_box(styles[key],r)

# Text positions use the vertical center of the line.
func txt(x: float, y: float, value: String, px := 20, col := FG, bold := false, width := -1.0, align := 0):
	var font: Font = BOLD if bold else REG
	if width > 0:
		while px > 12 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > width:
			px -= 1
	var baseline := y + (font.get_ascent(px)-font.get_descent(px))*0.5
	draw_string(font,Vector2(x,round(baseline)),value,align,width,px,col)

func center(r: Rect2, value: String, px := 20, col := FG, bold := true):
	txt(r.position.x+5,r.get_center().y,value,px,col,bold,r.size.x-10,1)

func line(a: Vector2,b: Vector2,col := EDGE,w := 2.0):
	draw_line(a,b,col,w,true)

func stroke(pts: Array, col: Color, w := 2.0):
	var poly := PackedVector2Array()
	for i in range(0,pts.size(),2):
		poly.append(Vector2(pts[i],pts[i+1]))
	draw_polyline(poly,col,w,true)

func ring(pos: Vector2, radius: float, col: Color, w := 2.0):
	draw_arc(pos,radius,0,TAU,64,col,w,true)

func btn(id: String,r: Rect2,value: String,primary := false, selected := false,px := 20):
	zones[id] = r
	var fill := RED if primary else (Color("38252c") if selected else SOFT)
	if id in pointers.owners.values():
		fill = fill.lightened(0.12)
	box(r,fill,10,RED if selected else Color.TRANSPARENT)
	center(r,value,px,BG if primary else (RED if selected else FG))

func choice(prefix: String, names: Array, chosen: int, x: float, y: float, w: float, h := 56.0):
	var step := (w+10)/names.size()
	for i in names.size():
		btn(prefix+str(i),Rect2(x+i*step,y,step-10,h),names[i],false,chosen == i)

func icon(kind: String, pos: Vector2, c: Color):
	var x := pos.x
	var y := pos.y
	match kind:
		"compare":
			ring(pos-Vector2(8,0),13,c)
			ring(pos+Vector2(8,0),13,c)
		"4":
			draw_arc(pos,21,-PI/2,PI*1.25,36,c,3,true)
			stroke([x-8,y-8,x-16,y-16,x-24,y-8],c,3)
			draw_circle(pos,5,c)
		"5":
			stroke([x+5,y-21,x-14,y+1,x,y+1,x-5,y+21,x+14,y-3,x+1,y-3,x+5,y-21],c,3)
		"7":
			for i in 8:
				var v := Vector2.RIGHT.rotated(TAU*i/8)
				line(pos+v*12,pos+v*22,c,2.5)
			ring(pos,7,c,2.5)
		"6":
			ring(pos+Vector2(9,-5),13,c,3)
			stroke([x-24,y+13,x-8,y-3,x,y+5,x+9,y-5],c,3)
		"measure":
			for i in 7:
				var h := 12 if i%3 == 0 else 6
				line(Vector2(x-18+i*6,y-14),Vector2(x-18+i*6,y-14+h),c,2.5)
			stroke([x-10,y+2,x-18,y+10,x-10,y+18],c,3)
			stroke([x+10,y+2,x+18,y+10,x+10,y+18],c,3)
			line(Vector2(x-17,y+10),Vector2(x+17,y+10),c,3)
		"history":
			for i in 3:
				box(Rect2(x-17+13*i,y+1-9*i,8,16+9*i),c,2)
		"settings":
			for i in 3:
				var p := Vector2(x + [-7,9,-3][i],y-13+i*13)
				line(Vector2(x-18,p.y),Vector2(x+18,p.y),c,2.5)
				draw_circle(p,5.0,c)
		"3":
			for i in range(9):
				draw_circle(pos+Vector2(i%3-1,floori(i/3.0)-1)*17,6 if i in [0,5,7] else 2.5,c,true,-1,true)
		"0":
			for offset in [Vector2(-20,10),Vector2(0,-16),Vector2(20,10)]:
				draw_circle(pos+offset,10,c,true,-1,true)
		"1":
			ring(pos,21,c,3)
			draw_circle(pos,4,c)
			for i in 4:
				var dir := Vector2.RIGHT.rotated(i*PI/2)
				line(pos+dir*13,pos+dir*30,c,3)
		"2":
			draw_arc(pos,24,0.5,5.5,45,c,3,true)
			draw_circle(pos+Vector2(20,-13),10,c,true,-1,true)
			draw_circle(pos,4,c)

func cross(pos: Vector2, p: Dictionary):
	var c: Color = COLORS[p.color]
	for pass_id in [0,1]:
		var tint := Color(0,0,0,0.68) if pass_id == 0 else c
		var extra := float(1-pass_id)
		for i in 4:
			var axis := Vector2.RIGHT.rotated(i*PI/2)
			line(pos+axis*(p.radius*0.38-extra),pos+axis*(p.radius+extra),tint,p.thickness+extra*2)
		if p.dot:
			draw_circle(pos,p.thickness*0.65+extra,tint,true,-1,true)

func duration_name(seconds: int) -> String:
	return "%d 秒" % seconds if seconds else "不限时"

func num(v: float, precision := 6) -> String:
	return String.num(v,precision)
