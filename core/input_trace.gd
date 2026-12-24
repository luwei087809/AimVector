extends RefCounted

const Aim = preload("res://core/sensitivity.gd")
const MAX_ROWS := 12000
const HEADER := "time_us,gesture,id,raw_dx,raw_dy,net_x,net_y,yaw_expected,pitch_expected,yaw_actual,pitch_actual,yaw_total_expected,pitch_total_expected,yaw_total_actual,pitch_total_actual,yaw_error,pitch_error,pitch_limit_hit,sensitivity,vertical_percent,calibration,horizontal_gain,vertical_gain,hfov,pitch_limit,window_w,window_h,viewport_w,viewport_h,axis,goal,fps_target,fps_engine,gesture_state"
var rows: Array[Array] = []
var raw := Vector2.ZERO
var net_x := 0.0
var net_y := 0.0
var yaw := 0.0
var pitch := 0.0
var expected_yaw := 0.0
var expected_pitch := 0.0
var step := Vector2.ZERO
var observed := Vector2.ZERO
var limited := false
var gesture := 0
var start_index := 0
var overflow := false
var window := Vector2i.ZERO
var viewport := Vector2i.ZERO
var first_us := 0
var axis := ""
var goal := 0.0

func reset():
	rows.clear()
	raw = Vector2.ZERO
	net_x = 0
	net_y = 0
	yaw = 0
	pitch = 0
	expected_yaw = 0
	expected_pitch = 0
	step = Vector2.ZERO
	observed = Vector2.ZERO
	limited = false
	gesture = 0
	start_index = 0
	overflow = false
	first_us = Time.get_ticks_usec()

func begin(win: Vector2i, vp: Vector2i):
	window = win
	viewport = vp
	gesture += 1
	start_index = rows.size()

func finish(cancelled: bool):
	for i in range(start_index,rows.size()):
		rows[i][-1] = "cancel" if cancelled else "up"
	start_index = rows.size()

# Read the actual camera optical axis, independent of the integrator's cached view.
static func orientation(camera: Camera3D) -> Vector2:
	var ray := -camera.basis.z
	return Vector2(rad_to_deg(atan2(ray.x,-ray.z)),rad_to_deg(atan2(ray.y,Vector2(ray.x,ray.z).length())))

func add(id: int, delta: Vector2, before: Vector2, after: Vector2, p: Dictionary):
	raw = delta
	net_x += delta.x
	net_y += delta.y
	var dx := Aim.horizontal(delta.x,p)
	var dy := -Aim.vertical(delta.y,p)
	step = Vector2(dx,dy)
	# Orientation alone cannot resolve multiple revolutions in one event.
	# Select the congruent displacement closest to the unwrapped theoretical step.
	var actual_x := after.x-before.x
	actual_x += 360.0*roundf((dx-actual_x)/360.0)
	var actual_y := after.y-before.y
	observed = Vector2(actual_x,actual_y)
	expected_yaw += dx
	expected_pitch += dy
	yaw += actual_x
	pitch += actual_y
	limited = dy!=0.0 and absf(before.y+dy)>=float(p.pitch_limit)-0.00001
	if rows.size()>=MAX_ROWS:
		overflow = true
		return
	rows.append([Time.get_ticks_usec()-first_us,gesture,id,delta.x,delta.y,net_x,net_y,
		dx,dy,actual_x,actual_y,expected_yaw,expected_pitch,yaw,pitch,
		yaw-expected_yaw,pitch-expected_pitch,int(limited),p.sensitivity,p.vertical_percent,
		p.calibration,p.horizontal_gain,p.vertical_gain,p.horizontal_fov,p.pitch_limit,
		window.x,window.y,viewport.x,viewport.y,axis,goal,p.fps,Engine.get_frames_per_second(),"drag"])

func write_csv(file: FileAccess):
	file.store_csv_line(HEADER.split(","))
	for row in rows:
		var fields := PackedStringArray()
		for value in row:
			fields.append(str(value))
		file.store_csv_line(fields)
