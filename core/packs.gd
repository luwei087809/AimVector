extends RefCounted
# Data-only resource packs. See docs/PACK_FORMAT.md.
const Tuning = preload("res://core/tuning.gd")
const FORMAT := "aimbridge-pack/1"
const IDS := ["kite","ember","shard","grenade","rift","bloom","ray","eye","wave"]
const EVENTS := ["cast","fly","bounce","charge","burst","sustain","destroy","hit"]
const EXTENSIONS := ["json","png","webp","wav","ogg","glb","gltf","bin","md","txt"]
const MAX_ZIP := 48*1024*1024
const MAX_TOTAL := 96*1024*1024
const MAX_FILE := 16*1024*1024
const MAX_ENTRIES := 256
const MAX_TEXTURE := 2048
const MAX_TRIANGLES := 60000
var root := "user://packs"
var installed := {}  # id -> manifest
var active := {}     # skill id -> pack id
var cache := {}
var error := ""

func scan():
	installed.clear()
	cache.clear()
	DirAccess.make_dir_recursive_absolute(root)
	for name in DirAccess.get_directories_at(root):
		var data: Variant = read_json(root+"/"+name+"/pack.json")
		if name.begins_with(".") or not data is Dictionary or check_manifest(data)!="" or data.id!=name:
			continue
		installed[name] = data
	var stored: Variant = read_json(root+"/active.json")
	active.clear()
	if stored is Dictionary:
		for skill in stored:
			if skill in IDS and installed.has(stored[skill]) and installed[stored[skill]].skills.has(skill):
				active[skill] = stored[skill]

static func read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	return json.data if json.parse(FileAccess.get_file_as_string(path))==OK else null

func save():
	var file := FileAccess.open(root+"/active.json",FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(active))

static func safe_path(path: String) -> bool:
	if path=="" or path.begins_with("/") or "\\" in path or ":" in path or path.length()>160:
		return false
	for part in path.trim_suffix("/").split("/"):
		if part in ["",".",".."] :
			return false
	return true

static func check_manifest(m: Dictionary) -> String:
	if m.get("format")!=FORMAT:
		return "不兼容的资源包版本"
	var id: Variant = m.get("id")
	var pattern := RegEx.create_from_string("^[a-z0-9][a-z0-9_-]{0,39}$")
	if not id is String or not pattern.search(id):
		return "资源包 id 不合法"
	for key in ["name","version","author","source","license"]:
		if not m.get(key) is String or m[key].length()>200:
			return "缺少字段 "+key
	if not m.get("skills") is Dictionary or m.skills.is_empty():
		return "没有技能资源"
	for skill in m.skills:
		var s: Variant = m.skills[skill]
		if not skill in IDS or not s is Dictionary:
			return "未知技能 "+str(skill)
		if s.has("model") and not (s.model is String and safe_path(s.model) and s.model.get_extension().to_lower() in ["glb","gltf"]):
			return "模型路径不合法"
		if s.has("sounds"):
			if not s.sounds is Dictionary:
				return "声音配置不合法"
			for event in s.sounds:
				var path: Variant = s.sounds[event]
				if not event in EVENTS or not (path is String and safe_path(path) and path.get_extension().to_lower() in ["wav","ogg"]):
					return "声音配置不合法"
		if s.has("params") and Tuning.clean(s.params,Tuning.SKILL)==null:
			return "参数超出范围"
		for key in ["burst"]:
			if s.has(key) and not (s[key] is String and Color.html_is_valid(s[key])):
				return "颜色不合法"
	return ""

# Sizes come from the central directory, so nothing is inflated before the check.
static func directory(path: String) -> Array:
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()<22 or file.get_length()>MAX_ZIP:
		return []
	var tail_size := mini(file.get_length(),65557)
	file.seek(file.get_length()-tail_size)
	var tail := file.get_buffer(tail_size)
	var end := tail.size()-22
	while end>=0 and tail.decode_u32(end)!=0x06054b50:
		end -= 1
	if end<0:
		return []
	var count := tail.decode_u16(end+10)
	if count==0 or count>MAX_ENTRIES:
		return []
	file.seek(tail.decode_u32(end+16))
	var out := []
	for i in count:
		var head := file.get_buffer(46)
		if head.size()!=46 or head.decode_u32(0)!=0x02014b50:
			return []
		var name := file.get_buffer(head.decode_u16(28)).get_string_from_utf8()
		out.append({"name":name,"size":head.decode_u32(24),
			"link":(head.decode_u32(38)>>16)&0xF000==0xA000})
		file.seek(file.get_position()+head.decode_u16(30)+head.decode_u16(32))
	return out

