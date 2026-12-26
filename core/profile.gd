extends RefCounted

const FLASH_FIELDS := ["flash_mode","flash_type","flash_level","flash_gap","flash_light","flash_dim","flash_audio"]
const NEW_FIELDS := FLASH_FIELDS + ["hints","interval","sample","angle_range","distance","ab_a","ab_b","rounds","blind","shuffle",
	"theme","render_pct","aa","shadows","lights","particles","effects"]
const RANK_FIELDS := FLASH_FIELDS + ["sensitivity","vertical_percent","calibration","horizontal_gain","vertical_gain",
	"pitch_limit","horizontal_fov","duration","mode","diameter","grid_count","grid_x","grid_y",
	"motion","track_speed","micro_scale","micro_space","angle_range","distance","auto","interval","hints","ball_color"]
const DEFAULTS := {
	"flash_mode":0,"flash_type":0,"flash_level":1,"flash_gap":3.0,"flash_light":45.0,
	"flash_dim":true,"flash_audio":true,
	"hints":true,"interval":100.0,"sample":2,"angle_range":20.0,"distance":10.0,
	"ab_a":80.0,"ab_b":85.0,"rounds":3.0,"blind":true,"shuffle":true,
	"theme":1,"render_pct":85.0,"aa":1,"shadows":false,"lights":1,"particles":8.0,"effects":true,
	"sensitivity":80.0, "vertical_percent":80.0, "horizontal_fov":96.0, "pitch_limit":89.0,
	"horizontal_gain":0.0015, "vertical_gain":0.0017, "calibration":1.0,
	"grid_count":3.0, "grid_x":25.0, "grid_y":15.0, "ball_color":0, "sound":true,
	"quality":0, "diameter":10.0, "goal":180.0, "fps":120, "debug":false, "auto":false, "mode":3, "duration":60,
	"color":0, "radius":11.0, "thickness":2.0, "dot":true,
	"left_handed":false, "fire_opacity":70.0, "perf":false, "countdown":false,
	"track_speed":100.0, "motion":0, "micro_space":100.0, "micro_scale":100.0,
	"vertical_goal":30.0, "fire_x":5.6, "fire_y":68.0, "fire_size":116.0
}
const LIMITS := {
	"fire_opacity":[10,100,5], "vertical_goal":[0.1,89,1],
	"motion":[0,3], "track_speed":[20,300,10], "micro_space":[50,200,5], "micro_scale":[25,150,5],
	"interval":[30,500,10],"sample":[0,3],"angle_range":[5,70,5],"distance":[5,15,1],
	"ab_a":[0.1,1000,1],"ab_b":[0.1,1000,1],"rounds":[2,6,1],
	"theme":[0,2],"render_pct":[50,100,5],"aa":[0,2],"lights":[0,2],"particles":[0,24,2],
	"flash_mode":[0,3],"flash_type":[0,8],"flash_level":[0,2],"flash_gap":[2,8,0.5],
	"flash_light":[10,85,5],"mode":[0,7], "quality":[0,3], "color":[0,4], "ball_color":[0,4], "diameter":[2.5,18,0.1],
	"grid_count":[1,6,1], "grid_x":[8,40,1], "grid_y":[6,25,1],
	"scale_pct":[25.0,180.0,5],
	"sensitivity":[0.1, 1000, 1], "vertical_percent":[0, 300, 1],
	"horizontal_fov":[50, 130, 1], "pitch_limit":[1, 89.9, 1],
	"horizontal_gain":[0.0001, 0.01, 0.0001], "vertical_gain":[0.0001, 0.01, 0.0001],
	"calibration":[0.1, 4, 0.01], "goal":[0.1, 3600, 1],
	"fire_x":[0, 100, 1], "fire_y":[0, 100, 1], "fire_size":[68, 188, 4],
	"radius":[4, 40, 1], "thickness":[1, 8, 1]
}
var p := DEFAULTS.duplicate()
var history := []
var records := {}
var location := "user://aimbridge.cfg"

var slots := {}
var recovered := false

static func valid_field(k: String, v: Variant) -> bool:
	if not DEFAULTS.has(k):
		return false
	if typeof(DEFAULTS[k]) == TYPE_BOOL:
		return typeof(v)==TYPE_BOOL
	if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(v):
		return false
	if (typeof(DEFAULTS[k])==TYPE_INT or k in ["grid_count","rounds","particles"]) and roundf(v)!=v:
		return false
	if k=="fps":
		return int(v) in [60,90,120,144,165,0]
	if k=="duration":
		return int(v) in [0,30,60]
	return k in LIMITS and v>=LIMITS[k][0] and v<=LIMITS[k][1]

static func safe_gain(c: Dictionary) -> bool:
	var scale: float = c.calibration*c.sensitivity
	return scale*c.horizontal_gain<=2.0 and scale*c.vertical_gain*c.vertical_percent/100.0<=2.0

static func accepts(c: Dictionary,k: String,v: float) -> bool:
	if not valid_field(k,v):
		return false
	var candidate := c.duplicate()
	candidate[k] = v
	return safe_gain(candidate)

