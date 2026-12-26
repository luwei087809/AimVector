extends Node3D

# All shapes are built locally. Each rigid part shares one vertex-colour surface.
const R = preload("res://training/flash_rules.gd")
const INK := Color("142237")
const METAL := Color("647994")
const ICE := Color("e2fcff")
var tool := SurfaceTool.new()
var material := StandardMaterial3D.new()
var forms: Array[Node3D] = []
var wings := []
var fins := []
var petals := []
var trail := []
var blast := Node3D.new()
var plasma: MeshInstance3D
var halo: MeshInstance3D
var pulse: MeshInstance3D
var scan: MeshInstance3D
var tint := Color.WHITE

func begin():
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

func finish(parent: Node3D, lit := false) -> MeshInstance3D:
	tool.generate_normals()
	tool.index()
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.material_override = material
	if lit:
		var m := material.duplicate() as StandardMaterial3D
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		m.roughness = 0.72
		part.material_override = m
	parent.add_child(part)
	return part

func tri(a: Vector3,b: Vector3,c: Vector3,col: Color):
	tool.set_color(col)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,col: Color):
	tri(a,b,c,col)
	tri(c,d,a,col)

func box(p: Vector3, size: Vector3, col: Color):
	for i in 3:
		var u := Basis.IDENTITY[(i+1)%3]*size[(i+1)%3]*0.5
		var v := Basis.IDENTITY[(i+2)%3]*size[(i+2)%3]*0.5
		for s in [-1,1]:
			var o: Vector3 = p+Basis.IDENTITY[i]*s*size[i]*0.5
			var a: Vector3 = u*s
			quad(o-a-v,o-a+v,o+a+v,o+a-v,col)

# Faceted blade with spine, beveled edges and tapered ends.
func blade(a: Vector3,b: Vector3,w: float,col: Color,normal := Vector3.BACK):
	var axis := (b-a).normalized()
	var side := axis.cross(normal).normalized()*w
	var mid := a.lerp(b,0.40)
	for sign_id in [-1,1]:
		var ridge: Vector3 = mid+normal*w*0.53*sign_id
		tri(a,mid+side,ridge,col)
		tri(mid+side,b,ridge,col.lightened(0.18))
		tri(b,mid-side,ridge,col.darkened(0.26))
		tri(mid-side,a,ridge,col.darkened(0.1))

func band(p: Vector3,r: float,w: float,col: Color, n := 24, arc := TAU):
	for j in n:
		var a := Vector3.RIGHT.rotated(Vector3.BACK,arc*j/n)
		var b := Vector3.RIGHT.rotated(Vector3.BACK,arc*(j+1)/n)
		quad(p+a*r,p+a*(r-w),p+b*(r-w),p+b*r,col)

func orb(p: Vector3, radii: Vector3, col: Color):
	for j in 8:
		var a := PI*(j/8.0-0.5)
		var b := a+PI/8
		var shade := col.lerp(ICE,0.23*j/8.0).darkened((7-j)*0.05)
		for i in 12:
			var u := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/12)
			var v := u.rotated(Vector3.UP,TAU/12)
			var x := p+radii*(u*cos(a)+Vector3.UP*sin(a))
			var y := p+radii*(v*cos(a)+Vector3.UP*sin(a))
			var z := p+radii*(v*cos(b)+Vector3.UP*sin(b))
			var l := p+radii*(u*cos(b)+Vector3.UP*sin(b))
			if j>0:
				tri(x,y,z,shade)
			if j<7:
				tri(z,l,x,shade)

