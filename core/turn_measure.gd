extends RefCounted

const Aim = preload("res://core/sensitivity.gd")
const Profile = preload("res://core/profile.gd")
var vertical := false
var goal := 180.0
var path := 0.0
var net := 0.0
var angle := 0.0
var active := false
var clipped := false
var recommended := 0.0
var reason := ""
var valid := true
var gain := 0.0

func clear():
	path = 0
	net = 0
	angle = 0
	active = false
	clipped = false
	recommended = 0
	reason = ""
	valid = true

func begin(p: Dictionary):
	clear()
	gain = Aim.vertical(1,p) if vertical else Aim.horizontal(1,p)
	active = true

func move(raw: Vector2, observed: Vector2, limit_hit: bool):
	if not active:
		return
	if not raw.is_finite() or not observed.is_finite():
		valid = false
		return
	clipped = clipped or (vertical and limit_hit)
	path += raw.length()
	net += -raw.y if vertical else raw.x
	angle += observed.y if vertical else observed.x

func finish(p: Dictionary, cancelled := false):
	if not active:
		return
	active = false
	var current := Aim.vertical(1,p) if vertical else Aim.horizontal(1,p)
	if cancelled or not valid or current!=gain:
		reason = "测量取消，请重新滑动"
	elif clipped:
		reason = "已触及俯仰上限，请重置视角"
	elif goal<=0:
		reason = "自由调校不计算推荐值"
	elif is_zero_approx(net) or is_zero_approx(angle) or is_zero_approx(gain):
		reason = "有效转角为零，请检查位移和比例"
	else:
		var key := "vertical_percent" if vertical else "sensitivity"
		var result: float = p[key]*goal/absf(angle)
		if is_finite(result) and result>0 and Profile.accepts(p,key,result):
			recommended = result
		else:
			reason = "推荐值超出安全范围，请重新滑动"
