extends RefCounted
# Adjustable training values. Layers: built-in estimate < resource pack < user override.
# Stored in user://tuning.json so the AimBridge/5 profile format is unchanged.
const R = preload("res://training/flash_rules.gd")
const FORMAT := "aimbridge-tuning/1"
const PATH := "user://tuning.json"
# key: [minimum, maximum, step, label]
const SKILL := {"scale":[0.3,3.0,0.1,"模型大小"],"yaw":[-180.0,180.0,15.0,"模型朝向"],
	"speed":[1.0,30.0,0.5,"飞行速度"],"fuse":[0.0,2.0,0.05,"引爆延迟（秒）"],
	"blind":[0.2,5.0,0.1,"完全致盲（秒）"],"partial":[0.1,4.0,0.1,"部分致盲（秒）"],
	"angle":[20.0,150.0,2.0,"判定角度（°）"],"volume":[-40.0,6.0,2.0,"音量（dB）"],
	"range":[4.0,60.0,2.0,"声音衰减距离"],"sound_offset":[-0.3,0.3,0.02,"音效提前量（秒）"],
	"anim":[0.1,3.0,0.1,"动画速度"],"glow":[0.2,2.0,0.1,"特效亮度"]}
const GLOBAL := {"fuse_jitter":[0.0,0.6,0.05,"引爆随机浮动（秒）"],"gap_jitter":[0.0,5.0,0.5,"间隔随机增加（秒）"],
	"eye_life":[0.5,8.0,0.2,"魔眼存续（秒）"],"eye_radius":[0.05,0.5,0.01,"可视半径（屏高）"],
	"eye_soft":[0.005,0.2,0.005,"边缘过渡"],"eye_opacity":[0.3,1.0,0.02,"遮罩不透明度"],
	"eye_red":[0.0,1.0,0.02,"遮罩红"],"eye_green":[0.0,1.0,0.02,"遮罩绿"],"eye_blue":[0.0,1.0,0.02,"遮罩蓝"],
	"wave_half":[0.5,3.0,0.1,"暮潮半宽"],"gravity":[2.0,30.0,0.5,"重力"],"bounce":[0.2,1.0,0.05,"反弹系数"],
	"perception":[0.0,2.0,1.0,"感知模式"],"occlusion":[0.0,1.0,1.0,"墙体遮挡声"]}
const DEFAULT_GLOBAL := {"fuse_jitter":0.0,"gap_jitter":0.0,"eye_life":2.6,"eye_radius":0.17,
	"eye_soft":0.018,"eye_opacity":1.0,"eye_red":0.08,"eye_green":0.015,"eye_blue":0.14,
	"wave_half":1.6,"gravity":10.8,"bounce":0.79,"perception":0.0,"occlusion":1.0}
const STATUS := ["估算","实测","已验证"]
var location := PATH
var global := DEFAULT_GLOBAL.duplicate()
var skills := {}   # "0".."8" -> {key: value}
var status := {}   # "0.fuse" or "eye_life" -> 0..2
var pack_layer := {} # "0" -> {key: value}, filled by the pack library

static func base(k: int, key: String) -> float:
	var c: Dictionary = R.BASE_TYPES[k]
	match key:
		"partial": return c.get("partial",c.blind*0.58)
		"scale","anim","glow": return 1.0
		"yaw","sound_offset": return 0.0
		"volume": return -6.0
		"range": return 24.0
	return c[key]

func value(k: int, key: String) -> float:
	var id := str(k)
	if skills.has(id) and skills[id].has(key):
		return skills[id][key]
	if pack_layer.has(id) and pack_layer[id].has(key):
		return pack_layer[id][key]
	return base(k,key)

func set_skill(k: int, key: String, v: float):
	var id := str(k)
	if not skills.has(id):
		skills[id] = {}
	skills[id][key] = clampf(v,SKILL[key][0],SKILL[key][1])
	status.erase(id+"."+key) # an edited number is an estimate again

func set_global(key: String, v: float):
	global[key] = clampf(v,GLOBAL[key][0],GLOBAL[key][1])
	status.erase(key)

func apply():
	for k in R.TYPES.size():
		var c: Dictionary = R.TYPES[k]
		for key in ["speed","fuse","blind","partial","angle"]:
			c[key] = value(k,key)
	R.GRAVITY = global.gravity
	R.BOUNCE_LOSS = global.bounce

func reset(k := -1):
	if k<0:
		global = DEFAULT_GLOBAL.duplicate()
		skills.clear()
		status.clear()
	else:
		skills.erase(str(k))
		for key in SKILL:
			status.erase(str(k)+"."+key)
	apply()

func export_json() -> String:
	return JSON.stringify({"format":FORMAT,"global":global,"skills":skills,"status":status},"  ")

static func clean(source: Variant, limits: Dictionary) -> Variant:
	if not source is Dictionary:
		return null
	var out := {}
	for key in source:
		var v: Variant = source[key]
		if not limits.has(key) or not (v is float or v is int) or not is_finite(v) or v<limits[key][0] or v>limits[key][1]:
			return null
		out[key] = float(v)
	return out

func import_json(text: String) -> bool:
	if text.length()>65536:
		return false
	var json := JSON.new()
	if json.parse(text)!=OK:
		return false
	var data: Variant = json.data
	if not data is Dictionary or data.get("format")!=FORMAT or not data.get("skills",{}) is Dictionary:
		return false
	var g: Variant = clean(data.get("global",{}),GLOBAL)
	if g==null:
		return false
	var s := {}
	for id in data.get("skills",{}):
		var one: Variant = clean(data.skills[id],SKILL)
		if one==null or not str(id).is_valid_int() or int(id)<0 or int(id)>8:
			return false
		s[str(id)] = one
	var marks := {}
	var given: Variant = data.get("status",{})
	if given is Dictionary:
		for key in given:
			if given[key] is float or given[key] is int:
				marks[key] = clampi(int(given[key]),0,2)
	global = DEFAULT_GLOBAL.duplicate()
	global.merge(g,true)
	skills = s
	status = marks
	apply()
	return true

func read():
	if FileAccess.file_exists(location):
		import_json(FileAccess.get_file_as_string(location))
	apply()

func save() -> bool:
	var file := FileAccess.open(location,FileAccess.WRITE)
	if not file:
		return false
	file.store_string(export_json())
	return file.get_error()==OK

# Recorded with every result so unlike configurations are never ranked together.
func signature(packs: Dictionary) -> String:
	return JSON.stringify([global,skills,pack_layer,packs],"",true).md5_text().left(10)