func build_walls():
	begin()
	for i in 2:
		var bounds: AABB = R.WALLS[i]
		var c := bounds.get_center()
		var side := signf(c.x)
		box(c,bounds.size,Color("233145"))
		for n in 4:
			var x := c.x-1.8+1.2*n
			box(Vector3(x,0.08,-5.59),Vector3(1.17,3.85,0.026),Color("43556a") if n%2 else Color("3e5065"))
			box(Vector3(x,-1.44,-5.56),Vector3(1.17,0.48,0.045),Color("27354a"))
			for k in 5:
				box(Vector3(x-0.32+k*0.16,1.62,-5.565),Vector3(0.068,0.23,0.025),INK)
		box(Vector3(side*2.74,0.04,-5.55),Vector3(0.17,4.08,0.1),INK)
		box(Vector3(side*2.74,0.21,-5.49),Vector3(0.046,3.55,0.026),Color("76d5d6"))
		box(Vector3(c.x,2.02,-5.575),Vector3(4.78,0.12,0.08),Color("99bdc8"))
		box(Vector3(c.x,-1.16,-5.54),Vector3(4.74,0.032,0.02),Color("92b9ca"))
		for n in 3:
			var x := (3.43+n*0.25)*side
			quad(Vector3(x,-1.30,-5.528),Vector3(x+0.1,-1.30,-5.528),Vector3(x+0.24,-1.57,-5.528),Vector3(x+0.14,-1.57,-5.528),Color("eda369"))
	finish(self,true)

# KITE is authored facing local +Z. Distances are world units, not pixels:
# wingspan ~0.77 m seen at z=-3.15 / horizontal FOV 96 degrees is ~11%.
const KITE_HISTORY_STEP := 0.023
const KITE_TRAIL_COUNT := 6
var kite_wrists: Array[Node3D] = []
var kite_stream: Array[MeshInstance3D] = []
var kite_history := PackedVector3Array()
var kite_last_age := -1.0
var kite_prev_pos := Vector3.ZERO
var kite_next_stamp := 0.0
var kite_history_used := 0
var kite_flare := Node3D.new()
var kite_shatter: MeshInstance3D
var kite_lances: MeshInstance3D
var kite_fronds: MeshInstance3D
var kite_ember_core: MeshInstance3D
var kite_pink_core: MeshInstance3D
var kite_fx_mat: StandardMaterial3D
var kite_fx_cap := -1.0
const KITE_GLOW_SHADER = preload("res://training/kite_glow.gdshader")
var kite_flight_glow: MeshInstance3D
var kite_core_glow: MeshInstance3D
var kite_glow_mat: ShaderMaterial
var kite_ray_mat: StandardMaterial3D

func kite_glow(parent: Node3D, diameter: float, ink: Color) -> MeshInstance3D:
	var quad_mesh := QuadMesh.new()
	quad_mesh.size=Vector2.ONE*diameter
	var mat := ShaderMaterial.new()
	mat.shader=KITE_GLOW_SHADER
	mat.set_shader_parameter("ink",ink)
	mat.render_priority=-1
	var result := MeshInstance3D.new()
	result.mesh=quad_mesh
	result.material_override=mat
	result.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(result)
	return result

func kite_tone_vertex(p: Vector3, c: Color):
	tool.set_color(c)
	tool.add_vertex(p)

func kite_soft_tri(a: Vector3,b: Vector3,c: Vector3,ink: Color,aa: float,ab: float,ac: float):
	kite_tone_vertex(a,Color(ink,aa))
	kite_tone_vertex(b,Color(ink,ab))
	kite_tone_vertex(c,Color(ink,ac))


# A feather is a tapered, slightly swept folded vane. The two facets share a
# raised shaft; the narrow last section carries the pale light of its tip.
func kite_feather(a: Vector3, b: Vector3, width: float, color: Color, tip: Color):
	var axis := b-a
	var across := Vector3(-axis.z,0,axis.x).normalized()*width
	var m := a+axis*0.38
	var l := m+across*0.82
	var r := m-across
	var spine := m+Vector3.UP*(width*0.48)
	var t := a+axis*0.72
	var tl := l.lerp(b,0.58)
	var tr := r.lerp(b,0.58)
	var ts := t+Vector3.UP*(width*0.18)
	tri(a,l,spine,color.darkened(0.14))
	tri(a,spine,r,color.lightened(0.12))
	quad(l,tl,ts,spine,color)
	quad(spine,ts,tr,r,color.lightened(0.25))
	tri(tl,b,ts,tip.darkened(0.10))
	tri(ts,b,tr,tip)

