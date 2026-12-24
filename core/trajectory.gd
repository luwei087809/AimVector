extends RefCounted

# Time, continuous yaw, pitch, event. Fixed-size ring shared by samples and markers.
const CAP := 16384
const HZ := [0,15,30,60]
enum { AIM, SPAWN, FIRE, HIT, OVER }
var data := PackedVector4Array()
var cursor := 0
var used := 0
var hz := 0
var next := 0.0
var yaw := 0.0

func start(level: int):
	hz = HZ[level]
	cursor = 0
	used = 0
	next = 0
	yaw = 0
	if hz:
		data.resize(CAP)

func sample(at: float, pitch: float):
	if hz and at+0.000001>=next:
		add(at,pitch,AIM)
		next = (floorf((at+0.000001)*hz)+1)/hz

func add(at: float,pitch: float,event: int,point := Vector3.ZERO):
	if not hz:
		return
	var x := yaw
	if used>0:
		at = maxf(at,data[posmod(cursor-1,CAP)].x)
	if event==SPAWN or point!=Vector3.ZERO:
		x += wrapf(rad_to_deg(atan2(point.x,-point.z))-yaw,-180,180)
		pitch = rad_to_deg(asin(clampf(point.normalized().y,-1,1)))
	data[cursor] = Vector4(at,x,pitch,event)
	cursor = (cursor+1)%CAP
	used = mini(used+1,CAP)

func snapshot() -> PackedVector4Array:
	if used<CAP:
		return data.slice(0,used)
	var result := data.slice(cursor)
	result.append_array(data.slice(0,cursor))
	return result