static func image_size(data: PackedByteArray) -> Vector2i:
	if data.size()>=24 and data[0]==0x89 and data[1]==0x50:
		return Vector2i((data[16]<<24)|(data[17]<<16)|(data[18]<<8)|data[19],(data[20]<<24)|(data[21]<<16)|(data[22]<<8)|data[23])
	if data.size()>=30 and data.slice(8,12).get_string_from_ascii()=="WEBP":
		match data.slice(12,16).get_string_from_ascii():
			"VP8X": return Vector2i(1+(data.decode_u32(24)&0xFFFFFF),1+((data.decode_u32(26)>>8)&0xFFFFFF))
			"VP8L":
				var bits := data.decode_u32(21)
				return Vector2i(1+(bits&0x3FFF),1+((bits>>14)&0x3FFF))
			"VP8 ": return Vector2i(data.decode_u16(26)&0x3FFF,data.decode_u16(28)&0x3FFF)
	return Vector2i(-1,-1)

static func image_ok(data: PackedByteArray) -> bool:
	var s := image_size(data)
	return s.x>0 and s.y>0 and s.x<=MAX_TEXTURE and s.y<=MAX_TEXTURE

# Returns "" or the reason a model is refused. files: relative path -> bytes.
static func check_model(path: String, files: Dictionary) -> String:
	var data: PackedByteArray = files[path]
	var text := ""
	var bin := PackedByteArray()
	if path.get_extension().to_lower()=="glb":
		if data.size()<20 or data.decode_u32(0)!=0x46546C67 or data.decode_u32(16)!=0x4E4F534A:
			return "GLB 文件损坏"
		var length := data.decode_u32(12)
		if length>data.size()-20:
			return "GLB 文件损坏"
		text = data.slice(20,20+length).get_string_from_utf8()
		if data.size()>=28+length:
			bin = data.slice(28+length)
	else:
		text = data.get_string_from_utf8()
	var json := JSON.new()
	if json.parse(text)!=OK or not json.data is Dictionary:
		return "模型描述无效"
	var gltf: Dictionary = json.data
	for key in ["buffers","images"]:
		for item in gltf.get(key,[]):
			if item.has("uri"):
				var uri: String = str(item.uri)
				var target := path.get_base_dir().path_join(uri)
				if not safe_path(uri) or not files.has(target):
					return "模型引用了包外文件"
				if key=="images" and not image_ok(files[target]):
					return "纹理尺寸或格式不支持"
			elif key=="images":
				var index := int(item.get("bufferView",-1))
				var views: Array = gltf.get("bufferViews",[])
				if index<0 or index>=views.size():
					return "纹理数据无效"
				var from := int(views[index].get("byteOffset",0))
				if from<0 or not image_ok(bin.slice(from,from+mini(64,int(views[index].get("byteLength",0))))):
					return "纹理尺寸或格式不支持"
	var accessors: Array = gltf.get("accessors",[])
	for a in accessors:
		if int(a.get("count",0))>MAX_TRIANGLES*3:
			return "模型过于复杂"
	var triangles := 0
	for mesh in gltf.get("meshes",[]):
		for primitive in mesh.get("primitives",[]):
			var index := int(primitive.get("indices",primitive.get("attributes",{}).get("POSITION",-1)))
			if index<0 or index>=accessors.size():
				return "模型数据无效"
			triangles += int(accessors[index].get("count",0))/3
	if triangles>MAX_TRIANGLES or gltf.get("nodes",[]).size()>256:
		return "模型过于复杂"
	return ""

func fail(reason: String) -> bool:
	error = reason
	return false