func build_kite(node: Node3D):
	kite_flight_glow=kite_glow(node,0.40,Color(1.0,0.56,0.12,0.61))
	kite_flight_glow.position=Vector3(0,0.01,0.04)
	begin()
	# A long amber keel rather than a green ball; cream forehead, pointed bill.
	blade(Vector3(0,-0.005,-0.153),Vector3(0,0.014,0.113),0.044,Color("ee922c"),Vector3.UP)
	orb(Vector3(0,0.014,0.041),Vector3(0.041,0.031,0.082),Color("ffb52f"))
	orb(Vector3(0,0.030,0.079),Vector3(0.029,0.024,0.041),Color("ffe48a"))
	blade(Vector3(0,0.027,0.085),Vector3(0,0.009,0.143),0.018,Color("fff5a6"),Vector3.UP)
	for s: float in [-1.0,1.0]:
		kite_feather(Vector3(0,0.004,-0.067),Vector3(s*0.057,0.015,-0.206),0.016,Color("4fae75"),Color("cee990"))
		kite_feather(Vector3(s*0.014,0.015,-0.066),Vector3(s*0.024,0.025,-0.218),0.014,Color("95df89"),Color("fff3ae"))
		kite_feather(Vector3(s*0.017,0.028,0.060),Vector3(s*0.079,0.040,-0.055),0.021,Color("ffcc50"),Color("ecf29e"))
	finish(node)
	for s: float in [-1.0,1.0]:
		# Shoulder and wrist are separate joints so distal primaries lag the stroke.
		var elbow := Vector3(s*0.183,0.030,0.008)
		begin()
		tri(Vector3(s*0.022,0.003,0.046),elbow,Vector3(s*0.120,-0.004,-0.053),Color("a2dc85"))
		for j in 4:
			var u := j/3.0
			kite_feather(Vector3(s*(0.04+u*0.10),0.014+u*0.012,0.032),
				Vector3(s*(0.096+u*0.13),0.004+u*0.018,-0.071-u*0.011),
				0.020-u*0.003,Color("62b879").lerp(Color("a6e68b"),u),Color("d9f49b"))
		blade(Vector3(s*0.028,0.021,0.035),elbow,0.018,Color("d4ed90"),Vector3.UP)
		var shoulder := finish(node)
		wings.append(shoulder)
		begin()
		# A continuous luminous leading edge keeps the wrist connected even
		# when seen exactly head-on at subpixel thickness.
		blade(Vector3.ZERO,Vector3(s*0.105,0.037,-0.002),0.015,Color("c7ef93"),Vector3.UP)
		blade(Vector3(s*0.096,0.035,-0.001),Vector3(s*0.207,0.065,-0.044),0.011,Color("fff3a7"),Vector3.UP)
		for j in 5:
			var u := j/4.0
			# Rear fingers sweep backwards more than the outer, brightest primary.
			kite_feather(Vector3(s*(0.012+u*0.018),u*0.008,0.014-u*0.03),
				Vector3(s*(0.205-u*0.098),0.063-u*0.075,-0.043-u*0.085),
				0.017-u*0.002,Color("bbec89").lerp(Color("6fc781"),u),
				Color("fff6b0").lerp(Color("cae99a"),u))
		var wrist := finish(shoulder)
		wrist.position = elbow
		kite_wrists.append(wrist)