static func validated(data: Variant, legacy := false, v4 := false) -> Dictionary:
	if v4 and typeof(data)==TYPE_DICTIONARY:
		data = data.duplicate()
		for k in FLASH_FIELDS:
			if k in data:
				return {}
			data[k] = DEFAULTS[k]
	if legacy and typeof(data)==TYPE_DICTIONARY:
		data = data.duplicate()
		for k in NEW_FIELDS:
			if k in data:
				return {}
			data[k] = DEFAULTS[k]
	if typeof(data)!=TYPE_DICTIONARY or data.size()!=DEFAULTS.size():
		return {}
	var result := {}
	for k in DEFAULTS:
		if not data.has(k) or not valid_field(k,data[k]):
			return {}
		result[k] = type_convert(data[k],typeof(DEFAULTS[k]))
	return result if safe_gain(result) else {}

func export_json() -> String:
	return JSON.stringify({"format":"AimBridge/5","settings":p},"  ",true,true)

func import_json(content: String) -> bool:
	if content.length()>65536:
		return false
	var parser := JSON.new()
	if parser.parse(content)!=OK:
		return false
	var obj: Variant = parser.data
	if typeof(obj)!=TYPE_DICTIONARY or obj.size()!=2 or obj.get("format") not in ["AimBridge/3","AimBridge/4","AimBridge/5"]:
		return false
	var checked := validated(obj.get("settings"),obj.format=="AimBridge/3",obj.format=="AimBridge/4")
	if checked.is_empty():
		return false
	p.merge(checked,true)
	return true

func read(canvas_width := 1280.0):
	slots.clear()
	recovered = false
	var file := ConfigFile.new()
	if file.load(location) != OK:
		return
	for k in DEFAULTS:
		var value: Variant = file.get_value("settings", k, DEFAULTS[k])
		if valid_field(k,value):
			p[k] = type_convert(value,typeof(DEFAULTS[k]))
		else:
			p[k] = DEFAULTS[k]
			recovered = true
	if not safe_gain(p):
		recovered = true
		for k in ["calibration","sensitivity","vertical_percent","horizontal_gain","vertical_gain"]:
			p[k] = DEFAULTS[k]
	if not file.has_section_key("settings","left_handed"):
		# v2 mapped fire_x to the left 47% of the canvas.
		p.fire_x = p.fire_x*(canvas_width*0.47-p.fire_size-40)/(canvas_width-p.fire_size-40)
	for i in 3:
		var slot: Variant = file.get_value("presets",str(i),{})
		if typeof(slot)!=TYPE_DICTIONARY:
			continue
		var checked := validated(slot,not slot.has("interval"),slot.has("interval") and not slot.has("flash_mode"))
		if checked:
			slots[i] = checked
	history = file.get_value("stats", "recent", [])
	records = file.get_value("stats", "best", {})

func save() -> Error:
	var file := ConfigFile.new()
	for k in p:
		file.set_value("settings", k, p[k])
	for i in slots:
		file.set_value("presets",str(i),slots[i])
	file.set_value("stats", "recent", history)
	file.set_value("stats", "best", records)
	var error := file.save(location + ".new")
	if error != OK:
		return error
	return DirAccess.rename_absolute(location + ".new", location)

static func group(row: Dictionary) -> String:
	var key := "%d/%d/%d" % [row.mode, row.duration, int(row.auto)]
	if not row.has("rules"):
		return key + ("/%d" % row.diameter if row.has("diameter") and row.mode != 1 else "")
	key += "/v2/%s/%s/%d" % [str(row.diameter),str(row.fov),row.ball_color]
	if row.mode == 3:
		key += "/%d/%s/%s/%s" % [row.grid_count,str(row.grid_x),str(row.grid_y),str(row.grid_extent)]
	if row.mode==2 and row.rules>=3:
		key += "/track3/%s/%s" % [row.motion,str(row.track_speed)]
	if row.mode==1 and row.rules>=3:
		key += "/micro3/%s/%s" % [str(row.micro_scale),str(row.micro_space)]
	if row.mode==7 and row.has("flash_config"):
		key += "/cfg"+str(row.flash_config)
	if row.rules>=4:
		var c: Dictionary = row.settings
		key += "/4/"+str(c.pitch_limit)+"/"+str(row.get("aspect",0))
		if row.auto:
			key += "/delay"+str(c.interval)
		if row.mode==4:
			key += "/guide"+str(c.hints)
		if row.mode in [5,6]:
			key += "/arc"+str(c.angle_range)
		if row.mode==6:
			key += "/depth"+str(c.distance)
		if row.mode==7:
			key += "/flash/%d/%d/%d/%s/%s/%s/%s"%[c.flash_mode,c.flash_type if c.flash_mode==0 else -1,
				c.flash_level,str(c.flash_gap),str(c.flash_dim),str(c.flash_light),str(c.flash_audio)]
		if row.get("modified",false):
			key += "/edited/"+row.date
	return key

func record(row: Dictionary) -> bool:
	history.push_front(row)
	if history.size() > 500:
		history.pop_back()
	if row.get("modified",false) or (row.mode==7 and row.flash_stats.attempts==0):
		return false
	var key := group(row)
	if key not in records or records[key].score < row.score:
		records[key] = row
		return true
	return false
