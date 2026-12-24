extends RefCounted

var samples := []
var path := PackedVector2Array()
var net := Vector2.ZERO
var length := 0.0
var start_us := 0
var elapsed := 0.0
var active := false
var reason := ""

func begin(pos: Vector2) -> bool:
	if active or samples.size() == 6:
		return false
	active = true
	path = PackedVector2Array([pos])
	net = Vector2.ZERO
	length = 0.0
	elapsed = 0.0
	start_us = Time.get_ticks_usec()
	reason = ""
	return true

func update_time():
	if active:
		elapsed = (Time.get_ticks_usec() - start_us) / 1000000.0

func move(pos: Vector2, raw: Vector2):
	if active:
		net += raw
		length += raw.length()
		update_time()
		if path.size() > 2048:
			var shorter := PackedVector2Array()
			for i in range(0, path.size(), 2):
				shorter.append(path[i])
			path = shorter
		path.append(pos)

func finish(cancelled := false):
	if not active:
		return
	update_time()
	active = false
	if cancelled:
		reason = "触摸已取消，本次未计入"
	elif net.x == 0.0:
		reason = "水平净位移为零，请左右滑动"
	else:
		samples.append(absf(net.x))

func undo(all := false):
	finish(true)
	if all:
		samples.clear()
	elif not samples.is_empty():
		samples.pop_back()
	path.clear()
	net = Vector2.ZERO
	length = 0
	elapsed = 0
	reason = ""