# Persistent trail segments, plus five fixed draw batches for 3D breakup.
# Every vertex and resource is constructed in _ready, never at launch/trigger.
func build_kite_fx():
	kite_history.resize(KITE_TRAIL_COUNT)
	for j in KITE_TRAIL_COUNT:
		var u := float(j)/KITE_TRAIL_COUNT
		begin()
		var c := Color("acd88a").lerp(Color("376354"),u)
		for s: float in [-1.0,1.0]:
			var w := 0.008*(1.0-0.7*u)
			var off := s*0.013*(1.0-0.65*u)
			quad(Vector3(off-w,0,0),Vector3(off+w,0,0),Vector3(off+w,0,1),Vector3(off-w,0,1),c)
			quad(Vector3(off,-w,0),Vector3(off,w,0),Vector3(off,w,1),Vector3(off,-w,1),c.darkened(0.14))
		kite_stream.append(finish(self))
	add_child(kite_flare)
	kite_fx_mat = material.duplicate() as StandardMaterial3D
	begin()
	for j in 14:
		var dir := Vector3(cos(j*2.39996),sin(j*2.39996),0.36*sin(j*1.90)).normalized()
		var s := float((j*7)%11)/11.0
		blade(dir*(0.070+s*0.06),dir*(0.19+s*0.13)+Vector3(0.029,0,0),0.011+s*0.019,
			Color("ff5324").lerp(Color("ffb05a"),s))
	# Broken red curls frame the hot amber splinters at the instant of rupture.
	for j in 9:
		var a := TAU*j/9.0+0.095*sin(4.1*j)
		var dir := Vector3(cos(a),sin(a),0.08*cos(2.5*j))
		var tang := Vector3(-dir.y,dir.x,0)
		var bent := dir*(0.18+0.037*cos(j))
		tri(dir*0.095,bent+tang*0.013,bent-tang*0.045,Color("e92c20"))
		tri(bent-tang*0.045,bent+tang*0.013,bent+tang*0.079-dir*0.031,Color("fd4231"))
	kite_shatter=finish(kite_flare)
	begin()
	for j in 14:
		var angle := TAU*(j+0.27*sin(j*7.21))/14.0
		var dir := Vector3(cos(angle),sin(angle),0.055*cos(j))
		var u := float((j*7)%13)/13.0
		var axis := Vector3(-dir.y,dir.x,0)
		var start := dir*0.045
		var mid := dir*(0.45+0.27*u)
		var end := dir*(0.64+0.65*u)
		var side := axis*(0.036+0.072*u)
		var tone := Color("7847d8").lerp(Color("c5a2ff"),u*0.81)
		# Each fan has a translucent feathered perimeter, a denser spine and
		# a fading end; all fans are one preallocated transparent draw batch.
		for sign_id: float in [-1.0,1.0]:
			var l := mid+side*sign_id
			var far := end+side*1.45*sign_id
			kite_soft_tri(start,l,mid,tone,0.78,0.00,0.62+0.18*u)
			kite_soft_tri(mid,l,far,tone,0.62+0.18*u,0.0,0.0)
			kite_soft_tri(mid,far,end,tone,0.62+0.18*u,0.0,0.06)
	kite_lances=finish(kite_flare)
	begin()
	for j in 12:
		var dir := Vector3(cos(j*2.39996+0.13),sin(j*2.39996+0.13),0.15*sin(j*1.8))
		var s := float((j*5)%12)/12
		var start := dir*(0.25+s*0.26)
		var tangent := Vector3(-dir.y,dir.x,0)
		var mid := start + tangent*(0.056+s*0.115) + dir*0.066
		var tip := mid + tangent*(0.08+s*0.052) - dir*(0.035+s*0.052)
		var tone := Color("166a42").lerp(Color("a6e982"),0.12+s*0.49)
		quad(start,mid+dir*0.033,tip,mid-dir*0.025,tone)
		tri(start,mid-dir*0.025,mid-tangent*0.032-dir*0.054,tone.darkened(0.17))
	kite_fronds=finish(kite_flare)
	begin()
	orb(Vector3.ZERO,Vector3(0.104,0.084,0.087),Color("ffab4a"))
	kite_ember_core=finish(kite_flare)
	begin()
	orb(Vector3.ZERO,Vector3(0.14,0.12,0.11),Color("ffd5ed"))
	for j in 6:
		var a := j*TAU/6.0+0.11*cos(j)
		var dir := Vector3(cos(a),sin(a),0)
		var axis := Vector3(-dir.y,dir.x,0)
		var origin := Vector3(0,0,0.111)
		tri(origin-axis*0.031,origin+dir*(0.115+0.068*cos(2.0*j)),origin+axis*0.031,Color("fffae7"))
	orb(Vector3(0,0,0.106),Vector3(0.056,0.047,0.018),Color("ffffec"))
	kite_pink_core=finish(kite_flare)
	for part: MeshInstance3D in [kite_shatter,kite_lances,kite_fronds,kite_ember_core,kite_pink_core]:
		part.material_override=kite_fx_mat

	kite_ray_mat=kite_fx_mat.duplicate() as StandardMaterial3D
	kite_ray_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	kite_lances.material_override=kite_ray_mat
	kite_core_glow=kite_glow(kite_flare,1.05,Color(1.0,0.32,0.59,0.73))
	kite_glow_mat=kite_core_glow.material_override as ShaderMaterial

