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

func build_kite(node: Node3D):
	begin()
	blade(Vector3(0,0,-0.59),Vector3(0,0.09,0.41),0.20,tint,Vector3.UP)
	orb(Vector3(0,0.08,0.26),Vector3(0.14,0.14,0.17),Color("cbffbb"))
	blade(Vector3(0,0.1,0.36),Vector3(0,-0.04,0.56),0.069,Color("ffcf60"),Vector3.UP)
	for side in [-1,1]:
		orb(Vector3(0.079*side,0.116,0.384),Vector3.ONE*0.036,INK)
		blade(Vector3(0,0,-0.24),Vector3(side*0.23,-0.11,-0.87),0.12,tint,Vector3.UP)
	finish(node)
	for s in [-1.0,1.0]:
		begin()
		blade(Vector3.ZERO,Vector3(s*0.86,0.22,0.02),0.20,Color("0be47f"))
		for j in 5:
			var tip := Vector3(s*(1.15-j*0.11),0.47-j*0.16,-0.15-j*0.09)
			blade(Vector3(s*(0.32-0.032*j),0.07,0),tip,0.102,tint.lerp(ICE,j/8.0))
		wings.append(finish(node))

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
			for i in 2:
				wings[i].rotation.x = cos(age*18)*0.32
				wings[i].rotation.z = (-1 if i==0 else 1)*sin(age*18)*0.62
			var v := R.position(k,minf(1,t+0.02),side,route,travel)-R.position(k,maxf(0,t-0.02),side,route,travel)
			node.rotation.y = clampf(atan2(v.x,v.z),-1.0,1.0)
			node.rotation.z = side*(t-0.5)*0.63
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
	if k in [R.KITE,R.EMBER,R.SHARD] and full_fx:
		for i in trail.size():
			var lag := t-(i+1)*0.031
			var dot: MeshInstance3D = trail[i]
			dot.visible = lag>=0
			dot.position = R.position(k,maxf(0,lag),side,route,travel)
			dot.scale = Vector3.ONE*(1.36-i*0.15)
			dot.rotation.z = age*6+i