func install(path: String) -> bool:
	error = ""
	var entries := directory(path)
	if entries.is_empty():
		return fail("不是有效 ZIP，或体积/文件数超限")
	var total := 0
	var seen := {}
	for e in entries:
		if not safe_path(e.name) or e.link or seen.has(e.name):
			return fail("包含非法路径")
		seen[e.name] = true
		if e.name.ends_with("/"):
			continue
		total += e.size
		if e.size>MAX_FILE or total>MAX_TOTAL:
			return fail("解压体积超限")
		if not e.name.get_extension().to_lower() in EXTENSIONS:
			return fail("不允许的文件类型："+e.name.get_extension())
	var zip := ZIPReader.new()
	if zip.open(path)!=OK:
		return fail("无法读取 ZIP")
	var files := {}
	for e in entries:
		if e.name.ends_with("/"):
			continue
		var data := zip.read_file(e.name)
		if data.size()!=e.size:
			return fail("ZIP 内容与目录不符")
		if e.name.get_extension().to_lower() in ["png","webp"] and not image_ok(data):
			return fail("纹理尺寸超过 2048 或已损坏")
		files[e.name] = data
	var json := JSON.new()
	if not files.has("pack.json") or json.parse(files["pack.json"].get_string_from_utf8())!=OK or not json.data is Dictionary:
		return fail("缺少有效的 pack.json")
	var manifest: Dictionary = json.data
	var reason := check_manifest(manifest)
	if reason!="":
		return fail(reason)
	for skill in manifest.skills:
		var s: Dictionary = manifest.skills[skill]
		var wanted: Array = s.get("sounds",{}).values()
		if s.has("model"):
			wanted.append(s.model)
		for item in wanted:
			if not files.has(item):
				return fail("缺少文件 "+item)
	for name in files:
		if name.get_extension().to_lower() in ["glb","gltf"]:
			reason = check_model(name,files)
			if reason!="":
				return fail(reason)
	# Stage first; an interrupted install never leaves a half pack in place.
	var stage: String = root+"/.stage"
	erase_tree(stage)
	for name in files:
		var target: String = stage+"/"+name
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var out := FileAccess.open(target,FileAccess.WRITE)
		if not out or not out.store_buffer(files[name]):
			return fail("写入失败，请检查剩余空间")
		out.close()
	var final: String = root+"/"+manifest.id
	erase_tree(final)
	if DirAccess.rename_absolute(stage,final)!=OK:
		return fail("安装失败")
	scan()
	use_all(manifest.id)
	return true

static func erase_tree(path: String):
	if not DirAccess.dir_exists_absolute(path):
		return
	for name in DirAccess.get_directories_at(path):
		erase_tree(path+"/"+name)
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path+"/"+name)
	DirAccess.remove_absolute(path)

func remove(id: String):
	if installed.has(id):
		erase_tree(root+"/"+id)
		scan()
		save()

func use_all(id: String):
	if installed.has(id):
		for skill in installed[id].skills:
			active[skill] = id
		cache.clear()
		save()

func restore():
	active.clear()
	cache.clear()
	save()

# default -> each installed pack that provides this skill -> default
func cycle(k: int):
	var skill: String = IDS[k]
	var list := [""]
	var names := installed.keys()
	names.sort()
	for id in names:
		if installed[id].skills.has(skill):
			list.append(id)
	var next: String = list[(list.find(active.get(skill,""))+1)%list.size()]
	if next=="":
		active.erase(skill)
	else:
		active[skill] = next
	cache.clear()
	save()

func entry(k: int) -> Dictionary:
	var id: String = active.get(IDS[k],"")
	return installed[id].skills[IDS[k]] if installed.has(id) else {}

func file(k: int, relative: String) -> String:
	return root+"/"+active.get(IDS[k],"")+"/"+relative

func params() -> Dictionary:
	var out := {}
	for k in IDS.size():
		var s := entry(k)
		if s.has("params"):
			out[str(k)] = Tuning.clean(s.params,Tuning.SKILL)
	return out

# null means "use the built-in resource".
func sound(k: int, event: String) -> AudioStream:
	var relative: String = entry(k).get("sounds",{}).get(event,"")
	if relative=="" or not FileAccess.file_exists(file(k,relative)):
		return null
	var path := file(k,relative)
	if not cache.has(path):
		cache[path] = AudioStreamWAV.load_from_file(path) if path.get_extension().to_lower()=="wav" else AudioStreamOggVorbis.load_from_file(path)
		if event in ["fly","sustain"] and cache[path] is AudioStreamWAV:
			cache[path].loop_mode = AudioStreamWAV.LOOP_FORWARD
			var channels := 2 if cache[path].stereo else 1
			var width := 2 if cache[path].format==AudioStreamWAV.FORMAT_16_BITS else 1
			cache[path].loop_end = cache[path].data.size()/(channels*width)
		elif event in ["fly","sustain"] and cache[path] is AudioStreamOggVorbis:
			cache[path].loop = true
	return cache[path]

func model(k: int) -> Node3D:
	var relative: String = entry(k).get("model","")
	if relative=="" or not FileAccess.file_exists(file(k,relative)):
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(file(k,relative),state)!=OK:
		return null
	var scene := document.generate_scene(state) as Node3D
	if scene:
		for part: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
			for i in part.mesh.get_surface_count():
				var material := part.get_active_material(i) as BaseMaterial3D
				if material and part.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]!=null:
					material.vertex_color_use_as_albedo = true
	return scene