func clear_kite():
	kite_flare.hide()
	for segment in kite_stream:
		segment.hide()
	kite_history_used = 0
	kite_last_age = -1.0

func pose_kite(pos: Vector3, velocity: Vector3, age: float, bank: float, full_fx: bool):
	var bird := forms[R.KITE]
	bird.show()
	kite_flight_glow.visible=full_fx
	bird.position=pos
	var heading := velocity.normalized()
	if heading.length_squared()<0.001:
		heading=Vector3.BACK
	var up := Vector3.UP if absf(heading.y)<0.97 else Vector3.FORWARD
	bird.basis=Basis.looking_at(heading,up,true)*Basis(Vector3.BACK,clampf(bank,-0.82,0.82))
	# A quick downbeat and more gradual upstroke. Only the two joints rotate.
	var phase := TAU*2.85*age-1.40 # Begins on a downstroke; wings open on the close pass.
	for i in 2:
		var s := -1.0 if i==0 else 1.0
		var swing := 0.18+0.51*sin(phase)+0.09*sin(2*phase+0.45)
		wings[i].rotation=Vector3(0.045*cos(phase),-s*0.045*cos(phase),s*swing)
		kite_wrists[i].rotation=Vector3(0,-s*(0.08+0.10*cos(phase-0.52)),s*(0.20*sin(phase-0.65)-0.045))
	if not full_fx:
		if kite_last_age>=0.0:
			clear_kite()
		return
	# Sample at fixed elapsed-game-time intervals, not one dot per rendered frame.
	var tail := pos-bird.basis.z*0.18
	if kite_last_age<0.0 or age<kite_last_age or age-kite_last_age>0.34:
		kite_history_used=0
		kite_next_stamp=age
		kite_prev_pos=tail
		kite_last_age=age
	while kite_next_stamp<=age+0.000001:
		var w := clampf((kite_next_stamp-kite_last_age)/maxf(age-kite_last_age,0.000001),0,1)
		for j in range(KITE_TRAIL_COUNT-1,0,-1):
			kite_history[j]=kite_history[j-1]
		kite_history[0]=kite_prev_pos.lerp(tail,w)
		kite_next_stamp+=KITE_HISTORY_STEP
		kite_history_used=mini(KITE_TRAIL_COUNT,kite_history_used+1)
	var head := tail
	for j in KITE_TRAIL_COUNT:
		var segment := kite_stream[j]
		if j>=kite_history_used:
			segment.hide()
			continue
		var diff := kite_history[j]-head
		var dist := diff.length()
		segment.visible=dist>0.001
		if segment.visible:
			var dir := diff/dist
			var vup := Vector3.UP if absf(dir.y)<0.97 else Vector3.FORWARD
			var orient := Basis.looking_at(dir,vup,true)
			orient.z*=dist
			segment.transform=Transform3D(orient,head)
		head=kite_history[j]
	kite_prev_pos=tail
	kite_last_age=age

func kite_burst(pos: Vector3, age: float, full_fx: bool, brightness: float):
	forms[R.KITE].hide()
	if kite_last_age>=0.0:
		clear_kite()
	if age<0.0 or age>=0.220:
		kite_flare.hide()
		return
	kite_flare.show()
	kite_flare.position=pos
	if pos.length_squared()>0.001 and absf(pos.normalized().y)<0.98:
		kite_flare.basis=Basis.looking_at(-pos,Vector3.UP,true)
	var cap := clampf(brightness,0.0,1.0)
	if cap!=kite_fx_cap:
		kite_fx_cap=cap
		kite_fx_mat.albedo_color=Color(cap,cap,cap)
		kite_ray_mat.albedo_color=Color(cap,cap,cap)
		kite_glow_mat.set_shader_parameter("light_cap",cap)
	kite_core_glow.visible=full_fx and age>=0.132
	kite_core_glow.scale=Vector3.ONE*(0.25+1.32*smoothstep(0.132,0.215,age))
	kite_shatter.visible=age<0.160
	kite_shatter.scale=Vector3.ONE*(0.47+1.16*smoothstep(0.0,0.14,age))
	kite_shatter.rotation.z=age*0.9
	kite_lances.visible=age>=0.040
	var beam_size := 0.14+0.86*smoothstep(0.039,0.166,age)
	kite_lances.scale=Vector3.ONE*beam_size*(1.0 if full_fx else 0.61)
	kite_fronds.visible=full_fx and age>=0.100
	kite_fronds.scale=Vector3.ONE*(0.38+1.24*smoothstep(0.10,0.22,age))
	kite_fronds.rotation.z=0.32*smoothstep(0.10,0.22,age)
	kite_ember_core.visible=age<0.162
	kite_ember_core.scale=Vector3.ONE*(0.37+0.91*smoothstep(0.015,0.083,age))
	kite_pink_core.visible=age>=0.154
	kite_pink_core.scale=Vector3.ONE*(0.72+0.62*smoothstep(0.154,0.215,age))

func build_ray(node: Node3D):
	begin()
	orb(Vector3.ZERO,Vector3(0.39,0.29,0.31),Color("4098dc"))
	orb(Vector3(0,-0.07,0.22),Vector3(0.33,0.21,0.15),Color("9debd9"))
	for s in [-1.0,1.0]:
		blade(Vector3(0.19*s,0.11,0),Vector3(0.32*s,0.49,-0.07),0.09,Color("f4b570"))
		orb(Vector3(0.147*s,0.05,0.33),Vector3(0.079,0.111,0.055),INK)
		orb(Vector3(0.147*s,0.07,0.38),Vector3.ONE*0.032,ICE)
		blade(Vector3(0,-0.14,0),Vector3(0.16*s,-0.51,-0.22),0.094,tint)
	finish(node)
	for s in [-1.0,1.0]:
		begin()
		blade(Vector3.ZERO,Vector3(0.58*s,0.1,-0.23),0.174,tint)
		blade(Vector3.ZERO,Vector3(0.44*s,-0.14,-0.32),0.077,ICE)
		var fin := finish(node)
		fin.position.x = s*0.28
		fins.append(fin)
	begin()
	band(Vector3.ZERO,0.45,0.024,Color("5ef2fe"))
	scan = finish(node)
	scan.position.z = 0.44

func build_type(k: int, node: Node3D):
	tint = R.TYPES[k].tint
	if k==R.KITE:
		build_kite(node)
		return
	if k==R.RAY:
		build_ray(node)
		return
	begin()
	match k:
		R.EMBER:
			orb(Vector3.ZERO,Vector3.ONE*0.235,Color("ff5126"))
			orb(Vector3(0,0,0.113),Vector3.ONE*0.17,Color("ffe091"))
			for i in 10:
				var v := Vector3.RIGHT.rotated(Vector3.BACK,i*TAU/10)
				blade(v*0.14,v.rotated(Vector3.BACK,0.47)*(0.39+0.06*(i%3)),0.085,tint)
			band(Vector3(0,0,0.18),0.29,0.041,Color("fff0b7"),20,4.7)
		R.SHARD:
			for i in 4:
				var v := Vector3.RIGHT.rotated(Vector3.BACK,i*1.46)
				blade(v*0.07,v*(0.33+i*0.062)+Vector3(-0.07,0.05,0.04),0.115,Color("4172fc"))
			blade(Vector3(-0.15,-0.43,0.09),Vector3(0.18,0.56,0.09),0.20,tint)
			blade(Vector3(-0.06,-0.23,0.22),Vector3(0.16,0.44,0.22),0.063,ICE)
		R.GRENADE:
			box(Vector3.ZERO,Vector3(0.35,0.70,0.32),INK)
			for s in [-1,1]:
				box(Vector3(0,0.244*s,0),Vector3(0.42,0.11,0.39),METAL)
				box(Vector3(0,0.145*s,0),Vector3(0.36,0.055,0.35),tint)
				box(Vector3(0.16*s,0,0.17),Vector3(0.039,0.37,0.052),Color("91a3b8"))
			box(Vector3(0.235,0.21,0),Vector3(0.064,0.45,0.12),Color("f5bc62"))
			box(Vector3(0,0.38,0),Vector3(0.26,0.118,0.26),METAL)
			band(Vector3(-0.18,0.42,0),0.114,0.032,ICE)
			for i in 3:
				box(Vector3(i*0.071-0.071,0,0.176),Vector3(0.036,0.112,0.018),tint)
		R.RIFT:
			band(Vector3.ZERO,0.49,0.08,tint,6)
			band(Vector3.ZERO,0.59,0.023,ICE,6)
			for i in 6:
				var dir := Vector3.RIGHT.rotated(Vector3.BACK,i*TAU/6)
				blade(dir*0.12,dir*0.89,0.052,tint)
			orb(Vector3.ZERO,Vector3.ONE*0.24,Color("ffe9a7"))
		R.BLOOM:
			for i in 8:
				var pivot := Node3D.new()
				node.add_child(pivot)
				pivot.rotation.z = i*PI/4.0
				begin()
				blade(Vector3(0,0.09,0),Vector3(0,0.67,0),0.175,Color("8391ab"))
				blade(Vector3(0,0.16,0.105),Vector3(0,0.55,0.105),0.066,tint)
				petals.append(finish(pivot))
			begin()
			band(Vector3(0,0,0.16),0.216,0.07,ICE,8)
			orb(Vector3(0,0,0.18),Vector3.ONE*0.14,tint)
		R.EYE:
			orb(Vector3.ZERO,Vector3(0.48,0.38,0.24),Color("6724b7"))
			orb(Vector3(0,0,0.13),Vector3(0.33,0.28,0.16),tint)
			orb(Vector3(0,0,0.23),Vector3(0.088,0.247,0.105),Color("1e063f"))
			orb(Vector3(0.073,0.14,0.30),Vector3.ONE*0.046,ICE)
			for s in [-1,1]:
				blade(Vector3(s*0.34,0.12,0),Vector3(0.74*s,0.25,0),0.10,tint)
				blade(Vector3(s*0.22,0.2,0),Vector3(0.47*s,0.54,0),0.062,tint)
			band(Vector3.ZERO,0.53,0.022,tint,32)
		R.WAVE:
			for i in 28:
				var x := (i-13.5)*0.32
				var h := 0.62+0.32*sin(x*2.7)+0.18*cos(x*4)
				blade(Vector3(x,-1.5,0),Vector3(x+0.68,h+0.46,0),0.42,Color("3c2b65"))
				blade(Vector3(x,h-0.32,0.11),Vector3(x+0.64,h+0.52,0.11),0.087,tint)
			band(Vector3(0,0,0.3),0.74,0.14,Color("8050c8"),8)
	finish(node,k==R.GRENADE)

func _ready():
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	build_walls()
	build_kite_fx()
	for k in R.TYPES.size():
		var node := Node3D.new()
		add_child(node)
		node.hide()
		forms.append(node)
		build_type(k,node)
	begin()
	orb(Vector3.ZERO,Vector3.ONE*0.13,Color("6afaff"))
	band(Vector3.ZERO,0.17,0.03,ICE)
	plasma = finish(self)
	begin()
	band(Vector3.ZERO,0.51,0.035,ICE,32)
	halo = finish(self)
	begin()
	band(Vector3.ZERO,0.26,0.039,Color("8cdfff"),8)
	pulse = finish(self)
	add_child(blast)
	begin()
	band(Vector3.ZERO,0.36,0.036,ICE,24)
	for i in 12:
		var u := Vector3.RIGHT.rotated(Vector3.BACK,i*TAU/12)
		blade(u*0.38,u*(0.74+0.17*(i%3)),0.052,ICE)
	finish(blast)
	for i in 7:
		begin()
		blade(Vector3(-0.11,0,0),Vector3(0.11,0.012,0),0.047,ICE)
		trail.append(finish(self))
	clear()

func clear():
	clear_kite()
	for node in forms:
		node.hide()
	for dot in trail:
		dot.hide()
	for node in [blast,halo,pulse,plasma]:
		node.hide()

func pose(k: int, pos: Vector3, t: float, age: float, side: float, route: int, travel: float, full_fx: bool):
	var node := forms[k]
	node.visible = true
	node.position = pos
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE
	match k:
		R.KITE:
			# Backwards compatible direct callers; the lane supplies its precise
			# velocity and bank to pose_kite when using the new KITE routes.
			var v := R.position(k,t+0.002,side,route,travel)-R.position(k,maxf(0.0,t-0.002),side,route,travel)
			pose_kite(pos,v,age,0.0,full_fx)
			return
		R.EMBER:
			node.rotation.z = side*age*9
		R.SHARD:
			node.rotation.z = age*5.8*side
			pulse.visible = t>=R.BOUNCE and t<R.BOUNCE+0.23
			pulse.position = R.shard(R.BOUNCE,side)+Vector3(-0.12*side,0,0.1)
			pulse.scale = Vector3.ONE*(1+6*(t-R.BOUNCE))
		R.GRENADE:
			node.rotation.z = age*5*side
			node.rotation.y = age*2
		R.RIFT:
			node.rotation.z = age*1.35
			node.scale = Vector3.ONE*(0.12+0.8*t)
			halo.show()
			halo.position = Vector3(pos.x,pos.y,-5.47)
			halo.scale = Vector3.ONE*(1.8-1.18*t)
		R.BLOOM:
			for petal in petals:
				petal.rotation.x = (1-smoothstep(0.1,0.92,t))*1.27
		R.RAY:
			for i in 2:
				fins[i].rotation.z = sin(age*15)*(0.6 if not i else -0.6)
			scan.show()
			scan.scale = Vector3.ONE*(1.8-1.17*t)
		R.EYE:
			node.scale.y = 0.14+0.86*smoothstep(0,0.57,t)
			node.rotation.z = 0.14*sin(age*3)
		R.WAVE:
			node.rotation.y = -side*0.18
			node.scale.y = 0.27+0.55*t
	if k in [R.EMBER,R.SHARD] and full_fx:
		for i in trail.size():
			var lag := t-(i+1)*0.031
			var dot: MeshInstance3D = trail[i]
			dot.visible = lag>=0
			dot.position = R.position(k,maxf(0,lag),side,route,travel)
			dot.scale = Vector3.ONE*(1.36-i*0.15)
			dot.rotation.z = age*6+i
